import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../screens/expense/expense_screen.dart';
import '../screens/income/income_screen.dart';
import '../screens/menu/menu_screen.dart';
import '../screens/statistics/statistics_screen.dart';
import '../screens/transactions/transfer_screen.dart';
import '../services/guest_session.dart';
import '../utils/app_routes.dart';

/// The bottom bar shared by Home, Statistics, Transaction and More.
///
/// index: 0 Home, 1 Statistics, 2 (+ quick add), 3 Transaction, 4 More.
class BottomNavigation extends StatelessWidget {
  /// Which tab is highlighted.
  final int currentIndex;

  const BottomNavigation({super.key, required this.currentIndex});

  /// Home listens to this and reloads its numbers when you come back to it
  /// through the bar.
  static final ValueNotifier<int> homeRefresh = ValueNotifier<int>(0);

  static const Color _peach = AppColors.roseGold;
  static const Color _peachLight = AppColors.softPeach;
  static const Color _roseDeep = Color(0xFFB76E79);
  static const Color _background = AppColors.background;
  static const Color _cardLight = Color(0xFF181B22);
  static const Color _border = Color(0xFF3A3438);
  static const Color _green = Color(0xFF75D7B0);
  static const Color _red = Color(0xFFE58B83);
  static const Color _idle = Color(0xFF8E8588);

  // ---------- navigation ----------

  static bool _isHome(Route<dynamic> route) =>
      route.settings.name == AppRoutes.home || route.isFirst;

  /// Opens tab [index]. [from] is the tab you are on now.
  static Future<void> go(
    BuildContext context,
    int index, {
    required int from,
  }) async {
    if (index == 2) {
      await showAdd(context);
      return;
    }

    if (index == from) return;

    if (index == 0) {
      Navigator.popUntil(context, _isHome);
      homeRefresh.value++;
      return;
    }

    // Statistics and Transaction need an account; More works for guests too.
    if ((index == 1 || index == 3) && GuestSession.isGuest) {
      _requireLogin(context);
      return;
    }

    final Widget screen = index == 1
        ? const StatisticsScreen()
        : index == 3
        ? const TransferScreen()
        : const MenuScreen();

    if (from == 0) {
      // From Home: Home stays underneath, so Back returns to it.
      await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
      homeRefresh.value++;
    } else {
      // From another tab: swap tabs without piling screens up.
      await Navigator.pushAndRemoveUntil(
        context,
        PageRouteBuilder(
          pageBuilder: (_, _, _) => screen,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ),
        _isHome,
      );
    }
  }

  static void _requireLogin(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _cardLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Login Required',
          style: TextStyle(color: AppColors.primaryText),
        ),
        content: const Text(
          'To save and see your money data, please log in or register.',
          style: TextStyle(color: AppColors.secondaryText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              'Not now',
              style: TextStyle(color: AppColors.secondaryText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _peach,
              foregroundColor: _background,
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
              GuestSession.end();
              Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.welcome,
                (route) => false,
              );
            },
            child: const Text('Login or Register'),
          ),
        ],
      ),
    );
  }

  /// The "Quick Add" sheet (Income / Expense).
  static Future<void> showAdd(BuildContext context) async {
    if (GuestSession.isGuest) {
      _requireLogin(context);
      return;
    }

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _cardLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 4,
                width: 42,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Quick Add',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _sheetAction(
                      icon: Icons.add_circle_outline,
                      title: 'Income',
                      color: _green,
                      onTap: () => Navigator.pop(sheetContext, 'income'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _sheetAction(
                      icon: Icons.remove_circle_outline,
                      title: 'Expense',
                      color: _red,
                      onTap: () => Navigator.pop(sheetContext, 'expense'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null || !context.mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            choice == 'income' ? const IncomeScreen() : const ExpenseScreen(),
      ),
    );

    homeRefresh.value++;
  }

  static Widget _sheetAction({
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _border.withOpacity(.7)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 23),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.primaryText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 7, 7, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0A0D),
        border: Border(top: BorderSide(color: _border.withOpacity(.7))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _item(context, Icons.home_outlined, 'Home', 0),
            _item(context, Icons.bar_chart_rounded, 'Statistics', 1),
            GestureDetector(
              onTap: () => showAdd(context),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [_peachLight, _peach, _roseDeep],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _peach.withOpacity(.35),
                      blurRadius: 14,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: const Icon(Icons.add, color: _background, size: 28),
              ),
            ),
            _item(context, Icons.swap_horiz_rounded, 'Transaction', 3),
            _item(context, Icons.grid_view_rounded, 'More', 4),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, IconData icon, String label, int index) {
    final selected = currentIndex == index;

    return GestureDetector(
      onTap: () => go(context, index, from: currentIndex),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 58,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: selected ? _peach : _idle),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: selected ? _peach : _idle,
                fontSize: 8.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            const SizedBox(height: 3),
            Container(
              width: 22,
              height: 2,
              decoration: BoxDecoration(
                color: selected ? _peach : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
