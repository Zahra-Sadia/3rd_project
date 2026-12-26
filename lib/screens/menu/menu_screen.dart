import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../constants/app_colors.dart';
import '../../services/guest_session.dart';
import '../../utils/app_routes.dart';
import '../../widgets/app_logo.dart';
import '../bills/bill_reminder_screen.dart';
import '../support/support_center_screen.dart';

class MenuScreen extends StatelessWidget {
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

  const MenuScreen({super.key});

  // Colours come straight from AppColors (your app theme).
  static const Color background = AppColors.background;
  static const Color cardColor = AppColors.surface;
  static const Color accent = AppColors.roseGold;
  static const Color textColor = AppColors.primaryText;
  static const Color subTextColor = AppColors.secondaryText;
  static const Color borderColor = Color(0xFF3A3438);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,

      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        title: const Text(
          'Menu',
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
            // Account section
            const Text(
              'Account',
              style: TextStyle(
                color: subTextColor,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),

            const SizedBox(height: 12),
            //profile
            menuItem(
              context,
              icon: Icons.person_outline,
              title: 'Profile',
              subtitle: 'View and edit your profile',
              onTap: () {
                if (GuestSession.isGuest) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please log in to view your profile.'),
                    ),
                  );
                  return;
                }
                Navigator.pushNamed(context, AppRoutes.profile);
              },
            ),

            const SizedBox(height: 12),
            //settings
            menuItem(
              context,
              icon: Icons.settings_outlined,
              title: 'Settings',
              subtitle: 'Manage your app settings',
              onTap: () {
                Navigator.pushNamed(context, AppRoutes.settings);
              },
            ),

            const SizedBox(height: 12),
            //bills
            menuItem(
              context,
              icon: Icons.receipt_long_outlined,
              title: 'Bills & Reminders',
              subtitle: 'Track bills and get due-date alerts',
              onTap: () {
                if (GuestSession.isGuest) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please log in to manage your bills.'),
                    ),
                  );
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BillReminderScreen()),
                );
              },
            ),

            const SizedBox(height: 28),

            // Other section
            const Text(
              'Other',
              style: TextStyle(
                color: subTextColor,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),

            const SizedBox(height: 12),

            menuItem(
              context,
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
              context,
              icon: Icons.info_outline,
              title: 'About Fort Vault',
              subtitle: 'Information about the app',
              onTap: () {
                showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    backgroundColor: cardColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 6),
                        const AppLogo(fontSize: 32),
                        const SizedBox(height: 14),
                        const Text(
                          'Version 1.0.0',
                          style: TextStyle(color: subTextColor, fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Personal Money Management App',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: subTextColor, fontSize: 12),
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text(
                          'Close',
                          style: TextStyle(color: accent),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            const SizedBox(height: 12),

            if (GuestSession.isGuest)
              menuItem(
                context,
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
                context,
                icon: Icons.logout,
                title: 'Logout',
                subtitle: 'Sign out of your account',
                iconColor: Colors.redAccent,
                titleColor: Colors.redAccent,
                onTap: () => _confirmLogout(context),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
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
      if (!context.mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.login,
        (route) => false,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not log out. Please try again.')),
      );
    }
  }

  Widget menuItem(
    BuildContext context, {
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
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),

            const SizedBox(width: 15),

            Expanded(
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
            ),

            const Icon(Icons.arrow_forward_ios, color: subTextColor, size: 16),
          ],
        ),
      ),
    );
  }
}
