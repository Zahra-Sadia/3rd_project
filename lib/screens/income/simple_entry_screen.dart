import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../categories/category_helpers.dart';

/// One simple screen used for BOTH "Add Income" and "Add Expense".
/// - Everything saved here is real (actual) money.
/// - The money goes into one of your accounts (Card / Cash / Mobile Banking).
/// - You can create a new account right here ("+ New account").
class SimpleEntryScreen extends StatefulWidget {
  final bool isIncome;

  // Pre-selected category (used when you tap a tile in the Category tab)
  final String? initialCategoryId;

  const SimpleEntryScreen({
    super.key,
    required this.isIncome,
    this.initialCategoryId,
  });

  @override
  State<SimpleEntryScreen> createState() => _SimpleEntryScreenState();
}

class _SimpleEntryScreenState extends State<SimpleEntryScreen> {
  static const Color background = Color(0xFF08090D);
  static const Color card = Color(0xFF10131A);
  static const Color cardLight = Color(0xFF181B22);
  static const Color peach = Color(0xFFE9A39B);
  static const Color border = Color(0xFF3A3438);
  static const Color muted = Color(0xFFA39A9C);
  static const Color green = Color(0xFF75D7B0);
  static const Color red = Color(0xFFE58B83);

  static const String recordsTable = 'income_expense_records';
  static const String newAccountValue = '__new__';

  final supabase = Supabase.instance.client;

  final amountController = TextEditingController();
  final noteController = TextEditingController();

  List<Map<String, dynamic>> accounts = [];
  List<Map<String, dynamic>> records = [];
  List<Map<String, dynamic>> categories = [];

  String? selectedAccountId;
  String? selectedCategoryId;
  DateTime selectedDate = DateTime.now();
  DateTime viewMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);

  bool isLoading = true;
  bool isSaving = false;

  Color get accent => widget.isIncome ? green : red;
  String get recordType => widget.isIncome ? 'income' : 'expense';

  @override
  void initState() {
    super.initState();
    selectedCategoryId = widget.initialCategoryId;
    _loadAll();
  }

  @override
  void dispose() {
    amountController.dispose();
    noteController.dispose();
    super.dispose();
  }

  // ---------- helpers ----------

  String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _money(double v) {
    final fixed = v == v.roundToDouble()
        ? v.toStringAsFixed(0)
        : v.toStringAsFixed(2);
    final parts = fixed.split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
    return '৳$whole${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  String _monthName(DateTime d) {
    const names = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${names[d.month - 1]} ${d.year}';
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  double get monthTotal => records.fold<double>(
    0,
    (sum, r) => sum + ((r['amount'] as num?)?.toDouble() ?? 0),
  );

  // ---------- loading ----------

  Future<void> _loadAll() async {
    setState(() => isLoading = true);
    await _loadAccounts();
    await _loadCategories();
    await _loadRecords();
    if (mounted) setState(() => isLoading = false);
  }

  Future<void> _loadAccounts() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final rows = await supabase
          .from('financial_accounts')
          .select('id, account_name, account_type, balance')
          .eq('user_id', user.id)
          .order('created_at');

      accounts = List<Map<String, dynamic>>.from(rows);

      final stillThere = accounts.any(
        (a) => a['id'].toString() == selectedAccountId,
      );
      if (!stillThere) {
        selectedAccountId = accounts.isEmpty
            ? null
            : accounts.first['id'].toString();
      }
    } catch (e) {
      _message('Could not load your accounts.');
    }
  }

  Future<void> _loadCategories() async {
    if (widget.isIncome) return;
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final rows = await supabase
          .from('categories')
          .select('id, name, icon, color')
          .eq('user_id', user.id)
          .eq('category_type', 'expense')
          .eq('period_key', 'all')
          .order('created_at');

      categories = List<Map<String, dynamic>>.from(rows);

      if (!categories.any((c) => c['id'].toString() == selectedCategoryId)) {
        selectedCategoryId = null;
      }
    } catch (e) {
      // Categories are optional; the form still works without them.
    }
  }

  // Hold a category chip to edit or delete it
  Future<void> _manageCategory(Map<String, dynamic> category) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: cardLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                categoryIconFor(category['icon']),
                color: categoryColorFor(category['color']),
              ),
              title: Text(
                category['name']?.toString() ?? '',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: peach),
              title: const Text('Edit', style: TextStyle(color: Colors.white)),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: red),
              title: const Text('Delete', style: TextStyle(color: red)),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
          ],
        ),
      ),
    );

    if (!mounted || action == null) return;

    if (action == 'edit') {
      if (await showCategoryDialog(context, existing: category)) {
        await _loadCategories();
        if (mounted) setState(() {});
      }
    } else if (action == 'delete') {
      if (await confirmDeleteCategory(context, category)) {
        await _loadCategories();
        await _loadRecords();
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _newCategory() async {
    final before = categories.length;
    if (await showCategoryDialog(context)) {
      await _loadCategories();
      if (categories.length > before) {
        selectedCategoryId = categories.last['id'].toString();
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _loadRecords() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final first = DateTime(viewMonth.year, viewMonth.month, 1);
      final last = DateTime(viewMonth.year, viewMonth.month + 1, 0);

      final rows = await supabase
          .from(recordsTable)
          .select(
            'id, account_id, category_id, amount, description, record_date',
          )
          .eq('user_id', user.id)
          .eq('record_type', recordType)
          .gte('record_date', _key(first))
          .lte('record_date', _key(last))
          .order('record_date', ascending: false)
          .order('created_at', ascending: false);

      records = List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      _message('Could not load your records.');
    }
  }

  Future<void> _changeMonth(int step) async {
    viewMonth = DateTime(viewMonth.year, viewMonth.month + step, 1);
    await _loadRecords();
    if (mounted) setState(() {});
  }

  // ---------- saving ----------

  Future<void> _save() async {
    final amount = double.tryParse(amountController.text.trim());

    if (amount == null || amount <= 0) {
      _message('Enter a valid amount.');
      return;
    }
    if (selectedAccountId == null) {
      _message('Choose an account first, or create a new one.');
      return;
    }

    setState(() => isSaving = true);

    try {
      await supabase.rpc(
        'add_income_expense_record',
        params: {
          'p_account_id': selectedAccountId,
          'p_category_id': widget.isIncome ? null : selectedCategoryId,
          'p_record_type': recordType,
          'p_amount': amount,
          'p_description': noteController.text.trim().isEmpty
              ? null
              : noteController.text.trim(),
          'p_record_date': _key(selectedDate),
        },
      );

      amountController.clear();
      noteController.clear();

      // show the month that was just saved into
      viewMonth = DateTime(selectedDate.year, selectedDate.month, 1);

      await _loadAccounts();
      await _loadRecords();
      _message(widget.isIncome ? 'Income added.' : 'Expense added.');
    } catch (e) {
      final text = e.toString();
      _message(
        text.contains('balance')
            ? 'Not enough balance in this account.'
            : 'Could not save. Please try again.',
      );
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  Future<void> _delete(String id) async {
    try {
      await supabase.rpc(
        'delete_income_expense_record',
        params: {'p_record_id': id},
      );
      await _loadAccounts();
      await _loadRecords();
      if (mounted) setState(() {});
    } catch (e) {
      _message('Could not delete this record.');
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: peach,
            surface: cardLight,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => selectedDate = picked);
  }

  // ---------- create a new account (merged "My Funds") ----------

  Future<void> _createAccount() async {
    final nameController = TextEditingController();
    String type = 'cash';

    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          backgroundColor: cardLight,
          title: const Text(
            'New account',
            style: TextStyle(color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                style: const TextStyle(color: Colors.white),
                decoration: _inputDecoration('Name (e.g. My wallet, bKash)'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: type,
                dropdownColor: cardLight,
                style: const TextStyle(color: Colors.white),
                decoration: _inputDecoration('Type'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Cash')),
                  DropdownMenuItem(value: 'card', child: Text('Card')),
                  DropdownMenuItem(
                    value: 'mobile_banking',
                    child: Text('Mobile Banking'),
                  ),
                ],
                onChanged: (v) => setDialog(() => type = v ?? 'cash'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel', style: TextStyle(color: muted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: peach,
                foregroundColor: background,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );

    final name = nameController.text.trim();
    nameController.dispose();

    if (created != true) {
      setState(() {}); // put the dropdown back on a real account
      return;
    }
    if (name.isEmpty) {
      _message('Please type a name for the account.');
      setState(() {});
      return;
    }

    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final row = await supabase
          .from('financial_accounts')
          .insert({
            'user_id': user.id,
            'account_name': name,
            'account_type': type,
            'balance': 0,
            'currency': 'BDT',
          })
          .select('id')
          .single();

      await _loadAccounts();
      selectedAccountId = row['id'].toString();
      if (mounted) setState(() {});
    } catch (e) {
      _message('Could not create the account.');
    }
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: muted),
      filled: true,
      fillColor: card,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: peach),
      ),
    );
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(widget.isIncome ? 'Add Income' : 'Add Expense'),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: peach))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
              children: [
                if (widget.isIncome) ...[
                  _fundsSection(),
                  const SizedBox(height: 18),
                ],
                _form(),
                const SizedBox(height: 22),
                _monthHeader(),
                const SizedBox(height: 10),
                if (records.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 26),
                    child: Center(
                      child: Text(
                        widget.isIncome
                            ? 'No income added this month.'
                            : 'No expenses added this month.',
                        style: const TextStyle(color: muted),
                      ),
                    ),
                  )
                else
                  ...records.map(_recordTile),
              ],
            ),
    );
  }

  // ---------- My Funds (merged into Add Income) ----------

  double get totalBalance => accounts.fold<double>(
    0,
    (sum, a) => sum + ((a['balance'] as num?)?.toDouble() ?? 0),
  );

  IconData _typeIcon(String? type) {
    if (type == 'card') return Icons.credit_card;
    if (type == 'mobile_banking') return Icons.phone_android;
    return Icons.account_balance_wallet_outlined;
  }

  String _typeName(String? type) {
    if (type == 'card') return 'Card';
    if (type == 'mobile_banking') return 'Mobile Banking';
    return 'Cash';
  }

  Future<void> _deleteAccount(Map<String, dynamic> account) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cardLight,
        title: const Text(
          'Delete this account?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          '"${account['account_name']}" and ALL income and expense records '
          'saved in it will be deleted. This cannot be undone.',
          style: const TextStyle(color: muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel', style: TextStyle(color: muted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await supabase
          .from('financial_accounts')
          .delete()
          .eq('id', account['id']);
      await _loadAccounts();
      await _loadRecords();
      if (mounted) setState(() {});
    } catch (e) {
      _message('Could not delete this account.');
    }
  }

  Widget _fundsSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF33252A), Color(0xFF0E0F13)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: peach.withOpacity(.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'MY FUNDS',
                  style: TextStyle(
                    color: muted,
                    letterSpacing: 1.3,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _createAccount,
                style: TextButton.styleFrom(
                  foregroundColor: peach,
                  minimumSize: const Size(48, 40),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add account'),
              ),
            ],
          ),
          Text(
            _money(totalBalance),
            style: const TextStyle(
              color: Color(0xFFF2B8AE),
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${accounts.length} ${accounts.length == 1 ? 'account' : 'accounts'}'
            ' · tap one to add income to it',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (accounts.isEmpty)
            const Text(
              'No accounts yet. Tap "Add account" to create your first one '
              '(Cash, Card or Mobile Banking).',
              style: TextStyle(color: Colors.white70, fontSize: 12.5),
            )
          else
            ...accounts.map((a) {
              final id = a['id'].toString();
              final selected = id == selectedAccountId;
              return GestureDetector(
                onTap: () => setState(() => selectedAccountId = id),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? peach : border.withOpacity(.7),
                      width: selected ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _typeIcon(a['account_type']?.toString()),
                        color: peach,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a['account_name']?.toString() ?? 'Account',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              _typeName(a['account_type']?.toString()),
                              style: const TextStyle(
                                color: muted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _money((a['balance'] as num?)?.toDouble() ?? 0),
                        style: const TextStyle(
                          color: peach,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete account',
                        onPressed: () => _deleteAccount(a),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: red,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _form() {
    final dropdownItems = <DropdownMenuItem<String>>[
      ...accounts.map(
        (a) => DropdownMenuItem(
          value: a['id'].toString(),
          child: Text(
            '${a['account_name']}  ·  ${_money((a['balance'] as num?)?.toDouble() ?? 0)}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      const DropdownMenuItem(
        value: newAccountValue,
        child: Text('+ New account', style: TextStyle(color: peach)),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: peach.withOpacity(.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: TextStyle(
              color: accent,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
            decoration: _inputDecoration('Amount (৳)'),
          ),
          const SizedBox(height: 12),
          if (accounts.isEmpty)
            // No account yet: show a clear button instead of an empty dropdown
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: _createAccount,
                style: OutlinedButton.styleFrom(
                  foregroundColor: peach,
                  side: const BorderSide(color: peach),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add),
                label: Text(
                  widget.isIncome
                      ? 'Create an account to add money to'
                      : 'Create an account to pay from',
                ),
              ),
            )
          else
            DropdownButtonFormField<String>(
              value: selectedAccountId,
              isExpanded: true,
              dropdownColor: cardLight,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDecoration(
                widget.isIncome ? 'Add money to' : 'Pay from',
              ),
              items: dropdownItems,
              hint: const Text(
                'Choose an account',
                style: TextStyle(color: muted),
              ),
              onChanged: (value) {
                if (value == newAccountValue) {
                  _createAccount();
                } else {
                  setState(() => selectedAccountId = value);
                }
              },
            ),
          if (!widget.isIncome) ...[
            const SizedBox(height: 14),
            const Text(
              'Category  ·  hold one to edit or delete',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categories)
                  GestureDetector(
                    onLongPress: () => _manageCategory(c),
                    child: ChoiceChip(
                      avatar: Icon(
                        categoryIconFor(c['icon']),
                        size: 16,
                        color: categoryColorFor(c['color']),
                      ),
                      label: Text(c['name']?.toString() ?? ''),
                      selected: c['id'].toString() == selectedCategoryId,
                      onSelected: (picked) => setState(
                        () => selectedCategoryId = picked
                            ? c['id'].toString()
                            : null,
                      ),
                      labelStyle: TextStyle(
                        color: c['id'].toString() == selectedCategoryId
                            ? background
                            : Colors.white,
                        fontSize: 12.5,
                      ),
                      backgroundColor: cardLight,
                      selectedColor: peach,
                      showCheckmark: false,
                      side: const BorderSide(color: border),
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16, color: peach),
                  label: const Text('New'),
                  labelStyle: const TextStyle(color: peach, fontSize: 12.5),
                  backgroundColor: Colors.transparent,
                  side: BorderSide(color: peach.withOpacity(.6)),
                  onPressed: _newCategory,
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: noteController,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration(
              widget.isIncome
                  ? 'What is it for? (e.g. Salary)'
                  : 'Note (optional)',
            ),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _pickDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_month, color: peach, size: 18),
                  const SizedBox(width: 10),
                  Text(
                    '${selectedDate.day.toString().padLeft(2, '0')}/'
                    '${selectedDate.month.toString().padLeft(2, '0')}/'
                    '${selectedDate.year}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: isSaving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: peach,
                foregroundColor: background,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: background,
                      ),
                    )
                  : Text(
                      widget.isIncome ? 'Add Income' : 'Add Expense',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _monthHeader() {
    return Row(
      children: [
        IconButton(
          onPressed: () => _changeMonth(-1),
          icon: const Icon(Icons.chevron_left, color: peach),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                _monthName(viewMonth),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Total ${widget.isIncome ? 'income' : 'expense'}: ${_money(monthTotal)}',
                style: TextStyle(color: accent, fontSize: 12.5),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => _changeMonth(1),
          icon: const Icon(Icons.chevron_right, color: peach),
        ),
      ],
    );
  }

  Widget _recordTile(Map<String, dynamic> record) {
    final account = accounts
        .where((a) => a['id'].toString() == record['account_id']?.toString())
        .firstOrNull;
    final amount = (record['amount'] as num?)?.toDouble() ?? 0;
    final note = record['description']?.toString().trim() ?? '';
    final date = record['record_date'].toString().substring(0, 10);
    final category = categories
        .where((c) => c['id'].toString() == record['category_id']?.toString())
        .firstOrNull;
    final categoryName = category?['name']?.toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border.withOpacity(.6)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: accent.withOpacity(.14),
            child: Icon(
              widget.isIncome ? Icons.south_west : Icons.north_east,
              color: accent,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  note.isNotEmpty
                      ? note
                      : (categoryName ??
                            (widget.isIncome ? 'Income' : 'Expense')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${categoryName != null ? '$categoryName · ' : ''}'
                  '${account?['account_name'] ?? 'Account'} · $date',
                  style: const TextStyle(color: muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Text(
            '${widget.isIncome ? '+' : '-'}${_money(amount)}',
            style: TextStyle(
              color: accent,
              fontWeight: FontWeight.bold,
              fontSize: 13.5,
            ),
          ),
          IconButton(
            onPressed: () => _delete(record['id'].toString()),
            icon: const Icon(Icons.delete_outline, color: Colors.white38),
          ),
        ],
      ),
    );
  }
}
