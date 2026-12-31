import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../constants/app_colors.dart';

class SupportCenterScreen extends StatelessWidget {
  const SupportCenterScreen({super.key});

  void _openPage(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Help & Support'),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.primaryText,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // HELP & FAQ
            _supportItem(
              icon: Icons.help_outline_rounded,
              title: 'Help & FAQ',
              subtitle: 'Find answers to common questions',
              onTap: () => _openPage(context, const HelpFaqScreen()),
            ),

            // REPORT A PROBLEM
            _supportItem(
              icon: Icons.bug_report_outlined,
              title: 'Report a Problem',
              subtitle: 'Tell us about an issue',
              onTap: () =>
                  _openPage(context, const SupportFormScreen(isReport: true)),
            ),

            // SEND FEEDBACK
            _supportItem(
              icon: Icons.feedback_outlined,
              title: 'Send Feedback',
              subtitle: 'Share your ideas and suggestions',
              onTap: () =>
                  _openPage(context, const SupportFormScreen(isReport: false)),
            ),
          ],
        ),
      ),
    );
  }

  // SUPPORT ITEM
  Widget _supportItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.roseGold.withValues(alpha: 0.15)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        leading: Icon(icon, color: AppColors.roseGold, size: 24),
        title: Text(
          title,
          style: const TextStyle(
            color: AppColors.primaryText,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: AppColors.secondaryText, fontSize: 12),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios_rounded,
          color: AppColors.mutedText,
          size: 15,
        ),
        onTap: onTap,
      ),
    );
  }
}

// ================= SUPPORT FORM =================

class SupportFormScreen extends StatefulWidget {
  final bool isReport;

  const SupportFormScreen({super.key, required this.isReport});

  @override
  State<SupportFormScreen> createState() => _SupportFormScreenState();
}

class _SupportFormScreenState extends State<SupportFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _messageController = TextEditingController();

  bool _isSubmitting = false;

  final supabase = Supabase.instance.client;

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  // SUBMIT REPORT OR FEEDBACK
  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    final user = supabase.auth.currentUser;

    if (user == null) {
      _showMessage('Please login first.');
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      if (widget.isReport) {
        // SAVE PROBLEM REPORT
        await supabase.from('user_reports').insert({
          'user_id': user.id,
          'title': _titleController.text.trim(),
          'description': _messageController.text.trim(),
        });
      } else {
        // SAVE USER FEEDBACK
        await supabase.from('user_feedback').insert({
          'user_id': user.id,
          'message': _messageController.text.trim(),
        });
      }

      if (!mounted) return;

      _showMessage(
        widget.isReport
            ? 'Problem report submitted successfully!'
            : 'Feedback submitted successfully!',
      );

      Navigator.pop(context);
    } on PostgrestException catch (e) {
      if (!mounted) return;

      _showMessage('Database error: ${e.message}');
    } catch (e) {
      if (!mounted) return;

      _showMessage('Something went wrong. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // MESSAGE
  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(color: AppColors.primaryText),
        ),
        backgroundColor: const Color(0xFF181B22),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isReport = widget.isReport;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(isReport ? 'Report a Problem' : 'Send Feedback'),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.primaryText,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ICON
              Icon(
                isReport ? Icons.bug_report_outlined : Icons.feedback_outlined,
                color: AppColors.roseGold,
                size: 42,
              ),

              const SizedBox(height: 16),

              // HEADING
              Text(
                isReport
                    ? 'What problem did you face?'
                    : 'We would love to hear from you!',
                style: const TextStyle(
                  color: AppColors.primaryText,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 8),

              // DESCRIPTION
              Text(
                isReport
                    ? 'Describe the issue so we can investigate it.'
                    : 'Share your ideas, suggestions or experience with Fort Vault.',
                style: const TextStyle(
                  color: AppColors.secondaryText,
                  fontSize: 13,
                ),
              ),

              const SizedBox(height: 28),

              // PROBLEM TITLE
              if (isReport) ...[
                const Text(
                  'Problem Title',
                  style: TextStyle(
                    color: AppColors.primaryText,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 8),

                TextFormField(
                  controller: _titleController,
                  style: const TextStyle(color: AppColors.primaryText),
                  decoration: _inputDecoration(
                    'e.g. Bill reminder not working',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter a problem title';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 22),
              ],

              // MESSAGE LABEL
              Text(
                isReport ? 'Describe the Problem' : 'Your Feedback',
                style: const TextStyle(
                  color: AppColors.primaryText,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 8),

              // MESSAGE FIELD
              TextFormField(
                controller: _messageController,
                maxLines: 6,
                maxLength: 1500,
                style: const TextStyle(color: AppColors.primaryText),
                decoration: _inputDecoration(
                  isReport
                      ? 'Explain what happened...'
                      : 'Write your feedback here...',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter your message';
                  }

                  if (value.trim().length < 5) {
                    return 'Please write at least 5 characters';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 28),

              // SUBMIT BUTTON
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitForm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.roseGold,
                    foregroundColor: AppColors.background,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.background,
                          ),
                        )
                      : Text(
                          isReport ? 'Submit Report' : 'Submit Feedback',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // INPUT DECORATION
  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.mutedText, fontSize: 13),
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.all(16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppColors.roseGold.withValues(alpha: 0.2),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppColors.roseGold.withValues(alpha: 0.2),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.roseGold),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    );
  }
}

// ================= HELP & FAQ =================

class HelpFaqScreen extends StatelessWidget {
  const HelpFaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final faqs = [
      {
        'q': 'How can I add income or expenses?',
        'a':
            'Tap the + button at the bottom of the Home screen, choose Add Income or Add Expense, enter the amount and details, then save.',
      },
      {
        'q': 'How do Bill Reminders work?',
        'a':
            'Open More > Bills & Reminders and add your bills. Turn on Bill reminders in Settings and allow notifications on your Android phone. You get a reminder the day before and on the due date at 9:00 AM.',
      },
      {
        'q': 'How can I manage my budget?',
        'a':
            'Tap Set Budget on the Home screen to set and follow your monthly budget.',
      },
      {
        'q': 'How can I create a savings goal?',
        'a':
            'Tap Goals on the Home screen and add a new goal with your target amount and other details.',
      },
      {
        'q': 'Can I export my data?',
        'a':
            'Open More > Settings > Export my data to export your financial information.',
      },
      {
        'q': 'How do I back up my data?',
        'a':
            'Open More > Settings and tap Back up my data. A copy of your records is saved safely in your account.',
      },
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Help & FAQ'),
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.primaryText,
        elevation: 0,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: faqs.length,
        itemBuilder: (context, index) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.roseGold.withValues(alpha: 0.15),
              ),
            ),
            child: ExpansionTile(
              iconColor: AppColors.roseGold,
              collapsedIconColor: AppColors.secondaryText,
              title: Text(
                faqs[index]['q']!,
                style: const TextStyle(
                  color: AppColors.primaryText,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    faqs[index]['a']!,
                    style: const TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
