import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../constants/app_colors.dart';
import '../../services/backup_services.dart';
import '../../services/guest_session.dart';
import '../../utils/app_routes.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/bottom_navigation.dart';
import '../settings/settings_dialogs.dart';
import '../support/support_center_screen.dart';

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  // Colours come straight from AppColors (your app theme).
  static const Color background = AppColors.background;
  static const Color cardColor = AppColors.surface;
  static const Color accent = AppColors.roseGold;
  static const Color textColor = AppColors.primaryText;
  static const Color subTextColor = AppColors.secondaryText;
  static const Color borderColor = Color(0xFF3A3438);

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  static const Color background = MenuScreen.background;
  static const Color cardColor = MenuScreen.cardColor;
  static const Color accent = MenuScreen.accent;
  static const Color textColor = MenuScreen.textColor;
  static const Color subTextColor = MenuScreen.subTextColor;
  static const Color borderColor = MenuScreen.borderColor;

  bool backingUp = false;
  DateTime? lastBackup;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  // Writes "Fort Vault" in the same font as AppLogo (Playwrite US Modern).
  static Widget _brandText(String text, {required TextStyle style}) {
    const brand = 'Fort Vault';
    final parts = text.split(brand);
    final spans = <InlineSpan>[];
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isNotEmpty)
        spans.add(TextSpan(text: parts[i], style: style));
      if (i < parts.length - 1) {
        spans.add(
          TextSpan(
            text: brand,
            style: GoogleFonts.playwriteUsModern(
              color: style.color ?? AppColors.primaryText,
              fontSize: (style.fontSize ?? 14) + 1,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.5,
            ),
          ),
        );
      }
    }
    return Text.rich(TextSpan(children: spans));
  }

  // ---------------- saved preferences ----------------

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    // The "Hide balances" option was removed, so clear any old saved value.
    // Otherwise balances could stay hidden with no way to turn them back on.
    await prefs.remove('settings_hide_balances');
    if (!mounted) return;

    if (!GuestSession.isGuest) {
      final last = await BackupService.lastBackupAt();
      if (!mounted) return;
      setState(() => lastBackup = last);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // Returns true when the user is a guest (and tells them to log in).
  bool _blockGuest(String what) {
    if (!GuestSession.isGuest) return false;
    _message('Please log in to $what.');
    return true;
  }

  // ---------------- backup ----------------

  String _backupSubtitle() {
    if (backingUp) return 'Backing up...';
    final t = lastBackup;
    if (t == null) return 'Save a copy of your records';
    String two(int n) => n.toString().padLeft(2, '0');
    return 'Last backup: ${two(t.day)}/${two(t.month)}/${t.year} '
        '${two(t.hour)}:${two(t.minute)}';
  }

  Future<void> _backupNow() async {
    if (_blockGuest('back up your data')) return;
    if (backingUp) return;
    setState(() => backingUp = true);
    try {
      await BackupService.createBackup();
      final last = await BackupService.lastBackupAt();
      if (!mounted) return;
      setState(() => lastBackup = last);
      _message('Backup saved successfully.');
    } catch (e) {
      debugPrint('Backup error: $e');
      if (!mounted) return;
      _message('Backup failed. Please try again.');
    } finally {
      if (mounted) setState(() => backingUp = false);
    }
  }

  // ---------------- screen ----------------

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          color: subTextColor,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      bottomNavigationBar: const BottomNavigation(currentIndex: 4),
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        title: const Text(
          'More',
          style: TextStyle(
            color: textColor,
            fontSize: 24,
            fontWeight: FontWeight.w600,
          ),
        ),
        iconTheme: const IconThemeData(color: textColor),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ---------- Account ----------
            _sectionTitle('Account'),
            menuItem(
              icon: Icons.person_outline,
              title: 'Profile',
              subtitle: 'View and edit your profile',
              onTap: () {
                if (_blockGuest('view your profile')) return;
                Navigator.pushNamed(context, AppRoutes.profile);
              },
            ),

            const SizedBox(height: 28),

            // ---------- Privacy & Data ----------
            _sectionTitle('Privacy & Data'),
            menuItem(
              icon: Icons.cloud_upload_outlined,
              title: 'Back up my data',
              subtitle: _backupSubtitle(),
              onTap: _backupNow,
            ),
            const SizedBox(height: 12),
            menuItem(
              icon: Icons.file_download_outlined,
              title: 'Export my data',
              subtitle: 'Export your financial records',
              onTap: () {
                if (_blockGuest('export your data')) return;
                showExportDialog(context);
              },
            ),
            const SizedBox(height: 12),
            menuItem(
              icon: Icons.delete_outline_rounded,
              title: 'Delete account',
              subtitle: 'Permanently delete your account',
              iconColor: Colors.redAccent,
              titleColor: Colors.redAccent,
              onTap: () {
                if (_blockGuest('manage your account')) return;
                showDeleteAccountDialog(context);
              },
            ),

            const SizedBox(height: 28),

            // ---------- Other ----------
            _sectionTitle('Other'),
            menuItem(
              icon: Icons.support_agent_outlined,
              title: 'Help & Support',
              subtitle: 'FAQ, report a problem, send feedback',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SupportCenterScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            menuItem(
              icon: Icons.info_outline,
              title: 'About Fort Vault',
              subtitle: 'Information about the app',
              onTap: _showAbout,
            ),
            const SizedBox(height: 12),
            if (GuestSession.isGuest)
              menuItem(
                icon: Icons.login_rounded,
                title: 'Login or Register',
                subtitle: 'Create an account to save your data',
                onTap: () {
                  GuestSession.end();
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppRoutes.welcome,
                    (route) => false,
                  );
                },
              )
            else
              menuItem(
                icon: Icons.logout,
                title: 'Logout',
                subtitle: 'Sign out of your account',
                iconColor: Colors.redAccent,
                titleColor: Colors.redAccent,
                onTap: _confirmLogout,
              ),
          ],
        ),
      ),
    );
  }

  void _showAbout() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            SizedBox(height: 6),
            AppLogo(fontSize: 32),
            SizedBox(height: 14),
            Text(
              'Version 1.0.0',
              style: TextStyle(color: subTextColor, fontSize: 12),
            ),
            SizedBox(height: 6),
            Text(
              'Personal Money Management App',
              textAlign: TextAlign.center,
              style: TextStyle(color: subTextColor, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close', style: TextStyle(color: accent)),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cardColor,
        title: const Text('Log out?', style: TextStyle(color: textColor)),
        content: const Text(
          'You will need to log in again to see your data.',
          style: TextStyle(color: subTextColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel', style: TextStyle(color: subTextColor)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Log out',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await Supabase.instance.client.auth.signOut();
      GuestSession.end();
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.login,
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      _message('Could not log out. Please try again.');
    }
  }

  // ---------------- row widgets ----------------

  Widget _iconBox(IconData icon, Color iconColor) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: accent.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: iconColor, size: 24),
    );
  }

  BoxDecoration get _cardDecoration => BoxDecoration(
    color: cardColor,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: borderColor),
  );

  Widget _texts(String title, String subtitle, Color titleColor) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _brandText(
            title,
            style: TextStyle(
              color: titleColor,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          _brandText(
            subtitle,
            style: const TextStyle(color: subTextColor, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget menuItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color iconColor = accent,
    Color titleColor = textColor,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: _cardDecoration,
        child: Row(
          children: [
            _iconBox(icon, iconColor),
            const SizedBox(width: 15),
            _texts(title, subtitle, titleColor),
            const Icon(Icons.arrow_forward_ios, color: subTextColor, size: 16),
          ],
        ),
      ),
    );
  }
}
