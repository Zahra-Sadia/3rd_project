import 'package:flutter/material.dart';
import 'simple_entry_screen.dart';

class IncomeScreen extends StatelessWidget {
  const IncomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SimpleEntryScreen(isIncome: true);
  }
}
