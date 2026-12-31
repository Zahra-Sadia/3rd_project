import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_routes.dart';

/// Dark / Light mode for the whole app.
///
/// Every screen is drawn in the dark colours. Light mode runs the whole app
/// through one colour filter that turns the black & rose-gold colours into a
/// light version. So no screen needs its own light colours.
class ThemeController {
  ThemeController._();

  static const String _key = 'theme_light';

  /// The user's choice (true = light mode). Saved on the phone.
  static final ValueNotifier<bool> isLight = ValueNotifier<bool>(false);

  /// Welcome / Login / Register / Onboarding always stay dark.
  /// Starts true because the app opens on the splash screen.
  static final ValueNotifier<bool> forceDark = ValueNotifier<bool>(true);

  /// True while the light colour filter is really on screen.
  static final ValueNotifier<bool> filterOn = ValueNotifier<bool>(false);

  static bool get effectiveLight => isLight.value && !forceDark.value;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      isLight.value = prefs.getBool(_key) ?? false;
    } catch (_) {}
  }

  static Future<void> setLight(bool value) async {
    isLight.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }

  static Future<void> toggle() => setLight(!isLight.value);

  // Dark -> light colour mapping:  out = M * colour + offset  (0..255)
  static const List<double> _m = [
    0.8729, -1.0179, -0.7796, //
    -0.4046, 0.2074, -0.7048, //
    -0.3853, -0.9558, 0.4928,
  ];
  static const List<double> _o = [267.83, 263.5, 254.24];

  static List<double> get lightMatrix => const [
    0.8729, -1.0179, -0.7796, 0, 267.83, //
    -0.4046, 0.2074, -0.7048, 0, 263.5, //
    -0.3853, -0.9558, 0.4928, 0, 254.24, //
    0, 0, 0, 1, 0,
  ];

  /// The opposite mapping. Used for the bulb so it keeps its own colours.
  static List<double> get inverseMatrix {
    final a = _m;
    final det =
        a[0] * (a[4] * a[8] - a[5] * a[7]) -
        a[1] * (a[3] * a[8] - a[5] * a[6]) +
        a[2] * (a[3] * a[7] - a[4] * a[6]);
    final i = <double>[
      (a[4] * a[8] - a[5] * a[7]) / det,
      (a[2] * a[7] - a[1] * a[8]) / det,
      (a[1] * a[5] - a[2] * a[4]) / det,
      (a[5] * a[6] - a[3] * a[8]) / det,
      (a[0] * a[8] - a[2] * a[6]) / det,
      (a[2] * a[3] - a[0] * a[5]) / det,
      (a[3] * a[7] - a[4] * a[6]) / det,
      (a[1] * a[6] - a[0] * a[7]) / det,
      (a[0] * a[4] - a[1] * a[3]) / det,
    ];
    double off(int r) =>
        -(i[r * 3] * _o[0] + i[r * 3 + 1] * _o[1] + i[r * 3 + 2] * _o[2]);
    return [
      i[0], i[1], i[2], 0, off(0), //
      i[3], i[4], i[5], 0, off(1), //
      i[6], i[7], i[8], 0, off(2), //
      0, 0, 0, 1, 0,
    ];
  }
}

/// Tells the controller which screen is open (so the sign-in screens stay dark).
class ThemeRouteObserver extends NavigatorObserver {
  static const Set<String> _darkOnly = {
    AppRoutes.splash,
    AppRoutes.onboarding,
    AppRoutes.welcome,
    AppRoutes.login,
    AppRoutes.register,
  };

  void _check(Route<dynamic>? route) {
    if (route is! PageRoute) return;
    final name = route.settings.name;
    if (name == null) return; // unnamed screens keep the current mode
    final dark = _darkOnly.contains(name);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ThemeController.forceDark.value = dark;
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _check(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _check(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _check(previousRoute);
}

/// Put this around the whole app (MaterialApp `builder`).
class ThemeFilter extends StatefulWidget {
  final Widget child;

  const ThemeFilter({super.key, required this.child});

  @override
  State<ThemeFilter> createState() => _ThemeFilterState();
}

class _ThemeFilterState extends State<ThemeFilter>
    with SingleTickerProviderStateMixin {
  // keeps the app alive when the filter is switched on / off
  final GlobalKey _childKey = GlobalKey();

  late final AnimationController _veil = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  late bool _shown;

  @override
  void initState() {
    super.initState();
    _shown = ThemeController.effectiveLight;
    ThemeController.filterOn.value = _shown;
    ThemeController.isLight.addListener(_onChoice);
    ThemeController.forceDark.addListener(_snap);
    _veil.addListener(_tick);
  }

  @override
  void dispose() {
    ThemeController.isLight.removeListener(_onChoice);
    ThemeController.forceDark.removeListener(_snap);
    _veil.dispose();
    super.dispose();
  }

  // The user pulled the bulb: fade through a grey flash, switch in the middle.
  void _onChoice() {
    if (ThemeController.forceDark.value) {
      _snap();
      return;
    }
    if (ThemeController.effectiveLight == _shown) return;
    _veil.forward(from: 0);
  }

  void _tick() {
    if (_veil.value >= .5 && _shown != ThemeController.effectiveLight) {
      _apply();
    }
  }

  // Changing between sign-in screens and the app: switch at once.
  void _snap() {
    if (_shown == ThemeController.effectiveLight) return;
    _veil.stop();
    _veil.value = 0;
    _apply();
  }

  void _apply() {
    if (!mounted) return;
    setState(() => _shown = ThemeController.effectiveLight);
    ThemeController.filterOn.value = _shown;
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);

    final overlay = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: _shown ? Brightness.dark : Brightness.light,
      statusBarBrightness: _shown ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: _shown
          ? const Color(0xFFF4F1EE)
          : const Color(0xFF08090D),
      systemNavigationBarIconBrightness: _shown
          ? Brightness.dark
          : Brightness.light,
    );

    final content = KeyedSubtree(key: _childKey, child: widget.child);

    return Theme(
      data: base.copyWith(
        appBarTheme: base.appBarTheme.copyWith(systemOverlayStyle: overlay),
      ),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _shown
                ? ColorFiltered(
                    colorFilter: ColorFilter.matrix(
                      ThemeController.lightMatrix,
                    ),
                    child: content,
                  )
                : content,
            AnimatedBuilder(
              animation: _veil,
              builder: (context, _) {
                final a = math.sin(math.pi * _veil.value) * .7;
                if (a <= 0.001) return const SizedBox.shrink();
                return IgnorePointer(
                  child: ColoredBox(
                    color: const Color(0xFF8A8A8A).withOpacity(a),
                    child: const SizedBox.expand(),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
