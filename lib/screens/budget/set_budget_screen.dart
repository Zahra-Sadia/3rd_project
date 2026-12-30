import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../categories/category_helpers.dart';
import '../../widgets/bottom_navigation.dart';

/// Budget screen: one total budget for a month that starts on the day you
/// set it, plus a limit for each of your own expense categories.
class SetBudgetScreen extends StatefulWidget {
  /// Table your `add_income_expense_record` function writes into.
  final String recordsTable;

  const SetBudgetScreen({super.key, required this.recordsTable});

  @override
  State<SetBudgetScreen> createState() => _SetBudgetScreenState();
}

class _SetBudgetScreenState extends State<SetBudgetScreen>
    with SingleTickerProviderStateMixin {
  // Black & rose-gold theme (same values as AppColors)
  static const Color background = Color(0xFF08090D);
  static const Color card = Color(0xFF10131A);
  static const Color cardLight = Color(0xFF181B22);
  static const Color peach = Color(0xFFE9A39B);
  static const Color peachLight = Color(0xFFF2B8AE);
  static const Color border = Color(0xFF3A3438);
  static const Color muted = Color(0xFFA39A9C);
  static const Color green = Color(0xFF75D7B0);
  static const Color red = Color(0xFFE58B83);
  static const Color plum = Color(0xFF8E5F8F); // the flowing water (front)
  static const Color plumDark = Color(0xFF6B456C); // the flowing water (back)

  static const List<String> _monthsShort = [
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

  final supabase = Supabase.instance.client;
  late final AnimationController _wave;

  bool isLoading = true;
  String? loadError;

  // The budget month: starts on the day the budget was set.
  late DateTime cycleStart;
  late DateTime cycleEnd;
  DateTime? savedStart; // start date stored in the database (null = no budget)
  bool ended = false; // the last budget month is over

  double totalLimit = 0;
  double totalSpent = 0;

  List<Map<String, dynamic>> categories = [];
  Map<String, double> spentBy = {};
  bool showAll = false;

  @override
  void initState() {
    super.initState();
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    cycleStart = _today();
    cycleEnd = _cycleEnd(cycleStart);
    _load();
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  // ---------- helpers ----------

  DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  // One month later, minus one day (30 Dec -> 29 Jan).
  DateTime _cycleEnd(DateTime start) {
    final year = start.month == 12 ? start.year + 1 : start.year;
    final month = start.month == 12 ? 1 : start.month + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    final next = DateTime(year, month, math.min(start.day, lastDay));
    return next.subtract(const Duration(days: 1));
  }

  String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String _short(DateTime d) => '${d.day} ${_monthsShort[d.month - 1]}';

  String _money(double amount) {
    final text = amount
        .abs()
        .toStringAsFixed(0)
        .replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
          (match) => '${match[1]},',
        );
    return '৳$text';
  }

  double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------- data ----------

  Future<void> _load() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) throw Exception('Please log in first.');

      final today = _today();

      final budgetRows = List<Map<String, dynamic>>.from(
        await supabase
            .from('budgets')
            .select()
            .eq('user_id', user.id)
            .lte('month', _key(today))
            .order('month', ascending: false)
            .limit(1),
      );

      var start = today;
      DateTime? saved;
      var limit = 0.0;
      var over = false;

      if (budgetRows.isNotEmpty) {
        final row = budgetRows.first;
        final s = DateTime.tryParse(row['month'].toString().substring(0, 10));

        if (s != null) {
          if (!today.isAfter(_cycleEnd(s))) {
            start = s;
            saved = s;
            limit = _n(row['limit_amount']);
          } else {
            over = true;
          }
        }
      }

      final end = _cycleEnd(start);

      final categoryRows = List<Map<String, dynamic>>.from(
        await supabase
            .from('categories')
            .select('id, name, icon, color, planned_amount')
            .eq('user_id', user.id)
            .eq('category_type', 'expense')
            .eq('period_key', 'all')
            .order('created_at'),
      );

      final recordRows = List<Map<String, dynamic>>.from(
        await supabase
            .from(widget.recordsTable)
            .select('amount, category_id')
            .eq('user_id', user.id)
            .eq('record_type', 'expense')
            .gte('record_date', _key(start))
            .lte('record_date', _key(end)),
      );

      var spent = 0.0;
      final byCategory = <String, double>{};

      for (final row in recordRows) {
        final amount = _n(row['amount']);
        spent += amount;
        final id = row['category_id']?.toString();
        if (id != null) byCategory[id] = (byCategory[id] ?? 0) + amount;
      }

      if (!mounted) return;

      setState(() {
        cycleStart = start;
        cycleEnd = end;
        savedStart = saved;
        ended = over;
        totalLimit = limit;
        totalSpent = spent;
        categories = categoryRows;
        spentBy = byCategory;
        isLoading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        loadError = 'Could not load your budget. Please try again.';
      });
    }
  }

  // ---------- edit total budget ----------

  Future<void> _editTotal() async {
    // Left empty on purpose: the user types their own amount.
    final amountC = TextEditingController();
    var start = savedStart ?? _today();

    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          backgroundColor: cardLight,
          title: const Text(
            'Total budget',
            style: TextStyle(color: Colors.white),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: amountC,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(color: Colors.white, fontSize: 18),
                  decoration: _decoration('Enter your amount').copyWith(
                    prefixText: '৳ ',
                    prefixStyle: const TextStyle(color: peach, fontSize: 18),
                    helperText: totalLimit > 0
                        ? 'Current budget: ${_money(totalLimit)}'
                        : 'Your budget for one month',
                    helperStyle: const TextStyle(color: muted, fontSize: 11.5),
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () async {
                    final today = _today();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: start,
                      firstDate: today.subtract(const Duration(days: 31)),
                      lastDate: today,
                    );
                    if (picked != null) setDialog(() => start = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_month,
                          color: peach,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Starts on',
                                style: TextStyle(color: muted, fontSize: 10.5),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_short(start)} ${start.year}  →  '
                                '${_short(_cycleEnd(start))}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel', style: TextStyle(color: muted)),
            ),
            if (savedStart != null)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'remove'),
                child: const Text('Remove', style: TextStyle(color: red)),
              ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: peach,
                foregroundColor: background,
              ),
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (action == null) return;

    final user = supabase.auth.currentUser;
    if (user == null) {
      _message('Please log in first.');
      return;
    }

    try {
      if (action == 'remove') {
        if (savedStart != null) {
          await supabase
              .from('budgets')
              .delete()
              .eq('user_id', user.id)
              .eq('month', _key(savedStart!));
        }
      } else {
        var amount = double.tryParse(amountC.text.trim()) ?? 0;
        // Empty box while editing: keep the current amount (e.g. only the
        // start date was changed).
        if (amount <= 0 && savedStart != null && totalLimit > 0) {
          amount = totalLimit;
        }
        if (amount <= 0) {
          _message('Enter a budget amount.');
          return;
        }

        await supabase.from('budgets').upsert({
          'user_id': user.id,
          'month': _key(start),
          'limit_amount': amount,
        }, onConflict: 'user_id,month');

        // The start date was moved: drop the old row.
        if (savedStart != null && _key(savedStart!) != _key(start)) {
          await supabase
              .from('budgets')
              .delete()
              .eq('user_id', user.id)
              .eq('month', _key(savedStart!));
        }
      }

      await _load();
    } catch (e) {
      _message('Could not save your budget. Please try again.');
    }
  }

  // ---------- edit a category budget ----------

  Future<void> _editCategory(Map<String, dynamic> category) async {
    final current = _n(category['planned_amount']);
    // Left empty on purpose: the user types their own amount.
    final amountC = TextEditingController();

    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cardLight,
        title: Text(
          category['name']?.toString() ?? 'Category',
          style: const TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: amountC,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(color: Colors.white, fontSize: 18),
          decoration: _decoration('Enter your amount').copyWith(
            prefixText: '৳ ',
            prefixStyle: const TextStyle(color: peach, fontSize: 18),
            helperText: current > 0
                ? 'Current budget: ${_money(current)}'
                : 'Budget for this category',
            helperStyle: const TextStyle(color: muted, fontSize: 11.5),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel', style: TextStyle(color: muted)),
          ),
          if (current > 0)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'remove'),
              child: const Text('Remove', style: TextStyle(color: red)),
            ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: peach,
              foregroundColor: background,
            ),
            onPressed: () => Navigator.pop(dialogContext, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (action == null) return;

    final amount = action == 'remove'
        ? 0.0
        : (double.tryParse(amountC.text.trim()) ?? 0);

    // Empty box while editing: keep the current amount.
    if (action == 'save' && amount <= 0 && current > 0) return;

    if (action == 'save' && amount <= 0) {
      _message('Enter a budget amount.');
      return;
    }

    try {
      await supabase
          .from('categories')
          .update({'planned_amount': amount})
          .eq('id', category['id']);
      await _load();
    } catch (e) {
      _message('Could not save. Please try again.');
    }
  }

  Future<void> _addCategory() async {
    if (await showCategoryDialog(context)) await _load();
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
          'Budget',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 21),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: peach))
          : loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      loadError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: muted),
                    ),
                    const SizedBox(height: 14),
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
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
                children: [
                  _periodPill(),
                  const SizedBox(height: 14),
                  _totalCard(),
                  const SizedBox(height: 22),
                  _categorySection(),
                ],
              ),
            ),
    );
  }

  Widget _periodPill() {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border.withOpacity(.8)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_month, color: peach, size: 16),
            const SizedBox(width: 8),
            Text(
              '${_short(cycleStart)} – ${_short(cycleEnd)} ${cycleEnd.year}',
              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _totalCard() {
    final hasLimit = totalLimit > 0;
    final left = totalLimit - totalSpent;
    final over = hasLimit && left < 0;
    final fraction = hasLimit ? (totalSpent / totalLimit).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: peach.withOpacity(.35)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF33252A), Color(0xFF14111A), Color(0xFF0E0F13)],
        ),
      ),
      child: Column(
        children: [
          GestureDetector(
            onTap: _editTotal,
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                const Text(
                  'Total budget',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: Colors.white70,
                  size: 18,
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: peach,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, color: background, size: 15),
                      const SizedBox(width: 5),
                      Text(
                        'Set budget',
                        style: const TextStyle(
                          color: background,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: _editTotal,
            child: SizedBox(
              width: 176,
              height: 176,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _wave,
                    builder: (context, _) => CustomPaint(
                      size: const Size(176, 176),
                      painter: _WavePainter(
                        // a small wave is always visible, like a calm tank
                        fraction: hasLimit ? math.max(fraction, 0.05) : 0.05,
                        phase: _wave.value,
                        color: plum,
                        backColor: plumDark,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Spent',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 6),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _money(totalSpent),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 6),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        hasLimit ? 'of ${_money(totalLimit)}' : 'Set budget',
                        style: TextStyle(
                          color: hasLimit ? Colors.white : peachLight,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          shadows: const [
                            Shadow(color: Colors.black54, blurRadius: 6),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Divider(color: border, height: 1),
          const SizedBox(height: 12),
          _amountRow('Spent', _money(totalSpent), Colors.white),
          const SizedBox(height: 8),
          if (hasLimit)
            _amountRow(
              over ? 'Over by' : 'Left',
              _money(left.abs()),
              over ? red : green,
            )
          else
            _amountRow('Left', '—', muted),
          if (ended) ...[
            const SizedBox(height: 12),
            const Text(
              'Your last budget month has ended. Tap the circle to start a '
              'new one.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 11.5, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  Widget _amountRow(String label, String value, Color color) {
    return Row(
      children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 13)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _categorySection() {
    final shown = showAll ? categories : categories.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Category budgets',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _addCategory,
              style: TextButton.styleFrom(foregroundColor: peach),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('New'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border.withOpacity(.7)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: categories.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(22),
                  child: Center(
                    child: Text(
                      'No categories yet. Tap "New" to create one.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 12.5),
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (final c in shown) _categoryRow(c),
                    if (categories.length > 3)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
                        child: GestureDetector(
                          onTap: () => setState(() => showAll = !showAll),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: cardLight,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              showAll
                                  ? 'Show less'
                                  : 'All categories (${categories.length})',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _categoryRow(Map<String, dynamic> c) {
    final color = categoryColorFor(c['color']);
    final limit = _n(c['planned_amount']);
    final spent = spentBy[c['id'].toString()] ?? 0;
    final over = limit > 0 && spent > limit;

    return InkWell(
      onTap: () => _editCategory(c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withOpacity(.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    categoryIconFor(c['icon']),
                    color: color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c['name']?.toString() ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        limit > 0
                            ? '${_money(spent)} of ${_money(limit)}'
                            : 'Spent ${_money(spent)}',
                        style: TextStyle(
                          color: over ? red : muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (limit > 0)
                  Icon(
                    Icons.edit_outlined,
                    color: muted.withOpacity(.8),
                    size: 18,
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: peach.withOpacity(.16),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Text(
                      'Set',
                      style: TextStyle(
                        color: peach,
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            if (limit > 0) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (spent / limit).clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: border,
                  valueColor: AlwaysStoppedAnimation<Color>(over ? red : color),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: muted, fontSize: 14),
      filled: true,
      fillColor: card,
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

// A round "tank" that fills up with a moving wave as you spend.
class _WavePainter extends CustomPainter {
  final double fraction; // 0..1 how full
  final double phase; // 0..1 animation
  final Color color;
  final Color backColor;

  _WavePainter({
    required this.fraction,
    required this.phase,
    required this.color,
    required this.backColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final circle = Rect.fromCircle(center: center, radius: radius - 1);

    // dark glass background
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()..color = const Color(0xFF1A1D24),
    );

    canvas.save();
    canvas.clipPath(Path()..addOval(circle));

    final level = size.height * (1 - fraction);

    void wave(double shift, double amplitude, Color waveColor) {
      final path = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width; x += 2) {
        final y =
            level +
            math.sin((x / size.width + phase + shift) * 2 * math.pi) *
                amplitude;
        path.lineTo(x, y);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = waveColor);
    }

    wave(0.5, 5, backColor.withOpacity(.85));
    wave(0, 6, color);

    canvas.restore();

    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..color = const Color(0xFF3A3438)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) =>
      old.phase != phase ||
      old.fraction != fraction ||
      old.color != color ||
      old.backColor != backColor;
}
