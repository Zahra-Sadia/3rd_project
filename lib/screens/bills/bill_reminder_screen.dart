import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../constants/app_colors.dart';
import '../../services/notification_service.dart';

class BillReminderScreen extends StatefulWidget {
  const BillReminderScreen({super.key});

  @override
  State<BillReminderScreen> createState() => _BillReminderScreenState();
}

class _BillReminderScreenState extends State<BillReminderScreen> {
  final supabase = Supabase.instance.client;

  List<Map<String, dynamic>> bills = [];

  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadBills();
  }

  // ================= LOAD BILLS =================

  Future<void> loadBills() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        if (mounted) setState(() => isLoading = false);
        return;
      }

      final response = await supabase
          .from('bills')
          .select()
          .eq('user_id', user.id)
          .order('due_date', ascending: true);

      final loaded = List<Map<String, dynamic>>.from(response);
      bills = loaded;

      // Unpaid bills-এর reminder schedule
      for (final bill in loaded) {
        if (bill['is_paid'] != true) {
          await _scheduleBill(bill);
        } else {
          await _cancelReminder(bill['id'].toString());
        }
      }

      if (mounted) {
        setState(() => isLoading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() => isLoading = false);
        _showMessage('Unable to load bills: $e');
      }
    }
  }

  // ================= CHECK REMINDER SETTING =================

  Future<bool> _remindersEnabled() async {
    final prefs = await SharedPreferences.getInstance();

    return prefs.getBool('settings_bill_reminders') ?? true;
  }

  // ================= SCHEDULE REMINDER =================

  Future<void> _scheduleBill(Map<String, dynamic> bill) async {
    // Flutter Web scheduled notification support করে না
    if (kIsWeb) return;

    final enabled = await _remindersEnabled();

    if (!enabled) return;

    if (bill['is_paid'] == true) return;

    try {
      await NotificationService.scheduleBillReminder(
        billId: bill['id'].toString(),
        billName: bill['bill_name'].toString(),
        dueDate: DateTime.parse(bill['due_date']),
        amount: (bill['amount'] as num).toDouble(),
      );
    } catch (e) {
      debugPrint('Bill reminder error: $e');
    }
  }

  // ================= CANCEL REMINDER =================

  Future<void> _cancelReminder(String billId) async {
    if (kIsWeb) return;

    try {
      await NotificationService.cancelBillReminder(billId);
    } catch (e) {
      debugPrint('Cancel reminder error: $e');
    }
  }

  // ================= ADD / EDIT BILL =================

  Future<void> _showBillDialog({Map<String, dynamic>? bill}) async {
    final isEditing = bill != null;

    final nameController = TextEditingController(
      text: isEditing ? bill['bill_name'].toString() : '',
    );

    final amountController = TextEditingController(
      text: isEditing ? bill['amount'].toString() : '',
    );

    DateTime selectedDate = isEditing
        ? DateTime.parse(bill['due_date'])
        : DateTime.now();

    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppColors.surface,
              title: Text(
                isEditing ? 'Edit Bill' : 'Add Bill',
                style: const TextStyle(
                  color: AppColors.primaryText,
                  fontWeight: FontWeight.bold,
                ),
              ),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: nameController,
                        style: const TextStyle(color: AppColors.primaryText),
                        decoration: _inputDecoration('Bill Name'),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Enter bill name';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(color: AppColors.primaryText),
                        decoration: _inputDecoration('Amount'),
                        validator: (value) {
                          final amount = double.tryParse(value ?? '');

                          if (amount == null || amount <= 0) {
                            return 'Enter a valid amount';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 18),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: selectedDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );

                          if (picked != null) {
                            setDialogState(() {
                              selectedDate = picked;
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: AppColors.roseGold.withOpacity(0.4),
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_month,
                                color: AppColors.roseGold,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '${selectedDate.day.toString().padLeft(2, '0')}/'
                                '${selectedDate.month.toString().padLeft(2, '0')}/'
                                '${selectedDate.year}',
                                style: const TextStyle(
                                  color: AppColors.primaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: AppColors.secondaryText),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.roseGold,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;

                    final user = supabase.auth.currentUser;

                    if (user == null) {
                      _showMessage('Please login first');
                      return;
                    }

                    try {
                      final amount = double.parse(amountController.text.trim());

                      final data = {
                        'user_id': user.id,
                        'bill_name': nameController.text.trim(),
                        'amount': amount,
                        'due_date':
                            '${selectedDate.year}-'
                            '${selectedDate.month.toString().padLeft(2, '0')}-'
                            '${selectedDate.day.toString().padLeft(2, '0')}',
                      };

                      if (isEditing) {
                        await supabase
                            .from('bills')
                            .update(data)
                            .eq('id', bill['id'])
                            .eq('user_id', user.id);
                      } else {
                        await supabase.from('bills').insert(data);
                      }

                      if (!dialogContext.mounted) return;

                      Navigator.pop(dialogContext);

                      await loadBills();

                      if (mounted) {
                        _showMessage(
                          isEditing
                              ? 'Bill updated successfully'
                              : 'Bill added successfully',
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        _showMessage('Error saving bill: $e');
                      }
                    }
                  },
                  child: Text(isEditing ? 'Update' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );

    // The text boxes are not disposed by hand: the dialog is still
    // fading out here and disposing them now causes a red error screen.
  }

  // ================= MARK PAID / UNPAID =================

  Future<void> _togglePaid(Map<String, dynamic> bill) async {
    final bool newStatus = !(bill['is_paid'] as bool? ?? false);

    try {
      await supabase
          .from('bills')
          .update({'is_paid': newStatus})
          .eq('id', bill['id'])
          .eq('user_id', supabase.auth.currentUser!.id);

      if (newStatus) {
        await _cancelReminder(bill['id'].toString());
      } else {
        final updatedBill = Map<String, dynamic>.from(bill);
        updatedBill['is_paid'] = false;

        await _scheduleBill(updatedBill);
      }

      await loadBills();

      if (mounted) {
        _showMessage(
          newStatus ? 'Bill marked as paid' : 'Bill marked as unpaid',
        );
      }
    } catch (e) {
      if (mounted) {
        _showMessage('Unable to update bill: $e');
      }
    }
  }

  // ================= DELETE BILL =================

  Future<void> _deleteBill(Map<String, dynamic> bill) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Delete Bill?',
          style: TextStyle(color: AppColors.primaryText),
        ),
        content: const Text(
          'Are you sure you want to delete this bill?',
          style: TextStyle(color: AppColors.secondaryText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await supabase
          .from('bills')
          .delete()
          .eq('id', bill['id'])
          .eq('user_id', supabase.auth.currentUser!.id);

      await _cancelReminder(bill['id'].toString());

      await loadBills();

      if (mounted) {
        _showMessage('Bill deleted successfully');
      }
    } catch (e) {
      if (mounted) {
        _showMessage('Unable to delete bill: $e');
      }
    }
  }

  // ================= INPUT DECORATION =================

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppColors.secondaryText),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.roseGold.withOpacity(0.3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.roseGold),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    );
  }

  // ================= TEST NOTIFICATION =================

  Future<void> _sendTestNotification() async {
    if (kIsWeb) {
      _showMessage('Reminders work on the Android app only.');
      return;
    }

    final allowed = await NotificationService.requestPermission();

    if (!allowed) {
      _showMessage('Please allow notifications in your phone settings.');
      return;
    }

    await NotificationService.showTestNotification();
  }

  // ================= MESSAGE =================

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // ================= DATE FORMAT =================

  String _formatDate(String date) {
    final parsedDate = DateTime.parse(date);

    return '${parsedDate.day.toString().padLeft(2, '0')}/'
        '${parsedDate.month.toString().padLeft(2, '0')}/'
        '${parsedDate.year}';
  }

  // ================= BILL CARD =================

  Widget _billCard(Map<String, dynamic> bill) {
    final bool isPaid = bill['is_paid'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.roseGold.withOpacity(0.18)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                height: 44,
                width: 44,
                decoration: BoxDecoration(
                  color: AppColors.roseGold.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.receipt_long,
                  color: AppColors.roseGold,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bill['bill_name'].toString(),
                      style: const TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Due: ${_formatDate(bill['due_date'].toString())}',
                      style: const TextStyle(
                        color: AppColors.secondaryText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(
                  Icons.more_vert,
                  color: AppColors.secondaryText,
                ),
                color: AppColors.surface,
                onSelected: (value) {
                  if (value == 'edit') {
                    _showBillDialog(bill: bill);
                  } else if (value == 'delete') {
                    _deleteBill(bill);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text(
                      'Edit',
                      style: TextStyle(color: AppColors.primaryText),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Delete',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                '৳${(bill['amount'] as num).toStringAsFixed(2)}',
                style: const TextStyle(
                  color: AppColors.roseGold,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _togglePaid(bill),
                icon: Icon(
                  isPaid ? Icons.check_circle : Icons.circle_outlined,
                  color: isPaid ? Colors.green : AppColors.secondaryText,
                  size: 19,
                ),
                label: Text(
                  isPaid ? 'Paid' : 'Mark Paid',
                  style: TextStyle(
                    color: isPaid ? Colors.green : AppColors.secondaryText,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ================= BUILD =================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: const Text(
          'Bill Management',
          style: TextStyle(
            color: AppColors.primaryText,
            fontWeight: FontWeight.w600,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.primaryText),
        actions: [
          IconButton(
            tooltip: 'Send a test reminder',
            icon: const Icon(
              Icons.notifications_active_outlined,
              color: AppColors.roseGold,
            ),
            onPressed: _sendTestNotification,
          ),
        ],
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.roseGold),
            )
          : bills.isEmpty
          ? const Center(
              child: Text(
                'No bills added yet.\nTap + to add your first bill.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.secondaryText, fontSize: 15),
              ),
            )
          : RefreshIndicator(
              color: AppColors.roseGold,
              onRefresh: loadBills,
              child: ListView.builder(
                padding: const EdgeInsets.all(18),
                itemCount: bills.length,
                itemBuilder: (context, index) {
                  return _billCard(bills[index]);
                },
              ),
            ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.roseGold,
        foregroundColor: Colors.black,
        onPressed: () => _showBillDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
