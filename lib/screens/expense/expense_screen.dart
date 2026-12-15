import 'package:flutter/material.dart';
import '../income/simple_entry_screen.dart';

class ExpenseScreen extends StatelessWidget {
  const ExpenseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SimpleEntryScreen(isIncome: false);
  }
}
