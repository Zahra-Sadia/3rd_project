import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../widgets/bottom_navigation.dart';
import '../../services/currency_service.dart';

/// Loans & Ledger: money you lent (receivable) and money you borrowed
/// (payable), with repayments. Loans are not income or expense.
class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});

  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  static const Color background = Color(0xFF08090D);
  static const Color card = Color(0xFF10131A);
  static const Color cardLight = Color(0xFF181B22);
  static const Color peach = Color(0xFFE9A39B);
  static const Color border = Color(0xFF3A3438);
  static const Color muted = Color(0xFFA39A9C);
  static const Color green = Color(0xFF75D7B0);
  static const Color red = Color(0xFFE58B83);

  final supabase = Supabase.instance.client;
  final searchController = TextEditingController();

  List<Map<String, dynamic>> loans = [];
  List<Map<String, dynamic>> accounts = [];

  String filter = 'All'; // All | Lent | Borrowed
  bool isLoading = true;
  String? error;

  static const filters = ['All', 'Lent', 'Borrowed'];

  @override
  void initState() {
    super.initState();
    searchController.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  // ---------- helpers ----------

  String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _money(double v) => CurrencyService.format(v);

  String _prettyDate(String raw) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final d = DateTime.tryParse(raw.substring(0, 10));
    if (d == null) return raw;
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

  // ---------- funds: Card, Mobile Banking, Cash ----------

  static const List<String> funds = ['card', 'mobile_banking', 'cash'];

  String _fundName(String f) => f == 'card'
      ? 'Card'
      : f == 'mobile_banking'
      ? 'Mobile Banking'
      : 'Cash';

  // Any old type that is not Card / Mobile Banking counts as Cash.
  String _fundOf(Map<String, dynamic> a) {
    final t = a['account_type']?.toString() ?? '';
    return funds.contains(t) ? t : 'cash';
  }

  double _fundBalance(String f) => accounts
      .where((a) => _fundOf(a) == f)
      .fold<double>(0, (s, a) => s + _n(a['balance']));

  // The real account used for a fund. Money going OUT uses an account that
  // has enough money; money coming IN uses the first account.
  String _accountIdFor(String fund, double amount, {required bool moneyOut}) {
    final list = accounts.where((a) => _fundOf(a) == fund).toList();
    if (list.isEmpty) return '';
    if (!moneyOut) return list.first['id'].toString();
    list.sort((x, y) => _n(y['balance']).compareTo(_n(x['balance'])));
    final enough = list.where((a) => _n(a['balance']) >= amount);
    return (enough.isNotEmpty ? enough.first : list.first)['id'].toString();
  }

  List<DropdownMenuItem<String>> _fundItems() => [
    for (final f in funds)
      DropdownMenuItem(
        value: f,
        child: Text(
          '${_fundName(f)}  ·  ${_money(_fundBalance(f))}',
          overflow: TextOverflow.ellipsis,
        ),
      ),
  ];
  double _remaining(Map<String, dynamic> l) =>
      (_n(l['amount']) - _n(l['paid_amount'])).clamp(0, double.infinity);

  String _errorText(Object e) {
    if (e is PostgrestException) return e.message;
    return e.toString().replaceFirst('Exception: ', '');
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  double get receivable => loans
      .where((l) => l['direction'] == 'lent')
      .fold<double>(0, (s, l) => s + _remaining(l));

  double get payable => loans
      .where((l) => l['direction'] == 'borrowed')
      .fold<double>(0, (s, l) => s + _remaining(l));

  List<Map<String, dynamic>> get visible {
    final q = searchController.text.trim().toLowerCase();
    return loans.where((l) {
      if (filter == 'Lent' && l['direction'] != 'lent') return false;
      if (filter == 'Borrowed' && l['direction'] != 'borrowed') return false;
      if (q.isNotEmpty) {
        final text = '${l['party_name']} ${l['note'] ?? ''}'.toLowerCase();
        if (!text.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  // ---------- data ----------

  Future<void> _load() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) throw Exception('Please log in first.');

      final loanRows = await supabase
          .from('loans')
          .select()
          .eq('user_id', user.id)
          .order('loan_date', ascending: false)
          .order('created_at', ascending: false);

      Future<List<Map<String, dynamic>>> fetchAccounts() async =>
          List<Map<String, dynamic>>.from(
            await supabase
                .from('financial_accounts')
                .select('id, account_name, account_type, balance')
                .eq('user_id', user.id)
                .order('created_at'),
          );

      var accountRows = await fetchAccounts();

      // Make sure Card, Mobile Banking and Cash all exist.
      final missing = [
        for (final f in funds)
          if (!accountRows.any((a) => _fundOf(a) == f)) f,
      ];
      if (missing.isNotEmpty) {
        await supabase.from('financial_accounts').insert([
          for (final f in missing)
            {
              'user_id': user.id,
              'account_name': _fundName(f),
              'account_type': f,
              'balance': 0,
              'currency': 'BDT',
            },
        ]);
        accountRows = await fetchAccounts();
      }

      if (!mounted) return;
      setState(() {
        loans = List<Map<String, dynamic>>.from(loanRows);
        accounts = accountRows;
        isLoading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        error =
            'Could not load your loans. Check that the loans SQL script was run.';
      });
    }
  }

  // ---------- new entry ----------

  Future<void> _newEntry() async {
    final nameC = TextEditingController();
    final amountC = TextEditingController();
    final noteC = TextEditingController();

    var direction = 'lent';
    const partyType = 'person'; // kept for the database, not asked anymore
    var loanDate = DateTime.now();
    DateTime? dueDate;
    var fund = 'card'; // Card, Mobile Banking or Cash
    var saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheet) {
          Future<void> pickDate(bool isDue) async {
            final picked = await showDatePicker(
              context: context,
              initialDate: isDue ? (dueDate ?? loanDate) : loanDate,
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              setSheet(() => isDue ? dueDate = picked : loanDate = picked);
            }
          }

          Future<void> save() async {
            final amount = CurrencyService.parse(amountC.text);
            if (nameC.text.trim().isEmpty) {
              _message('Enter a name.');
              return;
            }
            if (amount == null || amount <= 0) {
              _message('Enter a valid amount.');
              return;
            }
            final accountId = _accountIdFor(
              fund,
              amount,
              moneyOut: direction == 'lent',
            );
            if (accountId.isEmpty) {
              _message('Could not find this fund. Please try again.');
              return;
            }

            setSheet(() => saving = true);
            try {
              await supabase.rpc(
                'add_loan',
                params: {
                  'p_direction': direction,
                  'p_party_name': nameC.text.trim(),
                  'p_party_type': partyType,
                  'p_amount': amount,
                  'p_note': noteC.text.trim().isEmpty
                      ? null
                      : noteC.text.trim(),
                  'p_loan_date': _key(loanDate),
                  'p_due_date': dueDate == null ? null : _key(dueDate!),
                  'p_account_id': accountId,
                },
              );
              if (sheetContext.mounted) Navigator.pop(sheetContext);
              await _load();
              _message('Entry added.');
            } catch (e) {
              setSheet(() => saving = false);
              _message('Could not save: ${_errorText(e)}');
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'New Entry',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _choice(
                          'I lent',
                          direction == 'lent',
                          green,
                          () => setSheet(() => direction = 'lent'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _choice(
                          'I borrowed',
                          direction == 'borrowed',
                          red,
                          () => setSheet(() => direction = 'borrowed'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameC,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration('Name'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountC,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration(
                      'Amount (${CurrencyService.symbol.trim()})',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _dateButton(
                          'Date',
                          _prettyDate(_key(loanDate)),
                          () => pickDate(false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _dateButton(
                          'Due (optional)',
                          dueDate == null
                              ? 'None'
                              : _prettyDate(_key(dueDate!)),
                          () => pickDate(true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: fund,
                    isExpanded: true,
                    dropdownColor: cardLight,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration(
                      direction == 'lent' ? 'Paid from' : 'Received into',
                    ),
                    items: _fundItems(),
                    onChanged: (v) => setSheet(() => fund = v ?? fund),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteC,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration('Note (optional)'),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: saving ? null : save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: peach,
                        foregroundColor: background,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: background,
                              ),
                            )
                          : const Text(
                              'Save',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _choice(String label, bool selected, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(.18) : card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? color : border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? color : Colors.white70,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _dateButton(String label, String value, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: muted, fontSize: 10.5)),
            const SizedBox(height: 3),
            Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(String label) {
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

  // ---------- details, repayments, delete ----------

  Future<void> _showDetails(Map<String, dynamic> loan) async {
    List<Map<String, dynamic>> payments = [];
    try {
      payments = List<Map<String, dynamic>>.from(
        await supabase
            .from('loan_payments')
            .select()
            .eq('loan_id', loan['id'])
            .order('payment_date', ascending: false)
            .order('created_at', ascending: false),
      );
    } catch (_) {}

    if (!mounted) return;

    final lent = loan['direction'] == 'lent';
    final remaining = _remaining(loan);
    final color = lent ? green : red;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * .8,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        loan['party_name']?.toString() ?? '',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete entry',
                      onPressed: () async {
                        Navigator.pop(sheetContext);
                        await _confirmDelete(loan);
                      },
                      icon: const Icon(Icons.delete_outline, color: red),
                    ),
                  ],
                ),
                Text(
                  '${lent ? 'Lent' : 'Borrowed'}'
                  ' · ${_prettyDate(loan['loan_date'].toString())}',
                  style: TextStyle(color: color, fontSize: 12.5),
                ),
                if ((loan['note']?.toString().trim() ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      loan['note'].toString(),
                      style: const TextStyle(color: muted, fontSize: 12.5),
                    ),
                  ),
                if (loan['due_date'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Due ${_prettyDate(loan['due_date'].toString())}',
                      style: const TextStyle(color: muted, fontSize: 12.5),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _stat('Total', _money(_n(loan['amount'])), Colors.white),
                    _stat('Paid', _money(_n(loan['paid_amount'])), green),
                    _stat('Remaining', _money(remaining), red),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'PAYMENTS',
                  style: TextStyle(
                    color: muted,
                    letterSpacing: 1.2,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Flexible(
                  child: payments.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            'No payments yet.',
                            style: TextStyle(color: muted),
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          children: [
                            for (final p in payments)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  _money(_n(p['amount'])),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  [
                                    _prettyDate(p['payment_date'].toString()),
                                    if ((p['note']?.toString().trim() ?? '')
                                        .isNotEmpty)
                                      p['note'].toString().trim(),
                                  ].join(' · '),
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 11.5,
                                  ),
                                ),
                                trailing: IconButton(
                                  onPressed: () async {
                                    Navigator.pop(sheetContext);
                                    await _deletePayment(p);
                                  },
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.white38,
                                    size: 20,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: remaining <= 0
                        ? null
                        : () async {
                            Navigator.pop(sheetContext);
                            await _recordPayment(loan);
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: peach,
                      foregroundColor: background,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      remaining <= 0
                          ? 'Settled'
                          : (lent
                                ? 'Record payment received'
                                : 'Record payment made'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: muted, fontSize: 11)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 14.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _recordPayment(Map<String, dynamic> loan) async {
    final remaining = _remaining(loan);
    // Left empty on purpose: the user types the amount themselves.
    final amountC = TextEditingController();
    final noteC = TextEditingController();
    var date = DateTime.now();
    // Start with the fund the loan used; if it has none, use Card.
    var fund = 'card';
    final loanAccount = accounts
        .where((a) => a['id'].toString() == loan['account_id']?.toString())
        .firstOrNull;
    if (loanAccount != null) fund = _fundOf(loanAccount);

    final lent = loan['direction'] == 'lent';

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          backgroundColor: cardLight,
          title: Text(
            lent ? 'Payment received' : 'Payment made',
            style: const TextStyle(color: Colors.white),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountC,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: Colors.white),
                  decoration:
                      _decoration(
                        'Amount (${CurrencyService.symbol.trim()})',
                      ).copyWith(
                        helperText: 'Remaining: ${_money(remaining)}',
                        helperStyle: const TextStyle(
                          color: muted,
                          fontSize: 11.5,
                        ),
                      ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: fund,
                  isExpanded: true,
                  dropdownColor: cardLight,
                  style: const TextStyle(color: Colors.white),
                  decoration: _decoration(lent ? 'Received into' : 'Paid from'),
                  items: _fundItems(),
                  onChanged: (v) => setDialog(() => fund = v ?? fund),
                ),
                const SizedBox(height: 12),
                _dateButton('Date', _prettyDate(_key(date)), () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setDialog(() => date = picked);
                }),
                const SizedBox(height: 12),
                TextField(
                  controller: noteC,
                  style: const TextStyle(color: Colors.white),
                  decoration: _decoration('Note (optional)'),
                ),
              ],
            ),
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    final amount = CurrencyService.parse(amountC.text);
    final note = noteC.text.trim();

    if (ok != true) return;
    if (amount == null || amount <= 0) {
      _message('Enter a valid amount.');
      return;
    }
    // A payment on money I lent comes IN; on money I borrowed it goes OUT.
    final accountId = _accountIdFor(fund, amount, moneyOut: !lent);
    if (accountId.isEmpty) {
      _message('Could not find this fund. Please try again.');
      return;
    }

    try {
      await supabase.rpc(
        'add_loan_payment',
        params: {
          'p_loan_id': loan['id'],
          'p_amount': amount,
          'p_account_id': accountId,
          'p_payment_date': _key(date),
          'p_note': note.isEmpty ? null : note,
        },
      );
      await _load();
      _message('Payment saved.');
    } catch (e) {
      _message('Could not save: ${_errorText(e)}');
    }
  }

  Future<void> _deletePayment(Map<String, dynamic> payment) async {
    try {
      await supabase.rpc(
        'delete_loan_payment',
        params: {'p_payment_id': payment['id']},
      );
      await _load();
      _message('Payment removed.');
    } catch (e) {
      _message('Could not remove: ${_errorText(e)}');
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> loan) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cardLight,
        title: const Text(
          'Delete this entry?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'The entry and all its payments will be removed. Any balance '
          'changes made by it are reversed.',
          style: TextStyle(color: muted),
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

    if (ok != true) return;

    try {
      await supabase.rpc('delete_loan', params: {'p_loan_id': loan['id']});
      await _load();
    } catch (e) {
      _message('Could not delete: ${_errorText(e)}');
    }
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: const BottomNavigation(currentIndex: -1),
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Loans & Ledger',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton.icon(
              onPressed: isLoading || error != null ? null : _newEntry,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New Entry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: peach,
                foregroundColor: background,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: peach))
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: peach,
                        foregroundColor: background,
                      ),
                      onPressed: () {
                        setState(() => isLoading = true);
                        _load();
                      },
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              color: peach,
              backgroundColor: card,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _summaryCard(
                          'Receivable',
                          receivable,
                          green,
                          Icons.arrow_upward,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _summaryCard(
                          'Payable',
                          payable,
                          red,
                          Icons.arrow_downward,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: searchController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Search by name...',
                      hintStyle: const TextStyle(color: muted, fontSize: 13.5),
                      prefixIcon: const Icon(Icons.search, color: muted),
                      filled: true,
                      fillColor: card,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: peach),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _filterBar(),
                  const SizedBox(height: 14),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Text(
                          loans.isEmpty
                              ? 'No entries yet. Tap "New Entry" to add one.'
                              : 'Nothing matches your search.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: muted),
                        ),
                      ),
                    )
                  else
                    for (final l in visible) _loanTile(l),
                ],
              ),
            ),
    );
  }

  Widget _summaryCard(String title, double amount, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: color.withOpacity(.18),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _money(amount),
              style: TextStyle(
                color: color,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterBar() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          for (final f in filters)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => filter = f),
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: filter == f ? peach : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      f,
                      style: TextStyle(
                        color: filter == f ? background : Colors.white70,
                        fontSize: 11.5,
                        fontWeight: filter == f
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _loanTile(Map<String, dynamic> l) {
    final lent = l['direction'] == 'lent';
    final color = lent ? green : red;
    final total = _n(l['amount']);
    final paid = _n(l['paid_amount']);
    final remaining = _remaining(l);
    final settled = remaining <= 0;

    final due = l['due_date'] == null
        ? null
        : DateTime.tryParse(l['due_date'].toString().substring(0, 10));
    final today = DateTime.now();
    final overdue =
        !settled &&
        due != null &&
        due.isBefore(DateTime(today.year, today.month, today.day));

    return GestureDetector(
      onTap: () async {
        await _showDetails(l);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: overdue ? red.withOpacity(.7) : border.withOpacity(.7),
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: color.withOpacity(.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    lent ? Icons.arrow_upward : Icons.arrow_downward,
                    color: color,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l['party_name']?.toString() ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: lent ? 'Lent' : 'Borrowed',
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _money(total),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _prettyDate(l['loan_date'].toString()),
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: total > 0 ? (paid / total).clamp(0.0, 1.0) : 0,
                minHeight: 5,
                backgroundColor: border,
                valueColor: const AlwaysStoppedAnimation<Color>(green),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Paid: ${_money(paid)}',
                  style: const TextStyle(
                    color: green,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (settled)
                  const Text(
                    'Settled',
                    style: TextStyle(
                      color: green,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                else
                  Text(
                    overdue
                        ? 'Overdue · Remaining: ${_money(remaining)}'
                        : 'Remaining: ${_money(remaining)}',
                    style: const TextStyle(
                      color: red,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
