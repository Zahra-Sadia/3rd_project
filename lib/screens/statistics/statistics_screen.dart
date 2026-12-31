import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../widgets/bottom_navigation.dart';
import '../categories/category_helpers.dart';
import '../../services/currency_service.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  // Black & rose-gold theme (same values as AppColors)
  static const Color background = Color(0xFF08090D); // AppColors.background
  static const Color card = Color(0xFF10131A); // AppColors.surface
  static const Color peach = Color(0xFFE9A39B); // AppColors.roseGold
  static const Color peachLight = Color(0xFFF2B8AE); // AppColors.softPeach
  static const Color muted = Color(0xFFA39A9C);
  static const Color green = Color(0xFF75D7B0);
  static const Color red = Color(0xFFE58B83);
  static const Color border = Color(0xFF3A3438); // rose-tinted border

  // TODO: change this to the table that your `add_income_expense_record`
  // Supabase function inserts into (it must have: user_id, record_type,
  // amount, record_date).
  static const String recordsTable = 'income_expense_records';

  final supabase = Supabase.instance.client;

  List<Map<String, dynamic>> accounts = [];
  Map<String, Map<String, dynamic>> categoryInfo = {}; // id -> category

  // Actual income / expense records
  List<Map<String, dynamic>> periodRecords = []; // selected Week/Month/Year
  List<Map<String, dynamic>> sixMonthRecords = []; // last 6 months

  // Expenses with their account (loaded separately, so a missing column
  // can never break the whole screen).
  List<Map<String, dynamic>> accountRecords = [];

  bool isLoading = true;
  String? errorMessage;

  String selectedPeriod = 'Month';

  DateTime get now => DateTime.now();

  DateTime get periodStart {
    if (selectedPeriod == 'Week') {
      final today = DateTime(now.year, now.month, now.day);
      return today.subtract(Duration(days: today.weekday - 1));
    }

    if (selectedPeriod == 'Year') {
      return DateTime(now.year, 1, 1);
    }

    return DateTime(now.year, now.month, 1);
  }

  DateTime get periodEnd {
    if (selectedPeriod == 'Week') {
      return periodStart.add(const Duration(days: 6));
    }

    if (selectedPeriod == 'Year') {
      return DateTime(now.year, 12, 31);
    }

    return DateTime(now.year, now.month + 1, 0);
  }

  String dateKey(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _loadStatistics();
  }

  Future<void> _loadStatistics() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in to view your statistics.');
      }

      final accountResponse = await supabase
          .from('financial_accounts')
          .select('id, account_name, account_type, provider, balance, currency')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final periodRecordResponse = await supabase
          .from(recordsTable)
          .select('record_type, amount, record_date, description, category_id')
          .eq('user_id', user.id)
          .gte('record_date', dateKey(periodStart))
          .lte('record_date', dateKey(periodEnd));

      final sixMonthStart = DateTime(now.year, now.month - 5, 1);
      final sixMonthEnd = DateTime(now.year, now.month + 1, 0);

      final sixMonthResponse = await supabase
          .from(recordsTable)
          .select('record_type, amount, record_date')
          .eq('user_id', user.id)
          .gte('record_date', dateKey(sixMonthStart))
          .lte('record_date', dateKey(sixMonthEnd));

      final categoryResponse = await supabase
          .from('categories')
          .select('id, name, icon, color')
          .eq('user_id', user.id);

      try {
        final accountRecordResponse = await supabase
            .from(recordsTable)
            .select('record_type, amount, account_id')
            .eq('user_id', user.id)
            .eq('record_type', 'expense')
            .gte('record_date', dateKey(periodStart))
            .lte('record_date', dateKey(periodEnd));
        accountRecords = List<Map<String, dynamic>>.from(accountRecordResponse);
      } catch (_) {
        accountRecords = [];
      }

      accounts = List<Map<String, dynamic>>.from(accountResponse);
      categoryInfo = {
        for (final c in List<Map<String, dynamic>>.from(categoryResponse))
          c['id'].toString(): c,
      };
      periodRecords = List<Map<String, dynamic>>.from(periodRecordResponse);
      sixMonthRecords = List<Map<String, dynamic>>.from(sixMonthResponse);
    } catch (e) {
      errorMessage = e.toString();
    }

    if (mounted) {
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> _changePeriod(String period) async {
    if (selectedPeriod == period) return;

    setState(() {
      selectedPeriod = period;
    });

    await _loadStatistics();
  }

  double _amount(Map<String, dynamic> category) {
    return (category['planned_amount'] as num?)?.toDouble() ?? 0;
  }

  double get totalBalance {
    return accounts.fold<double>(
      0,
      (total, account) =>
          total + ((account['balance'] as num?)?.toDouble() ?? 0),
    );
  }

  // Everything added with "Add Income" in the selected period.
  double get plannedIncome => _sumRecords('income');

  // Everything added with "Add Expense" in the selected period.
  double get plannedExpenses => _sumRecords('expense');

  // Savings = income - expenses.
  double get plannedSavings => plannedIncome - plannedExpenses;

  double get remainingBalance => totalBalance;

  // Savings percentage = savings / income x 100
  double get savingsRate {
    if (plannedIncome <= 0) return 0;

    return (plannedSavings / plannedIncome) * 100;
  }

  double _sumRecords(String type) {
    return periodRecords
        .where((r) => r['record_type'] == type)
        .fold<double>(0, (sum, r) => sum + _recordAmount(r));
  }

  double _recordAmount(Map<String, dynamic> record) {
    return (record['amount'] as num?)?.toDouble() ?? 0;
  }

  static const List<String> _monthNames = [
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

  static const List<String> _weekNames = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  // Actual income & expense grouped by day (Week / Month)
  // or by month (Year).
  List<_ActivityBar> get activityBars {
    final isYear = selectedPeriod == 'Year';

    // Month / Year stop at today (or this month), so the newest data is
    // always at the right end. Older days are reached by swiping.
    final count = isYear
        ? now.month
        : selectedPeriod == 'Month'
        ? now.day
        : periodEnd.difference(periodStart).inDays + 1;

    final income = List<double>.filled(count, 0);
    final expense = List<double>.filled(count, 0);

    for (final record in periodRecords) {
      final date = DateTime.tryParse(record['record_date'].toString());
      if (date == null) continue;

      final index = isYear
          ? date.month - 1
          : DateTime(
              date.year,
              date.month,
              date.day,
            ).difference(periodStart).inDays;

      if (index < 0 || index >= count) continue;

      final amount = _recordAmount(record);

      if (record['record_type'] == 'income') {
        income[index] += amount;
      } else if (record['record_type'] == 'expense') {
        expense[index] += amount;
      }
    }

    return List.generate(count, (i) {
      final label = isYear
          ? _monthNames[i]
          : selectedPeriod == 'Week'
          ? _weekNames[i]
          : '${i + 1}';

      return _ActivityBar(label, income[i], expense[i]);
    });
  }

  // Actual savings (income - expense) for each of the last 6 months.
  List<_MonthSaving> get sixMonthSavings {
    final current = now;

    final months = List.generate(
      6,
      (i) => DateTime(current.year, current.month - 5 + i, 1),
    );

    final income = List<double>.filled(6, 0);
    final expense = List<double>.filled(6, 0);

    for (final record in sixMonthRecords) {
      final date = DateTime.tryParse(record['record_date'].toString());
      if (date == null) continue;

      final index =
          (date.year - months.first.year) * 12 +
          (date.month - months.first.month);

      if (index < 0 || index >= 6) continue;

      final amount = _recordAmount(record);

      if (record['record_type'] == 'income') {
        income[index] += amount;
      } else if (record['record_type'] == 'expense') {
        expense[index] += amount;
      }
    }

    return List.generate(
      6,
      (i) => _MonthSaving(
        _monthNames[months[i].month - 1],
        income[i] - expense[i],
      ),
    );
  }

  // Expenses grouped by their category (older entries: by their note).
  List<Map<String, dynamic>> get expenseCategories {
    final palette = [for (final c in categoryColors) c.value];
    final totals = <String, double>{};
    final style = <String, Map<String, dynamic>>{};

    for (final r in periodRecords.where((r) => r['record_type'] == 'expense')) {
      final info = categoryInfo[r['category_id']?.toString()];
      final note = r['description']?.toString().trim() ?? '';
      final name = info != null
          ? info['name']?.toString() ?? 'Other'
          : (note.isEmpty ? 'Other' : note);

      totals[name] = (totals[name] ?? 0) + _recordAmount(r);
      if (info != null) style[name] = info;
    }

    final list = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return [
      for (var i = 0; i < list.length; i++)
        {
          'name': list[i].key,
          'planned_amount': list[i].value,
          'color': style[list[i].key]?['color'] ?? palette[i % palette.length],
          'icon': style[list[i].key]?['icon'] ?? Icons.sell_outlined.codePoint,
        },
    ];
  }

  // Same colours as the Goals screen.
  static const List<Color> _donutPalette = categoryColors;

  // Only three funds exist: Card, Mobile Banking and Cash.
  String _fundName(Map<String, dynamic> a) {
    final type = a['account_type']?.toString() ?? '';
    if (type == 'card') return 'Card';
    if (type == 'mobile_banking') return 'Mobile Banking';
    return 'Cash';
  }

  // Expenses of the selected period, grouped by fund.
  List<_DonutSlice> get spendingByAccount {
    final names = {for (final a in accounts) a['id'].toString(): _fundName(a)};
    final totals = <String, double>{};
    for (final r in accountRecords) {
      final name = names[r['account_id']?.toString()] ?? 'Cash';
      totals[name] = (totals[name] ?? 0) + _recordAmount(r);
    }
    final list = totals.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (var i = 0; i < list.length; i++)
        _DonutSlice(
          list[i].key,
          list[i].value,
          _donutPalette[i % _donutPalette.length],
        ),
    ];
  }

  // Current balance of each fund (only funds with money in them).
  List<_DonutSlice> get balanceByAccount {
    final totals = <String, double>{};
    for (final a in accounts) {
      final name = _fundName(a);
      totals[name] =
          (totals[name] ?? 0) + ((a['balance'] as num?)?.toDouble() ?? 0);
    }
    final list = totals.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (var i = 0; i < list.length; i++)
        _DonutSlice(
          list[i].key,
          list[i].value,
          _donutPalette[i % _donutPalette.length],
        ),
    ];
  }

  // Big thin ring + list. Used by all three pie cards.
  Widget _donutBlock({
    required List<_DonutSlice> slices,
    required String centerTop,
    required String centerBottom,
  }) {
    final total = slices.fold<double>(0, (s, e) => s + e.value);

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final ring = math.min(box.maxWidth, 300.0);
            return SizedBox(
              width: ring,
              height: ring,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: Size(ring, ring),
                    painter: _DonutPainter(slices: slices, trackColor: border),
                  ),
                  SizedBox(
                    width: ring * .6,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          centerBottom,
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            centerTop,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        ...slices.map((slice) {
          final percent = total > 0 ? slice.value / total * 100 : 0.0;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            child: Row(
              children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: slice.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        slice.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        money(slice.value),
                        style: const TextStyle(color: muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${percent.toStringAsFixed(percent == percent.roundToDouble() ? 0 : 1)}%',
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // 1) Income vs expense donut
  Widget _incomeExpenseDonutCard() {
    final slices = [
      if (plannedIncome > 0) _DonutSlice('Income', plannedIncome, green),
      if (plannedExpenses > 0) _DonutSlice('Expenses', plannedExpenses, red),
    ];

    if (slices.isEmpty) {
      return cardContainer(
        child: emptyMessage('Add income and expenses to see this chart.'),
      );
    }

    return cardContainer(
      child: _donutBlock(
        slices: slices,
        centerTop: money(plannedSavings),
        centerBottom: 'Savings',
      ),
    );
  }

  // 2) Spending by account donut
  Widget _spendingByAccountCard() {
    final slices = spendingByAccount;

    if (slices.isEmpty) {
      return cardContainer(
        child: emptyMessage('No expenses added for $periodLabel.'),
      );
    }

    return cardContainer(
      child: _donutBlock(
        slices: slices,
        centerTop: money(plannedExpenses),
        centerBottom: 'Spent',
      ),
    );
  }

  // 3) Balance split donut
  Widget _balanceDonutCard() {
    final slices = balanceByAccount;

    if (slices.isEmpty) {
      return cardContainer(
        child: emptyMessage('Add money to a fund to see the split.'),
      );
    }

    return cardContainer(
      child: _donutBlock(
        slices: slices,
        centerTop: money(totalBalance),
        centerBottom: 'Balance',
      ),
    );
  }

  // Amounts are saved in BDT and shown in the chosen currency.
  String money(double amount) => CurrencyService.format(amount, decimals: true);

  Color _categoryColor(dynamic value) {
    if (value is num) {
      return categoryColorFor(value);
    }
    return peach;
  }

  IconData _categoryIcon(dynamic value) {
    if (value is num) {
      return IconData(value.toInt(), fontFamily: 'MaterialIcons');
    }
    return Icons.category_outlined;
  }

  String get periodLabel {
    if (selectedPeriod == 'Week') {
      return 'This week';
    }
    if (selectedPeriod == 'Year') {
      return 'This year';
    }
    return 'This month';
  }

  Widget sectionTitle(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(color: muted, fontSize: 11)),
          ],
        ],
      ),
    );
  }

  Widget cardContainer({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 0.8),
      ),
      child: child,
    );
  }

  Widget emptyMessage(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, fontSize: 12, height: 1.5),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      bottomNavigationBar: const BottomNavigation(currentIndex: 1),
      appBar: AppBar(
        backgroundColor: background,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Statistics',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 21,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _loadStatistics,
            icon: const Icon(Icons.refresh, color: peach),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: peach))
          : errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, color: red, size: 35),
                    const SizedBox(height: 12),
                    Text(
                      errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: muted),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: peach,
                        foregroundColor: background,
                      ),
                      onPressed: _loadStatistics,
                      child: const Text('Try Again'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              color: peach,
              backgroundColor: card,
              onRefresh: _loadStatistics,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
                children: [
                  const Text(
                    'Your money, explained',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                  const SizedBox(height: 18),

                  _periodSelector(),

                  const SizedBox(height: 20),

                  _summaryCards(),

                  const SizedBox(height: 25),

                  sectionTitle(
                    'Income and expense share',
                    subtitle: 'How your money moved · $periodLabel',
                  ),
                  _incomeExpenseDonutCard(),

                  const SizedBox(height: 25),

                  sectionTitle(
                    selectedPeriod == 'Year'
                        ? 'Monthly activity'
                        : 'Daily activity',
                    subtitle: 'Income and expenses · $periodLabel',
                  ),
                  _dailyActivityCard(),

                  const SizedBox(height: 25),

                  sectionTitle(
                    'Income trend',
                    subtitle: 'Line graph of income · $periodLabel',
                  ),
                  _lineGraphCard(
                    values: activityBars.map((b) => b.income).toList(),
                    labels: activityBars.map((b) => b.label).toList(),
                    color: green,
                    emptyText:
                        'No income recorded for ${periodLabel.toLowerCase()}.',
                  ),

                  const SizedBox(height: 25),

                  sectionTitle(
                    'Expense trend',
                    subtitle: 'Line graph of expenses · $periodLabel',
                  ),
                  _lineGraphCard(
                    values: activityBars.map((b) => b.expense).toList(),
                    labels: activityBars.map((b) => b.label).toList(),
                    color: red,
                    emptyText:
                        'No expenses recorded for ${periodLabel.toLowerCase()}.',
                  ),

                  const SizedBox(height: 25),

                  sectionTitle(
                    'Expense categories',
                    subtitle: 'Where your money goes · by category',
                  ),
                  _categoriesCard(),

                  const SizedBox(height: 25),

                  sectionTitle(
                    'Where your balance sits',
                    subtitle:
                        'Share of Card, Mobile Banking and Cash in your balance',
                  ),
                  _balanceDonutCard(),

                  const SizedBox(height: 25),

                  sectionTitle(
                    'Spending by fund',
                    subtitle: 'Card, mobile banking and cash · $periodLabel',
                  ),
                  _spendingByAccountCard(),

                  const SizedBox(height: 25),

                  sectionTitle('Savings rate'),
                  _savingsRateCard(),

                  const SizedBox(height: 25),

                  sectionTitle(
                    'Savings · last 6 months',
                    subtitle: 'Income minus expenses',
                  ),
                  _sixMonthSavingsCard(),

                  const SizedBox(height: 15),
                ],
              ),
            ),
    );
  }

  Widget _periodSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: ['Week', 'Month', 'Year'].map((period) {
          final isSelected = selectedPeriod == period;

          return Expanded(
            child: GestureDetector(
              onTap: () => _changePeriod(period),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: isSelected ? peach : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  period,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isSelected ? background : muted,
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _summaryCards() {
    return Row(
      children: [
        Expanded(
          child: _summaryCard(
            title: 'Income',
            amount: money(plannedIncome),
            color: green,
            icon: Icons.arrow_downward_rounded,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _summaryCard(
            title: 'Expenses',
            amount: money(plannedExpenses),
            color: red,
            icon: Icons.arrow_upward_rounded,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: _summaryCard(
            title: 'Savings',
            amount: money(plannedSavings),
            color: peach,
            icon: Icons.savings_outlined,
          ),
        ),
      ],
    );
  }

  Widget _summaryCard({
    required String title,
    required String amount,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 13, 8, 13),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: border, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 17),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(color: muted, fontSize: 11)),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            periodLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 9),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: muted, fontSize: 11)),
      ],
    );
  }

  Widget _categoriesCard() {
    if (expenseCategories.isEmpty) {
      return cardContainer(
        child: emptyMessage('No expenses added for $periodLabel.'),
      );
    }

    return cardContainer(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total expenses',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              Text(
                money(plannedExpenses),
                style: const TextStyle(
                  color: peach,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          const Divider(color: border),
          ...expenseCategories.map((category) {
            final amount = _amount(category);
            final percentage = plannedExpenses > 0
                ? (amount / plannedExpenses * 100)
                : 0.0;

            final color = _categoryColor(category['color']);

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      _categoryIcon(category['icon']),
                      color: color,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category['name']?.toString() ?? 'Category',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: LinearProgressIndicator(
                            value: (percentage / 100).clamp(0.0, 1.0),
                            minHeight: 5,
                            backgroundColor: border,
                            valueColor: AlwaysStoppedAnimation<Color>(color),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(amount),
                        style: const TextStyle(
                          color: peach,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${percentage.toStringAsFixed(1)}%',
                        style: const TextStyle(color: muted, fontSize: 10),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _dailyActivityCard() {
    final bars = activityBars;
    final hasData = bars.any((bar) => bar.income > 0 || bar.expense > 0);

    final totalIncome = bars.fold<double>(0, (sum, bar) => sum + bar.income);
    final totalExpense = bars.fold<double>(0, (sum, bar) => sum + bar.expense);

    // Week fits the screen; Month and Year scroll sideways.
    final groupWidth = selectedPeriod == 'Week'
        ? 0.0
        : (selectedPeriod == 'Year' ? 38.0 : 28.0);

    return cardContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _legendDot(green, 'Income'),
              const SizedBox(width: 16),
              _legendDot(red, 'Expense'),
            ],
          ),
          const SizedBox(height: 16),
          if (!hasData)
            emptyMessage(
              'No income or expenses recorded for ${periodLabel.toLowerCase()}.',
            )
          else
            _scrollChart(
              height: 200,
              itemCount: bars.length,
              itemWidth: groupWidth,
              top: () {
                final peak = bars.fold<double>(
                  0,
                  (m, b) => math.max(m, math.max(b.income, b.expense)),
                );
                return peak <= 0 ? 1.0 : peak * 1.1;
              }(),
              topPadding: 0,
              labelDy: 2,
              lastLabel: 2,
              painterBuilder: (showAxis) => _ActivityChartPainter(
                bars: bars,
                incomeColor: green,
                expenseColor: red,
                gridColor: border,
                labelColor: muted,
                showAxis: showAxis,
              ),
            ),
          const SizedBox(height: 14),
          const Divider(color: border),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Income',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              Text(
                money(totalIncome),
                style: const TextStyle(
                  color: green,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Expenses',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              Text(
                money(totalExpense),
                style: const TextStyle(
                  color: red,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // A chart with a fixed value axis on the left and a sideways-scrolling
  // plot. It opens at the newest data (today) - swipe right to see older days.
  Widget _scrollChart({
    required double height,
    required int itemCount,
    required double itemWidth,
    required double top,
    required double topPadding,
    required double labelDy,
    required int lastLabel,
    required CustomPainter Function(bool showAxis) painterBuilder,
  }) {
    const axisWidth = 34.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth - axisWidth;
        final width = math.max(available, itemCount * itemWidth);

        return SizedBox(
          height: height,
          child: Row(
            children: [
              SizedBox(
                width: axisWidth,
                height: height,
                child: CustomPaint(
                  painter: _AxisPainter(
                    top: top,
                    topPadding: topPadding,
                    bottomPadding: 22,
                    labelDy: labelDy,
                    lastLabel: lastLabel,
                  ),
                ),
              ),
              Expanded(
                child: _EndScroller(
                  key: ValueKey('$selectedPeriod-$itemCount'),
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: CustomPaint(painter: painterBuilder(false)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // One line graph (a single series) with area fill, used for the
  // income line and the expense line.
  Widget _lineGraphCard({
    required List<double> values,
    required List<String> labels,
    required Color color,
    required String emptyText,
  }) {
    final hasData = values.any((v) => v > 0);
    final total = values.fold<double>(0, (s, v) => s + v);
    final highest = values.isEmpty ? 0.0 : values.reduce(math.max);
    final highestIndex = values.indexOf(highest);
    final average = values.isEmpty ? 0.0 : total / values.length;

    final pointWidth = selectedPeriod == 'Week'
        ? 0.0
        : (selectedPeriod == 'Year' ? 38.0 : 26.0);

    return cardContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!hasData)
            emptyMessage(emptyText)
          else
            _scrollChart(
              height: 180,
              itemCount: values.length,
              itemWidth: pointWidth,
              top: highest <= 0 ? 1.0 : highest * 1.1,
              topPadding: 8,
              labelDy: -5,
              lastLabel: 3,
              painterBuilder: (showAxis) => _LineChartPainter(
                values: values,
                labels: labels,
                lineColor: color,
                gridColor: border,
                labelColor: muted,
                showAxis: showAxis,
              ),
            ),
          const SizedBox(height: 14),
          const Divider(color: border),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total', style: TextStyle(color: muted, fontSize: 12)),
              Text(
                money(total),
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                selectedPeriod == 'Year' ? 'Monthly average' : 'Daily average',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              Text(
                money(average),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (highest > 0) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Highest',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                Text(
                  '${money(highest)} · ${labels[highestIndex]}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _sixMonthSavingsCard() {
    final months = sixMonthSavings;
    final total = months.fold<double>(0, (sum, month) => sum + month.amount);
    final average = total / months.length;

    return cardContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sixMonthRecords.isEmpty)
            emptyMessage('Record income and expenses to see your savings.')
          else
            SizedBox(
              width: double.infinity,
              height: 190,
              child: CustomPaint(
                painter: _SavingsChartPainter(
                  months: months,
                  positiveColor: peach,
                  negativeColor: red,
                  gridColor: border,
                  labelColor: muted,
                ),
              ),
            ),
          const SizedBox(height: 14),
          const Divider(color: border),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '6-month savings',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              Text(
                money(total),
                style: TextStyle(
                  color: total >= 0 ? peach : red,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Monthly average',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              Text(
                money(average),
                style: TextStyle(
                  color: average >= 0 ? Colors.white : red,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _savingsRateCard() {
    final progress = (savingsRate / 100).clamp(0.0, 1.0);

    return cardContainer(
      child: Row(
        children: [
          SizedBox(
            width: 100,
            height: 100,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 100,
                  height: 100,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 8,
                    backgroundColor: border,
                    valueColor: const AlwaysStoppedAnimation<Color>(peach),
                  ),
                ),
                Text(
                  plannedIncome > 0
                      ? '${savingsRate.toStringAsFixed(1)}%'
                      : '—',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your savings rate',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  plannedIncome > 0
                      ? 'You saved ${money(plannedSavings)} from ${money(plannedIncome)} income.'
                      : 'Add income to calculate your savings rate.',
                  style: const TextStyle(
                    color: muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chart data + painters (no extra package needed)
// ---------------------------------------------------------------------------

class _ActivityBar {
  final String label;
  final double income;
  final double expense;

  const _ActivityBar(this.label, this.income, this.expense);
}

class _MonthSaving {
  final String label;
  final double amount;

  const _MonthSaving(this.label, this.amount);
}

String _compactMoney(double value) => CurrencyService.compact(value);

void _drawText(
  Canvas canvas,
  String text,
  Offset topCenter,
  TextStyle style, {
  bool centered = true,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  painter.paint(
    canvas,
    centered
        ? Offset(topCenter.dx - painter.width / 2, topCenter.dy)
        : topCenter,
  );
}

// Grouped bars: green = actual income, red = actual expense.
class _ActivityChartPainter extends CustomPainter {
  final List<_ActivityBar> bars;
  final Color incomeColor;
  final Color expenseColor;
  final Color gridColor;
  final Color labelColor;
  final bool showAxis;

  _ActivityChartPainter({
    required this.bars,
    required this.incomeColor,
    required this.expenseColor,
    required this.gridColor,
    required this.labelColor,
    this.showAxis = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;

    const labelHeight = 22.0;
    final plotHeight = size.height - labelHeight;

    final peak = bars.fold<double>(
      0,
      (maxValue, bar) => math.max(maxValue, math.max(bar.income, bar.expense)),
    );

    final top = peak <= 0 ? 1.0 : peak * 1.1;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;

    const labelStyle = TextStyle(color: Color(0xFFA39A9C), fontSize: 8.5);

    // Horizontal grid lines with value labels
    for (int i = 0; i <= 3; i++) {
      final y = plotHeight * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);

      if (i < 3 && showAxis) {
        _drawText(
          canvas,
          _compactMoney(top * (1 - i / 3)),
          Offset(2, y + 2),
          labelStyle,
          centered: false,
        );
      }
    }

    final slot = size.width / bars.length;
    final barWidth = math.min(slot * 0.3, 10.0);

    for (int i = 0; i < bars.length; i++) {
      final bar = bars[i];
      final centerX = slot * i + slot / 2;

      void drawBar(double value, double left, Color color) {
        if (value <= 0) return;

        final height = math.max(value / top * plotHeight, 2.0);

        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(left, plotHeight - height, barWidth, height),
            topLeft: const Radius.circular(3),
            topRight: const Radius.circular(3),
          ),
          Paint()..color = color,
        );
      }

      drawBar(bar.income, centerX - barWidth - 1, incomeColor);
      drawBar(bar.expense, centerX + 1, expenseColor);

      _drawText(
        canvas,
        bar.label,
        Offset(centerX, plotHeight + 7),
        TextStyle(color: labelColor, fontSize: 9),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// One bar per month: positive savings above the baseline, negative below.
class _SavingsChartPainter extends CustomPainter {
  final List<_MonthSaving> months;
  final Color positiveColor;
  final Color negativeColor;
  final Color gridColor;
  final Color labelColor;

  _SavingsChartPainter({
    required this.months,
    required this.positiveColor,
    required this.negativeColor,
    required this.gridColor,
    required this.labelColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (months.isEmpty) return;

    const topPadding = 18.0;
    const bottomPadding = 24.0;
    final plotHeight = size.height - topPadding - bottomPadding;

    final maxValue = math.max(
      0.0,
      months.map((m) => m.amount).reduce(math.max),
    );
    final minValue = math.min(
      0.0,
      months.map((m) => m.amount).reduce(math.min),
    );

    final range = (maxValue - minValue) == 0 ? 1.0 : maxValue - minValue;
    final baseline = topPadding + (maxValue / range) * plotHeight;

    canvas.drawLine(
      Offset(0, baseline),
      Offset(size.width, baseline),
      Paint()
        ..color = gridColor
        ..strokeWidth = 1,
    );

    final slot = size.width / months.length;
    final barWidth = math.min(slot * 0.5, 34.0);

    for (int i = 0; i < months.length; i++) {
      final month = months[i];
      final centerX = slot * i + slot / 2;
      final isCurrent = i == months.length - 1;
      final positive = month.amount >= 0;

      final height = month.amount == 0
          ? 0.0
          : math.max(month.amount.abs() / range * plotHeight, 2.0);

      final barColor = (positive ? positiveColor : negativeColor).withValues(
        alpha: isCurrent ? 1.0 : 0.55,
      );

      if (height > 0) {
        final rect = Rect.fromLTWH(
          centerX - barWidth / 2,
          positive ? baseline - height : baseline,
          barWidth,
          height,
        );

        canvas.drawRRect(
          positive
              ? RRect.fromRectAndCorners(
                  rect,
                  topLeft: const Radius.circular(6),
                  topRight: const Radius.circular(6),
                )
              : RRect.fromRectAndCorners(
                  rect,
                  bottomLeft: const Radius.circular(6),
                  bottomRight: const Radius.circular(6),
                ),
          Paint()..color = barColor,
        );
      }

      // Value label
      final labelY = positive ? baseline - height - 14 : baseline + height + 3;

      _drawText(
        canvas,
        _compactMoney(month.amount),
        Offset(centerX, labelY),
        TextStyle(
          color: positive ? Colors.white : negativeColor,
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
        ),
      );

      // Month label
      _drawText(
        canvas,
        month.label,
        Offset(centerX, size.height - bottomPadding + 8),
        TextStyle(
          color: isCurrent ? positiveColor : labelColor,
          fontSize: 10,
          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// Single-series line graph with soft area fill and dots.
class _LineChartPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color lineColor;
  final Color gridColor;
  final Color labelColor;
  final bool showAxis;

  _LineChartPainter({
    required this.values,
    required this.labels,
    required this.lineColor,
    required this.gridColor,
    required this.labelColor,
    this.showAxis = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    const bottomPadding = 22.0;
    const topPadding = 8.0;
    final leftPadding = showAxis ? 30.0 : 6.0;
    final plotHeight = size.height - bottomPadding - topPadding;
    final plotWidth = size.width - leftPadding - 8;

    final peak = values.reduce(math.max);
    final top = peak <= 0 ? 1.0 : peak * 1.1;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;

    const labelStyle = TextStyle(color: Color(0xFFA39A9C), fontSize: 8.5);

    for (int i = 0; i <= 3; i++) {
      final y = topPadding + plotHeight * i / 3;
      canvas.drawLine(Offset(leftPadding, y), Offset(size.width, y), gridPaint);
      if (showAxis) {
        _drawText(
          canvas,
          _compactMoney(top * (1 - i / 3)),
          Offset(0, y - 5),
          labelStyle,
          centered: false,
        );
      }
    }

    final count = values.length;
    final step = count > 1 ? plotWidth / (count - 1) : 0.0;

    Offset point(int i) {
      final x = count > 1
          ? leftPadding + step * i
          : leftPadding + plotWidth / 2;
      final y = topPadding + plotHeight - (values[i] / top * plotHeight);
      return Offset(x, y);
    }

    final line = Path()..moveTo(point(0).dx, point(0).dy);
    for (int i = 1; i < count; i++) {
      line.lineTo(point(i).dx, point(i).dy);
    }

    // soft area under the line
    final area = Path.from(line)
      ..lineTo(point(count - 1).dx, topPadding + plotHeight)
      ..lineTo(point(0).dx, topPadding + plotHeight)
      ..close();

    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.28),
            lineColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, topPadding, size.width, plotHeight)),
    );

    canvas.drawPath(
      line,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // dots only where there is money, so empty days stay clean
    for (int i = 0; i < count; i++) {
      if (values[i] > 0) {
        canvas.drawCircle(point(i), 3.2, Paint()..color = lineColor);
        canvas.drawCircle(
          point(i),
          1.4,
          Paint()..color = const Color(0xFF10131A),
        );
      }
    }

    // x labels: show every label for short ranges, otherwise skip some
    final every = count > 14 ? 5 : 1;
    for (int i = 0; i < count; i++) {
      if (i % every != 0) continue;
      _drawText(
        canvas,
        labels[i],
        Offset(point(i).dx, size.height - bottomPadding + 7),
        TextStyle(color: labelColor, fontSize: 9),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _DonutSlice {
  final String label;
  final double value;
  final Color color;

  const _DonutSlice(this.label, this.value, this.color);
}

// Thin ring with rounded ends, drawn with Flutter's own canvas.
class _DonutPainter extends CustomPainter {
  final List<_DonutSlice> slices;
  final Color trackColor;

  _DonutPainter({required this.slices, required this.trackColor});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 7.0;
    const gap = 0.035; // tiny space between colours
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - stroke / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final total = slices.fold<double>(
      0,
      (s, e) => s + (e.value > 0 ? e.value : 0),
    );
    if (total <= 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = trackColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      return;
    }

    final parts = slices.where((e) => e.value > 0).toList();
    final capAngle = stroke / radius;
    var start = -math.pi / 2;

    for (final slice in parts) {
      final sweep = slice.value / total * math.pi * 2;
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;

      if (parts.length == 1) {
        canvas.drawArc(rect, start, math.pi * 2, false, paint);
      } else {
        // Very small parts still get a visible dot.
        var visible = sweep - gap - capAngle;
        if (visible < 0.004) visible = 0.004;
        canvas.drawArc(
          rect,
          start + (sweep - visible) / 2,
          visible,
          false,
          paint,
        );
      }

      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// Fixed value labels (left side) for the scrolling charts.
class _AxisPainter extends CustomPainter {
  final double top;
  final double topPadding;
  final double bottomPadding;
  final double labelDy;
  final int lastLabel; // last grid-line index that gets a label

  _AxisPainter({
    required this.top,
    required this.topPadding,
    required this.bottomPadding,
    required this.labelDy,
    required this.lastLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final plotHeight = size.height - bottomPadding - topPadding;
    const style = TextStyle(color: Color(0xFFA39A9C), fontSize: 8.5);

    for (int i = 0; i <= lastLabel; i++) {
      final y = topPadding + plotHeight * i / 3;
      _drawText(
        canvas,
        _compactMoney(top * (1 - i / 3)),
        Offset(0, y + labelDy),
        style,
        centered: false,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// Horizontal scroller that starts at the right end (today / newest data).
class _EndScroller extends StatefulWidget {
  final Widget child;

  const _EndScroller({super.key, required this.child});

  @override
  State<_EndScroller> createState() => _EndScrollerState();
}

class _EndScrollerState extends State<_EndScroller> {
  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_controller.hasClients) {
        _controller.jumpTo(_controller.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      child: widget.child,
    );
  }
}
