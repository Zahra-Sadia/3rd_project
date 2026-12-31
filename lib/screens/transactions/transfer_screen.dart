import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../widgets/bottom_navigation.dart';
import '../../services/currency_service.dart';

/// Moves money between two of the user's OWN funds (Card, Mobile Banking, Cash).
/// It is not counted as income or expense. Pops with `true` when saved.
class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key});

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  // Black & rose-gold theme (same values as AppColors)
  static const Color background = Color(0xFF08090D);
  static const Color card = Color(0xFF10131A);
  static const Color cardLight = Color(0xFF181B22);
  static const Color peach = Color(0xFFE9A39B);
  static const Color peachLight = Color(0xFFF2B8AE);
  static const Color border = Color(0xFF3A3438);
  static const Color muted = Color(0xFFA39A9C);
  static const Color red = Color(0xFFE58B83);

  final supabase = Supabase.instance.client;
  final amountController = TextEditingController();
  final noteController = TextEditingController();

  static const List<String> funds = ['card', 'mobile_banking', 'cash'];

  List<Map<String, dynamic>> accounts = [];
  String? fromFund;
  String? toFund;
  DateTime selectedDate = DateTime.now();

  List<Map<String, dynamic>> transfers = []; // recent transfers

  // Becomes true after a transfer is saved (returned when the screen closes)
  bool didSave = false;

  bool isLoading = true;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    amountController.addListener(() => setState(() {}));
    _loadAccounts();
  }

  @override
  void dispose() {
    amountController.dispose();
    noteController.dispose();
    super.dispose();
  }

  // ---------- helpers ----------

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String _money(double amount) => CurrencyService.format(amount);

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _errorText(Object error) {
    if (error is PostgrestException) return error.message;
    return error.toString().replaceFirst('Exception: ', '');
  }

  // Any old type that is not Card / Mobile Banking counts as Cash.
  String _fundOf(Map<String, dynamic> a) {
    final t = a['account_type']?.toString() ?? '';
    return funds.contains(t) ? t : 'cash';
  }

  List<Map<String, dynamic>> _accountsOf(String? fund) =>
      accounts.where((a) => _fundOf(a) == fund).toList();

  double _accBalance(Map<String, dynamic> a) =>
      (a['balance'] as num?)?.toDouble() ?? 0;

  // Total money in a fund.
  double _balance(String? fund) =>
      _accountsOf(fund).fold<double>(0, (sum, a) => sum + _accBalance(a));

  // The real account that pays: the one with the most money.
  Map<String, dynamic>? get _fromAccount {
    final list = _accountsOf(fromFund)
      ..sort((x, y) => _accBalance(y).compareTo(_accBalance(x)));
    return list.firstOrNull;
  }

  // The real account that receives the money.
  Map<String, dynamic>? get _toAccount => _accountsOf(toFund).firstOrNull;

  String _currency(Map<String, dynamic>? a) =>
      a?['currency']?.toString() ?? 'BDT';

  // What you type is in the chosen currency; this is the same amount in BDT.
  double get amount => CurrencyService.parse(amountController.text) ?? 0;

  bool get currenciesMatch => _currency(_fromAccount) == _currency(_toAccount);

  // ---------- data ----------

  Future<List<Map<String, dynamic>>> _fetchAccounts(String userId) async {
    return List<Map<String, dynamic>>.from(
      await supabase
          .from('financial_accounts')
          .select('id, account_name, account_type, balance, currency')
          .eq('user_id', userId)
          .order('created_at'),
    );
  }

  Future<void> _loadAccounts() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) throw Exception('Please log in first.');

      var rows = await _fetchAccounts(user.id);

      // Make sure Card, Mobile Banking and Cash all exist.
      bool has(String f) => rows.any((a) => _fundOf(a) == f);
      final missing = [
        for (final f in funds)
          if (!has(f)) f,
      ];
      if (missing.isNotEmpty) {
        await supabase.from('financial_accounts').insert([
          for (final f in missing)
            {
              'user_id': user.id,
              'account_name': _typeLabel(f),
              'account_type': f,
              'balance': 0,
              'currency': 'BDT',
            },
        ]);
        rows = await _fetchAccounts(user.id);
      }

      if (!mounted) return;

      await _loadTransfers();

      if (!mounted) return;

      setState(() {
        accounts = rows;

        // First time: pay from the fund with the most money.
        if (fromFund == null) {
          final sorted = [...funds]
            ..sort((x, y) => _balance(y).compareTo(_balance(x)));
          fromFund = sorted.first;
        }
        if (toFund == null || toFund == fromFund) {
          toFund = funds.firstWhere((f) => f != fromFund);
        }
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => isLoading = false);
      _message('Could not load your funds: ${_errorText(e)}');
    }
  }

  Future<void> _loadTransfers() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      transfers = List<Map<String, dynamic>>.from(
        await supabase
            .from('account_transfers')
            .select(
              'id, from_account_id, to_account_id, amount, note, transfer_date',
            )
            .eq('user_id', user.id)
            .order('transfer_date', ascending: false)
            .order('created_at', ascending: false)
            .limit(15),
      );
    } catch (e) {
      // The list is a bonus; the form still works without it.
    }
  }

  Future<void> _deleteTransfer(Map<String, dynamic> transfer) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cardLight,
        title: const Text(
          'Delete this transfer?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'The money goes back to the fund it came from.',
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
      await supabase.rpc(
        'delete_account_transfer',
        params: {'p_transfer_id': transfer['id']},
      );
      didSave = true;
      await _loadAccounts();
    } catch (e) {
      if (mounted) _message('Could not delete: ${_errorText(e)}');
    }
  }

  String _typeLabel(String? type) {
    if (type == 'card') return 'Card';
    if (type == 'mobile_banking') return 'Mobile Banking';
    return 'Cash';
  }

  // Transfers are stored by account id; show them as a fund name.
  String _accountLabel(String? id) {
    final a = accounts.where((x) => x['id'].toString() == id).firstOrNull;
    return a == null ? 'Fund' : _typeLabel(_fundOf(a));
  }

  Future<void> _chooseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (picked != null) setState(() => selectedDate = picked);
  }

  void _swap() {
    setState(() {
      final temp = fromFund;
      fromFund = toFund;
      toFund = temp;
    });
  }

  void _onFromChanged(String? value) {
    if (value == null) return;

    setState(() {
      fromFund = value;
      if (toFund == value) toFund = funds.firstWhere((f) => f != value);
    });
  }

  void _onToChanged(String? value) {
    if (value == null) return;

    setState(() {
      toFund = value;
      if (fromFund == value) fromFund = funds.firstWhere((f) => f != value);
    });
  }

  Future<void> _save() async {
    final from = _fromAccount;
    final to = _toAccount;

    if (fromFund == null || toFund == null || fromFund == toFund) {
      _message('Choose two different funds.');
      return;
    }

    if (from == null || to == null) {
      _message('Could not find these funds. Please try again.');
      return;
    }

    if (amount <= 0) {
      _message('Enter a valid amount.');
      return;
    }

    if (!currenciesMatch) {
      _message('Both funds must use the same currency.');
      return;
    }

    if (amount > _balance(fromFund)) {
      _message('Not enough balance in the source fund.');
      return;
    }

    if (amount > _accBalance(from)) {
      _message(
        'Your ${_typeLabel(fromFund)} money is split in more than one '
        'account. Please transfer ${_money(_accBalance(from))} or less.',
      );
      return;
    }

    setState(() => isSaving = true);

    try {
      await supabase.rpc(
        'transfer_between_accounts',
        params: {
          'p_from_account_id': from['id'],
          'p_to_account_id': to['id'],
          'p_amount': amount,
          'p_note': noteController.text.trim().isEmpty
              ? null
              : noteController.text.trim(),
          'p_transfer_date': _dateKey(selectedDate),
        },
      );

      if (!mounted) return;

      didSave = true;
      amountController.clear();
      noteController.clear();
      await _loadAccounts();
      if (!mounted) return;
      setState(() => isSaving = false);
      _message('Transfer completed.');
    } catch (e) {
      if (!mounted) return;

      setState(() => isSaving = false);
      _message('Could not transfer: ${_errorText(e)}');
    }
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pop(context, didSave);
      },
      child: Scaffold(
        backgroundColor: background,
        bottomNavigationBar: const BottomNavigation(currentIndex: 3),
        appBar: AppBar(
          backgroundColor: background,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'Transfer Money',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 21),
          ),
        ),
        body: isLoading
            ? const Center(child: CircularProgressIndicator(color: peach))
            : ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: peach.withOpacity(.35)),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.swap_horiz, color: peach, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Move money between Card, Mobile Banking and Cash. '
                            'A transfer is not counted as income or expense.',
                            style: TextStyle(
                              color: muted,
                              fontSize: 12,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),
                  _label('From'),
                  _fundDropdown(fromFund, _onFromChanged),
                  const SizedBox(height: 6),
                  Text(
                    'Available: ${_money(_balance(fromFund))}',
                    style: const TextStyle(color: muted, fontSize: 11.5),
                  ),

                  const SizedBox(height: 10),
                  Center(
                    child: GestureDetector(
                      onTap: _swap,
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: card,
                          shape: BoxShape.circle,
                          border: Border.all(color: peach.withOpacity(.5)),
                        ),
                        child: const Icon(
                          Icons.swap_vert,
                          color: peach,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  _label('To'),
                  _fundDropdown(toFund, _onToChanged),
                  const SizedBox(height: 6),
                  Text(
                    'Current: ${_money(_balance(toFund))}',
                    style: const TextStyle(color: muted, fontSize: 11.5),
                  ),

                  const SizedBox(height: 22),
                  _label('Amount'),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: const TextStyle(color: Colors.white, fontSize: 18),
                    decoration: _decoration('Enter amount').copyWith(
                      prefixText: '${CurrencyService.symbol} ',
                      prefixStyle: const TextStyle(color: peach, fontSize: 18),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      style: TextButton.styleFrom(foregroundColor: peach),
                      onPressed: () {
                        final full = _balance(fromFund);
                        amountController.text = CurrencyService.inputText(full);
                      },
                      child: const Text('Transfer full balance'),
                    ),
                  ),

                  if (!currenciesMatch)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'These funds use different currencies, so money '
                        'cannot be moved between them.',
                        style: TextStyle(color: red, fontSize: 12, height: 1.5),
                      ),
                    )
                  else if (amount > 0)
                    _afterTransferPreview(),

                  const SizedBox(height: 12),
                  _label('Note (optional)'),
                  TextField(
                    controller: noteController,
                    style: const TextStyle(color: Colors.white),
                    decoration: _decoration('e.g. Cash deposited to bKash'),
                  ),

                  const SizedBox(height: 18),
                  _label('Date'),
                  OutlinedButton.icon(
                    onPressed: _chooseDate,
                    icon: const Icon(Icons.calendar_month, size: 18),
                    label: Text(
                      '${selectedDate.day.toString().padLeft(2, '0')}/'
                      '${selectedDate.month.toString().padLeft(2, '0')}/'
                      '${selectedDate.year}',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: peach,
                      side: const BorderSide(color: peach),
                      padding: const EdgeInsets.all(15),
                    ),
                  ),

                  const SizedBox(height: 28),
                  SizedBox(
                    height: 52,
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
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: background,
                              ),
                            )
                          : const Text(
                              'Transfer',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 28),
                  _recentTransfers(),
                ],
              ),
      ),
    );
  }

  Widget _recentTransfers() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'RECENT TRANSFERS',
          style: TextStyle(
            color: muted,
            letterSpacing: 1.3,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        if (transfers.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: Text('No transfers yet.', style: TextStyle(color: muted)),
            ),
          )
        else
          for (final t in transfers)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border.withOpacity(.6)),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFF211E22),
                    child: Icon(Icons.swap_horiz, color: peachLight, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_accountLabel(t['from_account_id']?.toString())}'
                          '  →  ${_accountLabel(t['to_account_id']?.toString())}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          [
                            t['transfer_date'].toString().substring(0, 10),
                            if ((t['note']?.toString().trim() ?? '').isNotEmpty)
                              t['note'].toString().trim(),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _money((t['amount'] as num?)?.toDouble() ?? 0),
                    style: const TextStyle(
                      color: peach,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete transfer',
                    onPressed: () => _deleteTransfer(t),
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.white38,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _afterTransferPreview() {
    final enough = amount <= _balance(fromFund);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border.withOpacity(.7)),
      ),
      child: enough
          ? Column(
              children: [
                _previewRow(
                  _typeLabel(fromFund),
                  _money(_balance(fromFund) - amount),
                ),
                const SizedBox(height: 6),
                _previewRow(
                  _typeLabel(toFund),
                  _money(_balance(toFund) + amount),
                ),
              ],
            )
          : const Text(
              'This is more than the available balance.',
              style: TextStyle(color: red, fontSize: 12),
            ),
    );
  }

  Widget _previewRow(String name, String after) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '$name after transfer',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ),
        Text(
          after,
          style: const TextStyle(
            color: peachLight,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _fundDropdown(String? value, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      dropdownColor: cardLight,
      style: const TextStyle(color: Colors.white),
      decoration: _decoration('Select fund'),
      items: [
        for (final f in funds)
          DropdownMenuItem<String>(
            value: f,
            child: Text(
              '${_typeLabel(f)}  ·  ${_money(_balance(f))}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    );
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: muted, fontSize: 14),
      filled: true,
      fillColor: cardLight,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: border.withOpacity(.8)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: peach),
      ),
    );
  }
}
