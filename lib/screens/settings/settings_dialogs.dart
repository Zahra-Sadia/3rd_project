import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../constants/app_colors.dart';
import '../../services/guest_session.dart';
import '../../utils/app_routes.dart';
import 'export_service.dart';

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: AppColors.surface,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

void showCurrencyDialog(
  BuildContext context,
  String currentCurrency,
  ValueChanged<String> onSelected,
) {
  const currencies = [
    'BDT (৳)',
    'USD (\$)',
    'EUR (€)',
    'GBP (£)',
    'INR (₹)',
    'AUD (A\$)',
    'CAD (C\$)',
  ];

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(
        'Choose Currency',
        style: TextStyle(color: AppColors.primaryText),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: currencies.map((currency) {
          return RadioListTile<String>(
            value: currency,
            groupValue: currentCurrency,
            activeColor: AppColors.roseGold,
            title: Text(
              currency,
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

void showFontDialog(
  BuildContext context,
  String currentFont,
  ValueChanged<String> onSelected,
) {
  const fonts = ['Inter', 'Roboto', 'Poppins', 'Lato', 'Open Sans'];

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(
        'Choose Font',
        style: TextStyle(color: AppColors.primaryText),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: fonts.map((font) {
          return RadioListTile<String>(
            value: font,
            groupValue: currentFont,
            activeColor: AppColors.roseGold,
            title: Text(
              font,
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

void showLanguageDialog(
  BuildContext context,
  String currentLanguage,
  ValueChanged<String> onSelected,
) {
  const languages = ['English', 'বাংলা'];

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(
        'Choose Language',
        style: TextStyle(color: AppColors.primaryText),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: languages.map((language) {
          return RadioListTile<String>(
            value: language,
            groupValue: currentLanguage,
            activeColor: AppColors.roseGold,
            title: Text(
              language,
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

void showChangePinDialog(BuildContext context) {
  final formKey = GlobalKey<FormState>();
  final oldPinController = TextEditingController();
  final newPinController = TextEditingController();
  final confirmPinController = TextEditingController();

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(
        'Change PIN',
        style: TextStyle(color: AppColors.primaryText),
      ),
      content: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _pinField(oldPinController, 'Current PIN'),
              const SizedBox(height: 12),
              _pinField(newPinController, 'New PIN'),
              const SizedBox(height: 12),
              _pinField(confirmPinController, 'Confirm New PIN'),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            if (formKey.currentState!.validate()) {
              if (newPinController.text != confirmPinController.text) {
                showMessage(context, 'New PINs do not match.');
                return;
              }

              Navigator.pop(dialogContext);
              showMessage(
                context,
                'PIN change UI completed, but PIN storage is not connected.',
              );
            }
          },
          child: const Text(
            'Update PIN',
            style: TextStyle(color: AppColors.roseGold),
          ),
        ),
      ],
    ),
  );
  // The PIN boxes are not disposed by hand: the dialog is still fading out
  // when it closes, and disposing them now causes a red error screen.
}

Widget _pinField(TextEditingController controller, String label) {
  return TextFormField(
    controller: controller,
    obscureText: true,
    keyboardType: TextInputType.number,
    maxLength: 6,
    style: const TextStyle(color: AppColors.primaryText),
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppColors.secondaryText),
      counterText: '',
      enabledBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: AppColors.secondaryText),
      ),
      focusedBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: AppColors.roseGold),
      ),
    ),
    validator: (value) {
      if (value == null || value.length < 4) {
        return 'Enter at least 4 digits';
      }
      if (!RegExp(r'^\d+$').hasMatch(value)) {
        return 'PIN must contain digits only';
      }
      return null;
    },
  );
}

/// Exports the user's income / expense records as a CSV or PDF file.
void showExportDialog(BuildContext context) {
  bool busy = false;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (ctx, setState) {
        Future<void> run(Future<String> Function() job) async {
          setState(() => busy = true);
          String message;
          try {
            message = await job();
          } catch (e) {
            message = 'Export failed: ${ExportService.friendly(e)}';
          }
          if (dialogContext.mounted) Navigator.pop(dialogContext);
          if (context.mounted) showMessage(context, message);
        }

        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text(
            'Export My Data',
            style: TextStyle(color: AppColors.primaryText),
          ),
          content: busy
              ? const Row(
                  children: [
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.roseGold,
                      ),
                    ),
                    SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        'Preparing your file...',
                        style: TextStyle(color: AppColors.secondaryText),
                      ),
                    ),
                  ],
                )
              : const Text(
                  'Choose a format. All your income and expense records will be saved in one file.',
                  style: TextStyle(color: AppColors.secondaryText),
                ),
          actions: busy
              ? []
              : [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => run(ExportService.exportCsv),
                    child: const Text(
                      'CSV',
                      style: TextStyle(color: AppColors.roseGold),
                    ),
                  ),
                  TextButton(
                    onPressed: () => run(ExportService.exportPdf),
                    child: const Text(
                      'PDF',
                      style: TextStyle(color: AppColors.roseGold),
                    ),
                  ),
                ],
        );
      },
    ),
  );
}

/// Permanently deletes the account: the user must type DELETE to confirm.
/// Needs the `delete_my_account` function from delete_account.sql in Supabase.
void showDeleteAccountDialog(BuildContext context) {
  final confirmController = TextEditingController();
  bool busy = false;
  String? errorText;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (ctx, setState) {
        final canDelete = confirmController.text.trim() == 'DELETE';

        Future<void> deleteNow() async {
          setState(() {
            busy = true;
            errorText = null;
          });
          try {
            await Supabase.instance.client.rpc('delete_my_account');
            try {
              // The account is already gone, so only clear this device.
              await Supabase.instance.client.auth.signOut(
                scope: SignOutScope.local,
              );
            } catch (_) {}
            GuestSession.end();
            if (dialogContext.mounted) Navigator.pop(dialogContext);
            if (context.mounted) {
              Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.login,
                (route) => false,
              );
              showMessage(context, 'Your account has been deleted.');
            }
          } catch (e) {
            debugPrint('Delete account error: $e');
            setState(() {
              busy = false;
              errorText = 'Could not delete your account. Please try again.';
            });
          }
        }

        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text(
            'Delete Account?',
            style: TextStyle(color: AppColors.primaryText),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This action is permanent. Your account and all your '
                  'accounts, records, budgets, goals, loans and backups '
                  'will be deleted and cannot be recovered.',
                  style: TextStyle(color: AppColors.secondaryText),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Type DELETE to confirm:',
                  style: TextStyle(color: AppColors.primaryText),
                ),
                TextField(
                  controller: confirmController,
                  enabled: !busy,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(color: AppColors.primaryText),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: AppColors.secondaryText),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.redAccent),
                    ),
                  ),
                ),
                if (busy) ...[
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.redAccent,
                        ),
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Deleting...',
                        style: TextStyle(color: AppColors.secondaryText),
                      ),
                    ],
                  ),
                ],
                if (errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    errorText!,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: (busy || !canDelete) ? null : deleteNow,
              child: Text(
                'Delete',
                style: TextStyle(
                  color: (busy || !canDelete)
                      ? AppColors.secondaryText
                      : Colors.redAccent,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
  // confirmController is not disposed by hand (the dialog is still fading
  // out when it closes, and disposing now can cause a red error screen).
}

void showAutoLockDialog(
  BuildContext context,
  String currentDuration,
  ValueChanged<String> onSelected,
) {
  const durations = ['Immediately', '1 minute', '5 minutes', '10 minutes'];

  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text(
        'Auto Lock Duration',
        style: TextStyle(color: AppColors.primaryText),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: durations.map((duration) {
          return RadioListTile<String>(
            value: duration,
            groupValue: currentDuration,
            activeColor: AppColors.roseGold,
            title: Text(
              duration,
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

void showPrivacyDialog(BuildContext context) {
  showMessage(context, 'Privacy settings are not connected yet.');
}
