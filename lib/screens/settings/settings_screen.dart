import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants/app_colors.dart';
import '../../theme/app_settings.dart';
import 'settings_widgets.dart';
import 'settings_dialogs.dart';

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
    });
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
                subtitle: 'Fort Vault Dark Theme',
                onTap: () {
                  showMessage(
                    context,
                    'Fort Vault uses its signature dark and peach theme.',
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
