import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../categories/category_helpers.dart';
import '../../services/currency_service.dart';

/// One simple screen used for BOTH "Add Income" and "Add Expense".
/// - Everything saved here is real (actual) money.
/// - The money goes into one of three funds: Card, Mobile Banking or Cash.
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
  // The only three funds. Each one is made automatically if it is missing.
  static const List<String> fundTypes = ['card', 'mobile_banking', 'cash'];

  final supabase = Supabase.instance.client;

  final amountController = TextEditingController();
  final noteController = TextEditingController();

  List<Map<String, dynamic>> accounts = [];
  List<Map<String, dynamic>> records = [];
  List<Map<String, dynamic>> categories = [];

  String selectedType = 'card';
  String? selectedCategoryId;
  DateTime selectedDate = DateTime.now();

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

  String _money(double v) => CurrencyService.format(v);

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  double get todayTotal => records.fold<double>(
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

  Future<List<Map<String, dynamic>>> _fetchAccounts(String userId) async {
    final rows = await supabase
        .from('financial_accounts')
        .select('id, account_name, account_type, balance')
        .eq('user_id', userId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  // Any old account type that is not Card / Mobile Banking counts as Cash.
  String _typeOf(Map<String, dynamic> a) {
    final t = a['account_type']?.toString() ?? '';
    return fundTypes.contains(t) ? t : 'cash';
  }

  Future<void> _loadAccounts() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      var rows = await _fetchAccounts(user.id);

      // Make sure Card, Mobile Banking and Cash all exist.
      final missing = [
        for (final t in fundTypes)
          if (!rows.any((a) => _typeOf(a) == t)) t,
      ];
      if (missing.isNotEmpty) {
        await supabase.from('financial_accounts').insert([
          for (final t in missing)
            {
              'user_id': user.id,
              'account_name': _typeName(t),
              'account_type': t,
              'balance': 0,
              'currency': 'BDT',
            },
        ]);
        rows = await _fetchAccounts(user.id);
      }

      accounts = rows;
    } catch (e) {
      _message('Could not load your accounts.');
    }
  }

  double _balanceOfType(String type) => accounts
      .where((a) => _typeOf(a) == type)
      .fold<double>(
        0,
        (sum, a) => sum + ((a['balance'] as num?)?.toDouble() ?? 0),
      );

  // The real account that receives (or pays) the money for a fund.
  // If you have more than one account of a type, an expense uses one that has
  // enough balance.
  String? _accountIdFor(String type, double amount) {
    final list = accounts.where((a) => _typeOf(a) == type).toList();
    if (list.isEmpty) return null;
    if (widget.isIncome) return list.first['id'].toString();

    double bal(Map<String, dynamic> a) =>
        (a['balance'] as num?)?.toDouble() ?? 0;
    list.sort((x, y) => bal(y).compareTo(bal(x)));
    final enough = list.where((a) => bal(a) >= amount);
    return (enough.isNotEmpty ? enough.first : list.first)['id'].toString();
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

      // Only today's records are listed here; the full record is in History.
      final today = _key(DateTime.now());

      final rows = await supabase
          .from(recordsTable)
          .select(
            'id, account_id, category_id, amount, description, record_date',
          )
          .eq('user_id', user.id)
          .eq('record_type', recordType)
          .eq('record_date', today)
          .order('record_date', ascending: false)
          .order('created_at', ascending: false);

      records = List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      _message('Could not load your records.');
    }
  }

  // ---------- saving ----------

  Future<void> _save() async {
    final amount = CurrencyService.parse(amountController.text);

    if (amount == null || amount <= 0) {
      _message('Enter a valid amount.');
      return;
    }
    final accountId = _accountIdFor(selectedType, amount);
    if (accountId == null) {
      _message('Could not find this fund. Please try again.');
      return;
    }

    setState(() => isSaving = true);

    try {
      await supabase.rpc(
        'add_income_expense_record',
        params: {
          'p_account_id': accountId,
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

      await _loadAccounts();
      await _loadRecords();
      final t = DateTime.now();
      final isToday =
          selectedDate.year == t.year &&
          selectedDate.month == t.month &&
          selectedDate.day == t.day;
      _message(
        '${widget.isIncome ? 'Income' : 'Expense'} added'
        '${isToday ? '.' : ' for ${_key(selectedDate)}. See it in History.'}',
      );
    } catch (e) {
      final text = e.toString();
      _message(
        text.contains('balance')
            ? 'Not enough balance in this fund.'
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
                  const SizedBox(height: 14),
                ],
                _form(),
                const SizedBox(height: 22),
                _todayHeader(),
                const SizedBox(height: 10),
                if (records.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 26),
                    child: Center(
                      child: Text(
                        widget.isIncome
                            ? 'No income added today.'
                            : 'No expenses added today.',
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

  // "My funds": total, and three fixed boxes (Card, Mobile Banking, Cash).
  // Tap a box to choose where the money goes.
  Widget _fundsSection() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
          const Text(
            'MY FUNDS',
            style: TextStyle(
              color: muted,
              letterSpacing: 1,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _money(totalBalance),
              style: const TextStyle(
                color: Color(0xFFF2B8AE),
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < fundTypes.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _fundBox(fundTypes[i])),
              ],
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Tap to choose',
            style: TextStyle(color: muted, fontSize: 10.5),
          ),
        ],
      ),
    );
  }

  Widget _fundBox(String type) {
    final selected = type == selectedType;

    return GestureDetector(
      onTap: () => setState(() => selectedType = type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? peach.withOpacity(.14) : card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? peach : border.withOpacity(.7),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(_typeIcon(type), color: peach, size: 20),
            const SizedBox(height: 6),
            Text(
              _typeName(type),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _money(_balanceOfType(type)),
                style: const TextStyle(
                  color: peach,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form() {
    final dropdownItems = <DropdownMenuItem<String>>[
      for (final t in fundTypes)
        DropdownMenuItem(
          value: t,
          child: Text(
            '${_typeName(t)}  ·  ${_money(_balanceOfType(t))}',
            overflow: TextOverflow.ellipsis,
          ),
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
            decoration: _inputDecoration(
              'Amount (${CurrencyService.symbol.trim()})',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: selectedType,
            isExpanded: true,
            dropdownColor: cardLight,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration(
              widget.isIncome ? 'Add money to' : 'Pay from',
            ),
            items: dropdownItems,
            onChanged: (value) {
              if (value != null) setState(() => selectedType = value);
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

  Widget _todayHeader() {
    final d = DateTime.now();
    final date =
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

    return Column(
      children: [
        const Text(
          'Today',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(date, style: const TextStyle(color: muted, fontSize: 11.5)),
        const SizedBox(height: 4),
        Text(
          'Total ${widget.isIncome ? 'income' : 'expense'}: ${_money(todayTotal)}',
          style: TextStyle(color: accent, fontSize: 12.5),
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
                  '${account == null ? 'Fund' : _typeName(_typeOf(account))} · $date',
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
