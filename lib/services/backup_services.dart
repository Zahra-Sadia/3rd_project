import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BackupService {
  BackupService._();

  static final SupabaseClient _supabase = Supabase.instance.client;

  // Prevent duplicate backups running at the same time.
  static Future<void>? _backupTask;

  // CREATE BACKUP
  static Future<void> createBackup() {
    final existingTask = _backupTask;

    if (existingTask != null) {
      return existingTask;
    }

    final task = _createBackup();
    _backupTask = task;

    return task.whenComplete(() {
      _backupTask = null;
    });
  }

  // Reads one table for this user. Required tables must work, otherwise the
  // backup stops. Optional tables (a feature the user may not have set up
  // yet) are skipped, so one missing table never blocks the whole backup.
  static Future<List<dynamic>> _fetch(
    String table,
    String userId, {
    bool optional = false,
  }) async {
    try {
      return await _supabase.from(table).select().eq('user_id', userId);
    } catch (e) {
      if (optional) {
        debugPrint('Backup skipped "$table": $e');
        return [];
      }
      rethrow;
    }
  }

  static Future<void> _createBackup() async {
    final user = _supabase.auth.currentUser;

    if (user == null) {
      throw Exception('Please login first.');
    }

    final userId = user.id;

    // Core money data (must exist).
    final accounts = await _fetch('financial_accounts', userId);
    final categories = await _fetch('categories', userId);
    final records = await _fetch('income_expense_records', userId);

    // Everything else is saved when it exists.
    final transfers = await _fetch('account_transfers', userId, optional: true);
    final budgets = await _fetch('budgets', userId, optional: true);
    final loans = await _fetch('loans', userId, optional: true);
    final loanPayments = await _fetch('loan_payments', userId, optional: true);
    final bills = await _fetch('bills', userId, optional: true);
    final goals = await _fetch('goals', userId, optional: true);
    final goalTransactions = await _fetch(
      'goal_transactions',
      userId,
      optional: true,
    );
    final goalRules = await _fetch('goal_saving_rules', userId, optional: true);

    final backupData = {
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'financial_accounts': accounts,
      'categories': categories,
      'income_expense_records': records,
      'account_transfers': transfers,
      'budgets': budgets,
      'loans': loans,
      'loan_payments': loanPayments,
      'bills': bills,
      'goals': goals,
      'goal_transactions': goalTransactions,
      'goal_saving_rules': goalRules,
    };

    // Save backup to Supabase.
    await _supabase.from('user_backups').insert({
      'user_id': userId,
      'backup_data': backupData,
    });
  }

  // When was the last backup made? (null if none or not logged in)
  static Future<DateTime?> lastBackupAt() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return null;

    try {
      final rows = await _supabase
          .from('user_backups')
          .select('created_at')
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1);

      if (rows.isEmpty) return null;

      return DateTime.tryParse(rows.first['created_at'].toString())?.toLocal();
    } catch (e) {
      debugPrint('Last backup lookup failed: $e');
      return null;
    }
  }
}
