import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// One place for the app's currency.
///
/// - All money in the database stays in BDT.
/// - Screens show it in the chosen currency ([format]).
/// - When the user types an amount, it is read in the chosen currency and
///   turned back into BDT ([parse]).
/// - Rates are live (open.er-api.com, no key needed), saved on the phone, and
///   refreshed every few hours. If the internet is off, the saved (or built-in)
///   rates are used.
class CurrencyService {
  CurrencyService._();

  static const String defaultCode = 'BDT';

  static const Map<String, String> symbols = {
    'BDT': '৳',
    'USD': '\$',
    'EUR': '€',
    'GBP': '£',
    'INR': '₹',
    'AED': 'د.إ',
    'SAR': '﷼',
    'CAD': 'C\$',
    'AUD': 'A\$',
    'CNY': '¥',
    'JPY': '¥',
    'CHF': 'CHF ',
  };

  // Used only until live rates arrive (1 BDT = x).
  static const Map<String, double> _fallbackRates = {
    'BDT': 1.0,
    'USD': 0.0082,
    'EUR': 0.0070,
    'GBP': 0.0061,
    'INR': 0.72,
    'AED': 0.030,
    'SAR': 0.031,
    'CAD': 0.011,
    'AUD': 0.013,
    'CNY': 0.059,
    'JPY': 1.21,
    'CHF': 0.0057,
  };

  static Map<String, double> _rates = Map.of(_fallbackRates);

  /// The chosen currency code, e.g. BDT.
  static final ValueNotifier<String> code = ValueNotifier<String>(defaultCode);

  /// Goes up whenever the currency or the rates change. Screens that stay open
  /// (like Home) listen to this and redraw.
  static final ValueNotifier<int> tick = ValueNotifier<int>(0);

  static bool _loaded = false;

  static const String _kCode = 'currency_code';
  static const String _kRates = 'currency_rates';
  static const String _kTime = 'currency_rates_time';

  // ---------- start up ----------

  /// Call once when the app starts (the splash screen does it).
  static Future<void> init() async {
    if (_loaded) return;
    _loaded = true;

    try {
      final prefs = await SharedPreferences.getInstance();

      final saved = prefs.getString(_kCode);
      if (saved != null && symbols.containsKey(saved)) code.value = saved;

      final cached = prefs.getString(_kRates);
      if (cached != null) _applyRates(jsonDecode(cached));

      final time = prefs.getInt(_kTime) ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - time;
      // Fresh rates every 6 hours (not awaited: the app does not wait).
      if (age > const Duration(hours: 6).inMilliseconds) {
        refreshRates();
      }
    } catch (_) {
      // Keep the built-in rates.
    }
    tick.value++;
  }

  static void _applyRates(dynamic raw) {
    if (raw is! Map) return;
    final next = Map<String, double>.of(_fallbackRates);
    for (final c in symbols.keys) {
      final v = raw[c];
      if (v is num && v > 0) next[c] = v.toDouble();
    }
    next['BDT'] = 1.0;
    _rates = next;
  }

  /// Gets live rates from the internet. Safe to call any time.
  static Future<void> refreshRates() async {
    try {
      final response = await http
          .get(Uri.parse('https://open.er-api.com/v6/latest/BDT'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;

      final body = jsonDecode(response.body);
      if (body is! Map || body['result'] != 'success') return;

      final rates = body['rates'];
      _applyRates(rates);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kRates, jsonEncode(rates));
      await prefs.setInt(_kTime, DateTime.now().millisecondsSinceEpoch);

      tick.value++;
    } catch (_) {
      // No internet: keep the saved rates.
    }
  }

  // ---------- choosing ----------

  static Future<void> select(String newCode) async {
    if (!symbols.containsKey(newCode)) return;
    code.value = newCode;
    tick.value++;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kCode, newCode);
    } catch (_) {}
  }

  // ---------- reading ----------

  static String get symbol => symbols[code.value] ?? '৳';

  /// How much 1 BDT is worth in the chosen currency.
  static double get rate => _rates[code.value] ?? 1.0;

  /// BDT -> chosen currency.
  static double toDisplay(double bdt) => bdt * rate;

  /// Chosen currency -> BDT.
  static double fromDisplay(double shown) => rate == 0 ? shown : shown / rate;

  /// What the user typed (in the chosen currency) as BDT. Null if not a number.
  static double? parse(String text) {
    final v = double.tryParse(text.trim());
    return v == null ? null : fromDisplay(v);
  }

  /// A BDT amount as text for an input box (no symbol, no commas).
  static String inputText(double bdt) {
    final s = toDisplay(bdt).toStringAsFixed(2);
    return s.endsWith('.00') ? s.substring(0, s.length - 3) : s;
  }

  /// A BDT amount shown in the chosen currency, e.g. ৳1,250 or $10.25.
  ///
  /// [decimals] always shows 2 decimals. [compact] shows no decimals for
  /// larger amounts (100 or more), as Home does.
  static String format(
    double bdt, {
    bool decimals = false,
    bool compact = false,
  }) {
    final v = toDisplay(bdt);
    final abs = v.abs();

    final noCents = code.value == 'JPY';
    final isWhole = abs == abs.roundToDouble();

    final String body;
    if (decimals && !noCents) {
      body = abs.toStringAsFixed(2);
    } else if (noCents || isWhole || (compact && abs >= 100)) {
      body = abs.toStringAsFixed(0);
    } else {
      body = abs.toStringAsFixed(2);
    }

    final parts = body.split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
    final text = parts.length > 1 ? '$whole.${parts[1]}' : whole;

    final negative = v < 0 && (double.tryParse(body) ?? 0) != 0;
    return '${negative ? '-' : ''}$symbol$text';
  }

  /// Short axis labels for charts: 1.2k, 3.4M (in the chosen currency).
  static String compact(double bdt) {
    final v = toDisplay(bdt);
    final a = v.abs();
    String text;
    if (a >= 1000000) {
      text = '${(a / 1000000).toStringAsFixed(1)}M';
    } else if (a >= 1000) {
      text = '${(a / 1000).toStringAsFixed(1)}k';
    } else if (a >= 100) {
      text = a.toStringAsFixed(0);
    } else {
      text = a.toStringAsFixed(a == a.roundToDouble() ? 0 : 1);
    }
    return v < 0 ? '-$text' : text;
  }
}
