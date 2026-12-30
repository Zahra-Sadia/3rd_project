import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../constants/app_colors.dart';
import '../../widgets/bottom_navigation.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;

  static const Color _bg = Color(0xFF0D0C0F);
  static const Color _panel = Color(0xFF171518);
  static const Color _panel2 = Color(0xFF211D20);
  static const Color _muted = Color(0xFFAAA1A6);
  static const Color _peach = Color(0xFFE8B8A9);
  static const Color _mint = Color(0xFF39DDA7);
  static const Color _blue = Color(0xFF47C8E8);
  static const Color _purple = Color(0xFFA77BFF);
  static const Color _pink = Color(0xFFF16DAF);
  static const Color _orange = Color(0xFFFF895D);

  final List<Color> _colors = [_peach, _mint, _blue, _purple, _pink, _orange];

  final Map<String, String> _currencies = {
    'BDT': '৳',
    'USD': '\$',
    'EUR': '€',
    'GBP': '£',
    'INR': '₹',
    'AED': 'د.إ',
    'SAR': '﷼',
    'CAD': 'CA\$',
    'AUD': 'A\$',
    'JPY': '¥',
    'CNY': '¥',
    'CHF': 'Fr.',
  };

  String _selectedCurrency = 'BDT';

  String get _currencySymbol => _currencies[_selectedCurrency] ?? '৳';

  String _money(double value) => '$_currencySymbol${_amount(value)}';

  List<Map<String, dynamic>> _goals = [];
  List<Map<String, dynamic>> _transactions = [];

  bool _loading = true;
  bool _saving = false;

  String? get _userId => _supabase.auth.currentUser?.id;

  Map<String, dynamic>? get _topGoal {
    for (final goal in _goals) {
      if (goal['is_top_goal'] == true) return goal;
    }
    return null;
  }

  double get _totalSaved =>
      _goals.fold(0, (sum, goal) => sum + _number(goal['saved_amount']));

  double get _totalTarget =>
      _goals.fold(0, (sum, goal) => sum + _number(goal['target_amount']));

  double get _overallProgress =>
      _totalTarget <= 0 ? 0 : (_totalSaved / _totalTarget).clamp(0.0, 1.0);

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  double _number(dynamic value) {
    if (value == null) return 0;
    return double.tryParse(value.toString()) ?? 0;
  }

  String _amount(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
  }

  Color _colorFromHex(dynamic value) {
    if (value == null) return _peach;

    try {
      String hex = value.toString().replaceAll('#', '');
      if (hex.length == 6) hex = 'FF$hex';
      return Color(int.parse(hex, radix: 16));
    } catch (_) {
      return _peach;
    }
  }

  String _hexFromColor(Color color) {
    return '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: _panel2,
      ),
    );
  }

  // LOAD DATA

  Future<void> _loadData() async {
    if (_userId == null) {
      if (mounted) {
        setState(() => _loading = false);
        _message('Please log in to view your goals.');
      }
      return;
    }

    if (mounted) setState(() => _loading = true);

    try {
      final results = await Future.wait([
        _supabase
            .from('goals')
            .select()
            .eq('user_id', _userId!)
            .order('created_at', ascending: false),

        _supabase
            .from('goal_transactions')
            .select()
            .eq('user_id', _userId!)
            .order('transaction_date', ascending: false)
            .limit(30),
      ]);

      if (!mounted) return;

      setState(() {
        _goals = List<Map<String, dynamic>>.from(results[0]);
        _transactions = List<Map<String, dynamic>>.from(results[1]);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Could not load goals: $error');
    }
  }

  // CURRENCY SELECTOR

  Widget _currencySelector() {
    return Container(
      height: 39,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _panel2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _peach.withOpacity(.45)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedCurrency,
          dropdownColor: _panel2,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: _peach,
            size: 19,
          ),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
          items: _currencies.keys.map((currency) {
            return DropdownMenuItem<String>(
              value: currency,
              child: Text(
                '$currency (${_currencies[currency]})',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            );
          }).toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() => _selectedCurrency = value);
          },
        ),
      ),
    );
  }

  // CREATE GOAL

  Future<void> _createGoal({
    required String name,
    required String category,
    required double target,
    required double saved,
    required double monthly,
    required DateTime? deadline,
    required Color color,
    required bool isTopGoal,
  }) async {
    if (_userId == null) {
      _message('Please log in first.');
      return;
    }

    if (saved > target) {
      _message('Saved amount cannot exceed the target.');
      return;
    }

    if (_saving) return;

    setState(() => _saving = true);

    String? previousTopGoalId;

    try {
      if (isTopGoal) {
        previousTopGoalId = _topGoal?['id']?.toString();

        await _supabase
            .from('goals')
            .update({'is_top_goal': false})
            .eq('user_id', _userId!)
            .eq('is_top_goal', true);
      }

      await _supabase.from('goals').insert({
        'user_id': _userId,
        'name': name,
        'category': category,
        'target_amount': target,
        'saved_amount': saved,
        'monthly_contribution': monthly,
        'priority': 'Medium',
        'is_top_goal': isTopGoal,
        'deadline': deadline == null
            ? null
            : '${deadline.year}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}',
        'color': _hexFromColor(color),
      });

      await _loadData();

      _message(
        isTopGoal
            ? 'Goal created and set as your Top Goal.'
            : 'Goal created successfully.',
      );
    } catch (error) {
      if (isTopGoal && previousTopGoalId != null) {
        try {
          await _supabase
              .from('goals')
              .update({'is_top_goal': true})
              .eq('id', previousTopGoalId)
              .eq('user_id', _userId!);
        } catch (_) {}
      }

      _message('Could not create goal: $error');
      await _loadData();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // EDIT GOAL

  Future<void> _updateGoal({
    required Map<String, dynamic> goal,
    required String name,
    required double target,
    required DateTime? deadline,
    required Color color,
  }) async {
    if (_userId == null) {
      _message('Please log in first.');
      return;
    }

    final saved = _number(goal['saved_amount']);

    if (name.trim().isEmpty || target <= 0) {
      _message('Please enter a valid name and target amount.');
      return;
    }

    if (target < saved) {
      _message('Target amount cannot be less than your current saved amount.');
      return;
    }

    if (_saving) return;

    setState(() => _saving = true);

    try {
      await _supabase
          .from('goals')
          .update({
            'name': name.trim(),
            'target_amount': target,
            'deadline': deadline == null
                ? null
                : '${deadline.year}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}',
            'color': _hexFromColor(color),
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', goal['id'])
          .eq('user_id', _userId!);

      await _loadData();
      _message('Goal updated successfully.');
    } catch (error) {
      _message('Could not update goal: $error');
      await _loadData();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // EDIT GOAL DIALOG

  void _showEditGoalDialog(Map<String, dynamic> goal) {
    final nameController = TextEditingController(
      text: goal['name']?.toString() ?? '',
    );

    final targetController = TextEditingController(
      text: _amount(_number(goal['target_amount'])),
    );

    Color chosenColor = _colorFromHex(goal['color']);

    DateTime? deadline = goal['deadline'] == null
        ? null
        : DateTime.tryParse(goal['deadline'].toString());

    bool removeDeadline = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: _panel2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
          ),
          title: const Text(
            'Edit Goal',
            style: TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _dialogField(nameController, 'Goal name', text: true),
                const SizedBox(height: 12),
                _dialogField(targetController, 'Target amount'),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Already saved: ${_money(_number(goal['saved_amount']))}',
                    style: const TextStyle(
                      color: _mint,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Deadline',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 9),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final now = DateTime.now();

                      final selected = await showDatePicker(
                        context: dialogContext,
                        initialDate: deadline != null && deadline!.isAfter(now)
                            ? deadline!
                            : now,
                        firstDate: DateTime(now.year, now.month, now.day),
                        lastDate: DateTime.now().add(
                          const Duration(days: 3650),
                        ),
                      );

                      if (selected != null) {
                        setDialogState(() {
                          deadline = selected;
                          removeDeadline = false;
                        });
                      }
                    },
                    icon: const Icon(Icons.calendar_month),
                    label: Text(
                      deadline == null
                          ? 'Choose deadline'
                          : '${deadline!.day}/${deadline!.month}/${deadline!.year}',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _peach,
                      side: const BorderSide(color: _peach),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
                CheckboxListTile(
                  value: removeDeadline,
                  onChanged: (value) {
                    setDialogState(() {
                      removeDeadline = value ?? false;
                      if (removeDeadline) deadline = null;
                    });
                  },
                  activeColor: _peach,
                  checkColor: _bg,
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Remove deadline',
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Goal color',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _colors.map((color) {
                    final selected = chosenColor == color;

                    return GestureDetector(
                      onTap: () {
                        setDialogState(() => chosenColor = color);
                      },
                      child: Container(
                        width: 31,
                        height: 31,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? Colors.white : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: selected
                            ? const Icon(Icons.check, color: _bg, size: 18)
                            : null,
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            ElevatedButton(
              onPressed: _saving
                  ? null
                  : () async {
                      final name = nameController.text.trim();
                      final target = double.tryParse(
                        targetController.text.trim(),
                      );

                      if (name.isEmpty || target == null || target <= 0) {
                        _message('Please enter valid goal details.');
                        return;
                      }

                      Navigator.pop(dialogContext);

                      await _updateGoal(
                        goal: goal,
                        name: name,
                        target: target,
                        deadline: removeDeadline ? null : deadline,
                        color: chosenColor,
                      );

                      nameController.dispose();
                      targetController.dispose();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: _peach,
                foregroundColor: _bg,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              child: const Text('Save changes'),
            ),
          ],
        ),
      ),
    );
  }

  // SET TOP GOAL

  Future<void> _setTopGoal(Map<String, dynamic> goal) async {
    if (_userId == null || _saving) return;

    setState(() => _saving = true);

    try {
      await _supabase
          .from('goals')
          .update({'is_top_goal': false})
          .eq('user_id', _userId!)
          .eq('is_top_goal', true);

      await _supabase
          .from('goals')
          .update({'is_top_goal': true})
          .eq('id', goal['id'])
          .eq('user_id', _userId!);

      await _loadData();
      _message('"${goal['name']}" is now your Top Goal.');
    } catch (error) {
      _message('Could not change Top Goal: $error');
      await _loadData();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // REMOVE TOP GOAL

  Future<void> _removeTopGoal() async {
    final goal = _topGoal;

    if (_userId == null || goal == null || _saving) return;

    setState(() => _saving = true);

    try {
      await _supabase
          .from('goals')
          .update({'is_top_goal': false})
          .eq('id', goal['id'])
          .eq('user_id', _userId!);

      await _loadData();
      _message('Top Goal removed successfully.');
    } catch (error) {
      _message('Could not remove Top Goal: $error');
      await _loadData();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // CHOOSE TOP GOAL

  void _showChooseTopGoalDialog() {
    if (_goals.isEmpty) {
      _message('Create a goal first.');
      return;
    }

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _panel2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Choose Top Goal',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: _goals.map((goal) {
              final isCurrent = goal['is_top_goal'] == true;

              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  isCurrent ? Icons.star_rounded : Icons.flag_outlined,
                  color: _peach,
                ),
                title: Text(
                  goal['name'].toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${_money(_number(goal['saved_amount']))} / ${_money(_number(goal['target_amount']))}',
                  style: const TextStyle(color: _muted),
                ),
                trailing: isCurrent
                    ? const Icon(Icons.check_circle, color: _mint)
                    : const Icon(Icons.chevron_right, color: _muted),
                onTap: isCurrent
                    ? null
                    : () async {
                        Navigator.pop(dialogContext);
                        await _setTopGoal(goal);
                      },
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close', style: TextStyle(color: _peach)),
          ),
        ],
      ),
    );
  }

  void _handleTopGoalMenu(String value) {
    if (value == 'change') {
      _showChooseTopGoalDialog();
    } else if (value == 'remove') {
      _removeTopGoal();
    }
  }

  // DELETE CONFIRMATION

  Future<bool> _confirmDeleteGoal(Map<String, dynamic> goal) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _panel2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Delete goal?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Delete "${goal['name']}" and its transaction history?',
          style: const TextStyle(color: Colors.white70, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel', style: TextStyle(color: _muted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  // DELETE GOAL

  Future<void> _deleteGoal(Map<String, dynamic> goal) async {
    if (_userId == null || _saving) return;

    setState(() => _saving = true);

    try {
      await _supabase
          .from('goal_transactions')
          .delete()
          .eq('goal_id', goal['id'])
          .eq('user_id', _userId!);

      await _supabase
          .from('goals')
          .delete()
          .eq('id', goal['id'])
          .eq('user_id', _userId!);

      await _loadData();
      _message('Goal deleted successfully.');
    } catch (error) {
      _message('Could not delete goal: $error');
      await _loadData();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ADD MONEY / WITHDRAW

  Future<void> _addTransaction({
    required Map<String, dynamic> goal,
    required double amount,
    required String type,
  }) async {
    if (_userId == null) return;

    final oldSaved = _number(goal['saved_amount']);

    if (amount <= 0) {
      _message('Enter a valid amount.');
      return;
    }

    final newSaved = type == 'deposit' ? oldSaved + amount : oldSaved - amount;

    if (type == 'withdraw' && amount > oldSaved) {
      _message('Not enough saved money to withdraw.');
      return;
    }

    if (_saving) return;

    setState(() => _saving = true);

    String? transactionId;

    try {
      final transaction = await _supabase
          .from('goal_transactions')
          .insert({
            'goal_id': goal['id'],
            'user_id': _userId,
            'transaction_type': type,
            'amount': amount,
          })
          .select('id')
          .single();

      transactionId = transaction['id'].toString();

      await _supabase
          .from('goals')
          .update({
            'saved_amount': newSaved,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', goal['id'])
          .eq('user_id', _userId!);

      await _loadData();

      _message(
        type == 'deposit'
            ? 'Money added successfully.'
            : 'Money withdrawn successfully.',
      );
    } catch (error) {
      if (transactionId != null) {
        try {
          await _supabase
              .from('goal_transactions')
              .delete()
              .eq('id', transactionId)
              .eq('user_id', _userId!);
        } catch (_) {}
      }

      _message('Transaction failed: $error');
      await _loadData();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ADD GOAL DIALOG

  void _showAddGoalDialog({String? template}) {
    final nameController = TextEditingController(
      text: template == null ? '' : '$template goal',
    );

    final targetController = TextEditingController();

    Color chosenColor = _peach;
    DateTime? deadline;
    bool setAsTopGoal = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: _panel2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
          ),
          title: const Text(
            'Create a goal',
            style: TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dialogField(nameController, 'Goal name', text: true),
                const SizedBox(height: 12),
                _dialogField(targetController, 'Target amount'),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: _bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: CheckboxListTile(
                    value: setAsTopGoal,
                    onChanged: (value) {
                      setDialogState(() {
                        setAsTopGoal = value ?? false;
                      });
                    },
                    activeColor: _peach,
                    checkColor: _bg,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Set as Top Goal',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: const Text(
                      'Feature this goal on top of your Goals page.',
                      style: TextStyle(color: _muted, fontSize: 11),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () async {
                    final selected = await showDatePicker(
                      context: dialogContext,
                      initialDate: DateTime.now(),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 3650)),
                    );

                    if (selected != null) {
                      setDialogState(() => deadline = selected);
                    }
                  },
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    deadline == null
                        ? 'Choose deadline'
                        : '${deadline!.day}/${deadline!.month}/${deadline!.year}',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _peach,
                    side: const BorderSide(color: _peach),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Text(
                      'Color',
                      style: TextStyle(color: Colors.white70, fontSize: 15),
                    ),
                    const SizedBox(width: 10),
                    ..._colors.map(
                      (color) => GestureDetector(
                        onTap: () {
                          setDialogState(() => chosenColor = color);
                        },
                        child: Container(
                          margin: const EdgeInsets.only(right: 7),
                          width: 27,
                          height: 27,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: chosenColor == color
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel', style: TextStyle(color: _peach)),
            ),
            ElevatedButton(
              onPressed: _saving
                  ? null
                  : () async {
                      final name = nameController.text.trim();
                      final target = double.tryParse(
                        targetController.text.trim(),
                      );

                      if (name.isEmpty || target == null || target <= 0) {
                        _message(
                          'Please enter a valid goal name and target amount.',
                        );
                        return;
                      }

                      Navigator.pop(dialogContext);

                      await _createGoal(
                        name: name,
                        category: 'General',
                        target: target,
                        saved: 0,
                        monthly: 0,
                        deadline: deadline,
                        color: chosenColor,
                        isTopGoal: setAsTopGoal,
                      );

                      nameController.dispose();
                      targetController.dispose();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: _peach,
                foregroundColor: _bg,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              child: const Text('Create goal'),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _muted),
      filled: true,
      fillColor: _bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _dialogField(
    TextEditingController controller,
    String hint, {
    bool text = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: text
          ? TextInputType.text
          : const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(color: Colors.white),
      decoration: _inputDecoration(hint),
    );
  }

  // MONEY DIALOG - AMOUNT ONLY

  void _showMoneyDialog(
    Map<String, dynamic> goal, {
    String initialType = 'deposit',
  }) {
    final amountController = TextEditingController();

    String type = initialType;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: _panel2,
          title: Text(
            type == 'deposit' ? 'Add money' : 'Withdraw money',
            style: const TextStyle(color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                goal['name'].toString(),
                style: const TextStyle(color: _peach),
              ),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'deposit',
                    label: Text('Deposit'),
                    icon: Icon(Icons.add),
                  ),
                  ButtonSegment(
                    value: 'withdraw',
                    label: Text('Withdraw'),
                    icon: Icon(Icons.remove),
                  ),
                ],
                selected: {type},
                onSelectionChanged: (value) {
                  setDialogState(() => type = value.first);
                },
              ),
              const SizedBox(height: 12),
              _dialogField(amountController, 'Amount'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: _saving
                  ? null
                  : () async {
                      final amount = double.tryParse(
                        amountController.text.trim(),
                      );

                      if (amount == null || amount <= 0) {
                        _message('Enter a valid amount.');
                        return;
                      }

                      Navigator.pop(dialogContext);

                      await _addTransaction(
                        goal: goal,
                        amount: amount,
                        type: type,
                      );

                      amountController.dispose();
                    },
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
  }

  // MAIN BUILD

  @override
  Widget build(BuildContext context) {
    final roseGold = AppColors.roseGold;

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(1.12)),
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: _peach))
              : RefreshIndicator(
                  color: _peach,
                  onRefresh: _loadData,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 25),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate([
                            _header(roseGold),
                            const SizedBox(height: 18),
                            _overviewCard(),
                            const SizedBox(height: 18),
                            _topGoalCard(),
                            const SizedBox(height: 20),
                            _heading('Start a new goal', 'Pick a template'),
                            const SizedBox(height: 11),
                            _templates(),
                            const SizedBox(height: 20),
                            _heading('Your Goals', '${_goals.length} goals'),
                            const SizedBox(height: 11),
                            if (_goals.isEmpty)
                              _emptyGoals()
                            else
                              ..._goals.map(
                                (goal) => Padding(
                                  padding: const EdgeInsets.only(bottom: 9),
                                  child: _goalCard(goal),
                                ),
                              ),
                            const SizedBox(height: 10),
                            if (_goals.isNotEmpty) ...[
                              _timelineCard(),
                              const SizedBox(height: 15),
                              _milestonesCard(),
                              const SizedBox(height: 15),
                              _thisWeekCard(),
                              const SizedBox(height: 15),
                              // Hidden until there is at least one saving.
                              if (_transactions.isNotEmpty) ...[
                                _recentSavingsCard(),
                                const SizedBox(height: 15),
                              ],
                            ],
                          ]),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        bottomNavigationBar: const BottomNavigation(currentIndex: -1),
      ),
    );
  }

  // HEADER

  Widget _header(Color roseGold) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back),
              color: Colors.white,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              alignment: Alignment.centerLeft,
            ),
            const Expanded(
              child: Text(
                'Goals',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 29,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _showAddGoalDialog(),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('New goal'),
              style: OutlinedButton.styleFrom(
                foregroundColor: roseGold,
                side: BorderSide(color: roseGold.withOpacity(.7)),
                shape: const StadiumBorder(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            Expanded(
              child: Text(
                '${_money(_totalSaved)} saved across ${_goals.length} goals',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
            ),
            _currencySelector(),
          ],
        ),
      ],
    );
  }

  // OVERVIEW CARD

  Widget _overviewCard() {
    return _card(
      borderColor: _peach,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TOTAL SAVINGS',
            style: TextStyle(
              color: _peach,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _money(_totalSaved),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 29,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Target: ${_money(_totalTarget)}',
            style: const TextStyle(color: _muted, fontSize: 14),
          ),
          const SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: _overallProgress,
              minHeight: 9,
              backgroundColor: _panel2,
              valueColor: const AlwaysStoppedAnimation(_peach),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            '${(_overallProgress * 100).toStringAsFixed(1)}% of your combined targets',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // TOP GOAL CARD

  Widget _topGoalCard() {
    final goal = _topGoal;

    if (goal == null) {
      return Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(19),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF0C4B6), Color(0xFFDDA293)],
          ),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TOP GOAL',
                    style: TextStyle(
                      color: Color(0xFF4B302D),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'No Top Goal selected',
                    style: TextStyle(
                      color: Color(0xFF271C20),
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Choose a goal to feature here.',
                    style: TextStyle(color: Color(0xFF4B302D), fontSize: 12),
                  ),
                ],
              ),
            ),
            if (_goals.isNotEmpty)
              IconButton(
                tooltip: 'Choose Top Goal',
                onPressed: _saving ? null : _showChooseTopGoalDialog,
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: Color(0xFF4B302D),
                  size: 27,
                ),
              ),
          ],
        ),
      );
    }

    final saved = _number(goal['saved_amount']);
    final target = _number(goal['target_amount']);
    final progress = target <= 0 ? 0.0 : (saved / target).clamp(0.0, 1.0);
    final color = _colorFromHex(goal['color']);

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(19),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF0C4B6), Color(0xFFDDA293)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'TOP GOAL',
                  style: TextStyle(
                    color: Color(0xFF4B302D),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Top Goal options',
                icon: const Icon(
                  Icons.more_horiz_rounded,
                  color: Color(0xFF4B302D),
                ),
                color: _panel2,
                onSelected: _handleTopGoalMenu,
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'change',
                    child: Row(
                      children: [
                        Icon(Icons.swap_horiz_rounded, color: _peach, size: 19),
                        SizedBox(width: 9),
                        Text(
                          'Change Top Goal',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(
                          Icons.remove_circle_outline,
                          color: Colors.redAccent,
                          size: 19,
                        ),
                        SizedBox(width: 9),
                        Text(
                          'Remove Top Goal',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  goal['name'].toString(),
                  style: const TextStyle(
                    color: Color(0xFF271C20),
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${_money(saved)} / ${_money(target)}',
                style: const TextStyle(
                  color: Color(0xFF271C20),
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: const Color(0x668E625C),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${(progress * 100).toStringAsFixed(1)}% completed',
                  style: const TextStyle(
                    color: Color(0xFF4B302D),
                    fontSize: 13,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: () => _showMoneyDialog(goal),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2B2023),
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                child: const Text('Add money'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // SECTION HEADING

  Widget _heading(String title, String trailing) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(trailing, style: const TextStyle(color: _muted, fontSize: 12)),
      ],
    );
  }

  // TEMPLATES

  Widget _templates() {
    final templates = [
      (Icons.flight_takeoff_outlined, 'Trip', _peach),
      (Icons.shield_outlined, 'Emergency', _mint),
      (Icons.laptop_outlined, 'Gadget', _blue),
      (Icons.home_outlined, 'Home', _purple),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: templates.map((item) {
          return Padding(
            padding: const EdgeInsets.only(right: 9),
            child: InkWell(
              onTap: () => _showAddGoalDialog(template: item.$2),
              borderRadius: BorderRadius.circular(30),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  children: [
                    Icon(item.$1, color: item.$3, size: 17),
                    const SizedBox(width: 7),
                    Text(
                      item.$2,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // EMPTY GOALS

  Widget _emptyGoals() {
    return _card(
      child: Column(
        children: [
          const Icon(Icons.savings_outlined, color: _peach, size: 42),
          const SizedBox(height: 12),
          const Text(
            'No goals yet',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Start building your savings journey by creating your first goal.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, fontSize: 14),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () => _showAddGoalDialog(),
            icon: const Icon(Icons.add),
            label: const Text('Create your first goal'),
          ),
        ],
      ),
    );
  }

  // GOAL CARD - NO SWIPE DELETE

  Widget _goalCard(Map<String, dynamic> goal) {
    final saved = _number(goal['saved_amount']);
    final target = _number(goal['target_amount']);

    final progress = target <= 0 ? 0.0 : (saved / target).clamp(0.0, 1.0);

    final color = _colorFromHex(goal['color']);
    final deadline = goal['deadline']?.toString();
    final isTopGoal = goal['is_top_goal'] == true;

    return InkWell(
      onTap: () => _showMoneyDialog(goal),
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: isTopGoal
                ? _peach.withOpacity(.65)
                : Colors.white.withOpacity(.045),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 45,
              height: 45,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 4.5,
                      backgroundColor: const Color(0xFF343035),
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
                  Text(
                    '${(progress * 100).round()}%',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          goal['name'].toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (isTopGoal) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.star_rounded, color: _peach, size: 16),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${_money(saved)} of ${_money(target)}',
                    style: const TextStyle(color: _muted, fontSize: 13),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    deadline == null ? 'No deadline' : deadline,
                    style: TextStyle(color: color, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Edit goal',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: _saving ? null : () => _showEditGoalDialog(goal),
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: _peach,
                    size: 19,
                  ),
                ),
                IconButton(
                  tooltip: 'Add money',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: _saving ? null : () => _showMoneyDialog(goal),
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: _mint,
                    size: 19,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete goal',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: _saving
                      ? null
                      : () async {
                          final confirmed = await _confirmDeleteGoal(goal);

                          if (!confirmed || !mounted) return;

                          await _deleteGoal(goal);
                        },
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                    size: 19,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // COMMON CARD

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
    Color? borderColor,
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (borderColor ?? Colors.white).withOpacity(
            borderColor == null ? .045 : .35,
          ),
        ),
      ),
      child: child,
    );
  }

  // GOAL TIMELINE

  Widget _timelineCard() {
    final sorted = [..._goals];

    sorted.sort((a, b) {
      final aDate = a['deadline']?.toString() ?? '9999-12-31';
      final bDate = b['deadline']?.toString() ?? '9999-12-31';
      return aDate.compareTo(bDate);
    });

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Goal Timeline',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${sorted.where((g) => g['deadline'] != null).length} deadlines',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 15),
          ...sorted.map((goal) {
            final deadline = goal['deadline']?.toString();
            final color = _colorFromHex(goal['color']);

            return Padding(
              padding: const EdgeInsets.only(bottom: 13),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      goal['name'].toString(),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    deadline == null ? 'No deadline' : deadline,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // THIS WEEK

  Widget _thisWeekCard() {
    final now = DateTime.now();

    final start = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));

    final end = start.add(const Duration(days: 7));

    final weekly = _transactions
        .where((transaction) {
          final date = DateTime.tryParse(
            transaction['transaction_date']?.toString() ?? '',
          );

          return date != null &&
              !date.isBefore(start) &&
              date.isBefore(end) &&
              transaction['transaction_type'] == 'deposit';
        })
        .fold<double>(
          0,
          (sum, transaction) => sum + _number(transaction['amount']),
        );

    return _card(
      borderColor: _peach,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'THIS WEEK',
            style: TextStyle(
              color: _peach,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: .8,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'You have saved ${_money(weekly)} this week.',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Every small contribution moves you closer to your goals.',
            style: TextStyle(color: _muted, fontSize: 13),
          ),
        ],
      ),
    );
  }

  // RECENT SAVINGS

  Widget _recentSavingsCard() {
    final goalNames = {
      for (final goal in _goals) goal['id'].toString(): goal['name'].toString(),
    };

    if (_transactions.isEmpty) return const SizedBox.shrink();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Recent Savings',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 13),
          ..._transactions.take(8).map((transaction) {
            final deposit = transaction['transaction_type'] == 'deposit';

            final amount = _number(transaction['amount']);

            final goalName =
                goalNames[transaction['goal_id']?.toString()] ?? 'Goal';

            final date = DateTime.tryParse(
              transaction['transaction_date']?.toString() ?? '',
            );

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Container(
                    width: 37,
                    height: 37,
                    decoration: BoxDecoration(
                      color: (deposit ? _mint : _orange).withOpacity(.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      deposit ? Icons.add : Icons.remove,
                      color: deposit ? _mint : _orange,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          goalName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          date == null
                              ? 'Date unavailable'
                              : '${date.day}/${date.month}/${date.year}',
                          style: const TextStyle(color: _muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${deposit ? '+' : '-'}${_money(amount)}',
                    style: TextStyle(
                      color: deposit ? _mint : _orange,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // GOAL MILESTONES - BATTERY STYLE

  Widget _milestonesCard() {
    if (_goals.isEmpty) return const SizedBox.shrink();

    return _card(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Goal Milestones',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${_goals.length} goals',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 17),
          ..._goals.map((goal) {
            final saved = _number(goal['saved_amount']);
            final target = _number(goal['target_amount']);

            final progress = target <= 0
                ? 0.0
                : (saved / target).clamp(0.0, 1.0);

            final pending = ((1 - progress) * 100).round();
            final color = _colorFromHex(goal['color']);

            return Padding(
              padding: const EdgeInsets.only(bottom: 15),
              child: Row(
                children: [
                  SizedBox(
                    width: 76,
                    child: Text(
                      goal['name'].toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(child: _batteryProgress(progress, color)),
                  const SizedBox(width: 9),
                  SizedBox(
                    width: 43,
                    child: Text(
                      '$pending%',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: pending == 0 ? _mint : color,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 2),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _panel2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'The percentage shows how much is still pending for each goal.',
              style: TextStyle(color: _muted, fontSize: 11, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // BATTERY PROGRESS BAR

  Widget _batteryProgress(double progress, Color color) {
    return SizedBox(
      height: 25,
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: _bg,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: Colors.white.withOpacity(.28),
                  width: 1.2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Stack(
                  children: [
                    Container(width: double.infinity, color: _panel2),
                    FractionallySizedBox(
                      widthFactor: progress,
                      alignment: Alignment.centerLeft,
                      child: Container(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 3),
          Container(
            width: 4,
            height: 11,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.35),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(3),
                bottomRight: Radius.circular(3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
