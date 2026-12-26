import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants/app_colors.dart';
import '../../theme/app_settings.dart';
import 'settings_widgets.dart';
import 'settings_dialogs.dart';
import '../../services/backup_services.dart';
import '../../services/notification_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String selectedCurrency = 'BDT (৳)';
  String selectedTheme = 'Dark';
  String selectedLanguage = 'English';

  bool hideBalances = false;
  bool billReminders = true;
  bool backingUp = false;
  DateTime? lastBackup;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      selectedCurrency =
          prefs.getString('settings_currency') ?? selectedCurrency;
      selectedTheme = prefs.getString('settings_theme') ?? selectedTheme;
      selectedLanguage =
          prefs.getString('settings_language') ?? selectedLanguage;
      hideBalances = prefs.getBool('settings_hide_balances') ?? hideBalances;
      billReminders = prefs.getBool('settings_bill_reminders') ?? billReminders;
    });

    final last = await BackupService.lastBackupAt();
    if (!mounted) return;
    setState(() => lastBackup = last);
  }

  String _backupSubtitle() {
    if (backingUp) return 'Backing up...';
    final t = lastBackup;
    if (t == null) return 'Save a copy of your records';
    String two(int n) => n.toString().padLeft(2, '0');
    return 'Last backup: ${two(t.day)}/${two(t.month)}/${t.year} '
        '${two(t.hour)}:${two(t.minute)}';
  }

  Future<void> _toggleBillReminders(bool value) async {
    setState(() => billReminders = value);
    _savePreference('settings_bill_reminders', value);

    if (kIsWeb) {
      showMessage(context, 'Reminders work on the Android app only.');
      return;
    }

    if (value) {
      final allowed = await NotificationService.requestPermission();
      if (!mounted) return;
      showMessage(
        context,
        allowed
            ? 'Bill reminders are on. Open Bills & Reminders to set them up.'
            : 'Please allow notifications in your phone settings.',
      );
    } else {
      await NotificationService.cancelAllBillReminders();
      if (!mounted) return;
      showMessage(context, 'Bill reminders are off.');
    }
  }

  Future<void> _backupNow() async {
    if (backingUp) return;
    setState(() => backingUp = true);

    try {
      await BackupService.createBackup();
      final last = await BackupService.lastBackupAt();
      if (!mounted) return;
      setState(() => lastBackup = last);
      showMessage(context, 'Backup saved successfully.');
    } catch (e) {
      debugPrint('Backup error: $e');
      if (!mounted) return;
      showMessage(
        context,
        e.toString().contains('login')
            ? 'Please log in to back up your data.'
            : 'Backup failed. Please try again.',
      );
    } finally {
      if (mounted) setState(() => backingUp = false);
    }
  }

  Future<void> _savePreference(String key, Object value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is String) await prefs.setString(key, value);
    if (value is bool) await prefs.setBool(key, value);
  }

  void showChoiceDialog({
    required String title,
    required List<String> choices,
    required String selected,
    required ValueChanged<String> onSelected,
  }) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          title,
          style: const TextStyle(color: AppColors.primaryText),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: choices.map((choice) {
            return RadioListTile<String>(
              value: choice,
              groupValue: selected,
              activeColor: AppColors.roseGold,
              title: Text(
                choice,
                style: const TextStyle(color: AppColors.primaryText),
              ),
              onChanged: (value) {
                if (value != null) {
                  onSelected(value);
                  Navigator.pop(dialogContext);
                }
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D12),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D0D12),
        elevation: 0,
        title: const Text(
          'Settings',
          style: TextStyle(
            color: AppColors.primaryText,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // ACCOUNT
          sectionTitle('Account'),
          cardContainer(
            children: [
              settingsItem(
                icon: Icons.currency_exchange_rounded,
                title: 'Currency',
                subtitle: selectedCurrency,
                onTap: () {
                  showCurrencyDialog(context, selectedCurrency, (currency) {
                    setState(() {
                      selectedCurrency = currency;
                    });
                    _savePreference('settings_currency', currency);
                  });
                },
              ),
            ],
          ),

          const SizedBox(height: 20),

          // APPEARANCE
          sectionTitle('Appearance'),
          cardContainer(
            children: [
              settingsItem(
                icon: Icons.palette_outlined,
                title: 'Theme',
                subtitle: 'Dark with rose gold',
                onTap: () {
                  showMessage(
                    context,
                    'The app uses its signature dark and rose-gold theme.',
                  );
                },
              ),
              cardDivider(),

              // FONT
              ValueListenableBuilder<String>(
                valueListenable: appFontNotifier,
                builder: (context, currentFont, child) {
                  return settingsItem(
                    icon: Icons.text_fields_rounded,
                    title: 'Font',
                    subtitle: currentFont,
                    onTap: () {
                      showFontDialog(context, currentFont, (font) {
                        appFontNotifier.value = font;
                        _savePreference('settings_font', font);
                      });
                    },
                  );
                },
              ),

              cardDivider(),

              // LANGUAGE
              settingsItem(
                icon: Icons.language_rounded,
                title: 'Language',
                subtitle: selectedLanguage,
                onTap: () {
                  showLanguageDialog(context, selectedLanguage, (language) {
                    setState(() {
                      selectedLanguage = language;
                    });
                    _savePreference('settings_language', language);
                  });
                },
              ),
            ],
          ),

          const SizedBox(height: 20),

          // PRIVACY & SECURITY
          sectionTitle('Privacy & Security'),
          cardContainer(
            children: [
              switchItem(
                icon: Icons.visibility_off_outlined,
                title: 'Hide balances',
                subtitle: 'Keep your balances private',
                value: hideBalances,
                onChanged: (value) {
                  setState(() => hideBalances = value);
                  _savePreference('settings_hide_balances', value);
                },
              ),
              cardDivider(),

              // CHANGE PIN
              settingsItem(
                icon: Icons.lock_outline_rounded,
                title: 'Change PIN',
                subtitle: 'Update your security PIN',
                onTap: () {
                  showChangePinDialog(context);
                },
              ),
              cardDivider(),

              // EXPORT DATA
              settingsItem(
                icon: Icons.file_download_outlined,
                title: 'Export my data',
                subtitle: 'Export your financial records',
                onTap: () {
                  showExportDialog(context);
                },
              ),
              cardDivider(),

              // DELETE ACCOUNT
              settingsItem(
                icon: Icons.delete_outline_rounded,
                title: 'Delete account',
                subtitle: 'Permanently delete your account',
                onTap: () {
                  showDeleteAccountDialog(context);
                },
              ),
            ],
          ),

          const SizedBox(height: 20),

          // REMINDERS & BACKUP
          sectionTitle('Reminders & Backup'),
          cardContainer(
            children: [
              switchItem(
                icon: Icons.notifications_active_outlined,
                title: 'Bill reminders',
                subtitle: 'Alert me before a bill is due',
                value: billReminders,
                onChanged: _toggleBillReminders,
              ),
              cardDivider(),
              settingsItem(
                icon: Icons.cloud_upload_outlined,
                title: 'Back up my data',
                subtitle: _backupSubtitle(),
                onTap: _backupNow,
              ),
            ],
          ),

          const SizedBox(height: 28),

          const Center(
            child: Text(
              'YOUR FUTURE, WITHIN REACH',
              style: TextStyle(
                color: AppColors.secondaryText,
                fontSize: 11,
                letterSpacing: 2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
