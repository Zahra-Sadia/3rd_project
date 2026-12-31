import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../constants/app_colors.dart';
import '../../widgets/app_logo.dart';
import '../../services/currency_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  // One-time entrance: logo -> bar -> tagline, one after another.
  late final AnimationController _intro;
  // Repeats forever: the light bar slides from left to right.
  late final AnimationController _bar;
  // Slow breathing movement of the background glow circles.
  late final AnimationController _float;

  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _barFade;
  late final Animation<double> _tagFade;
  late final Animation<Offset> _tagSlide;

  Timer? _timer;

  @override
  void initState() {
    super.initState();

    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _bar = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _float = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);

    _logoFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.0, 0.45, curve: Curves.easeIn),
    );

    _logoScale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack),
      ),
    );

    _barFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.4, 0.65, curve: Curves.easeIn),
    );

    _tagFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.55, 1.0, curve: Curves.easeIn),
    );

    _tagSlide = Tween<Offset>(begin: const Offset(0, 0.8), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _intro,
            curve: const Interval(0.55, 1.0, curve: Curves.easeOutCubic),
          ),
        );

    _intro.forward();

    // Load the saved currency (and fresh rates) while the splash is showing.
    CurrencyService.init();

    _timer = Timer(const Duration(seconds: 3), () async {
      final auth = Supabase.instance.client.auth;

      // "Remember me" from the Login screen. If it was never saved (older
      // logins), the user stays logged in.
      final prefs = await SharedPreferences.getInstance();
      final remember = prefs.getBool('remember_me') ?? true;

      // A saved login but "Remember me" was off: log out now.
      if (auth.currentSession != null && !remember) {
        await auth.signOut();
      }

      if (!mounted) return;

      // Still logged in? Go straight to Home. The login stays saved on the
      // phone until the user taps Logout in More.
      final loggedIn = auth.currentSession != null;

      Navigator.pushReplacementNamed(
        context,
        loggedIn ? '/home' : '/onboarding',
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _intro.dispose();
    _bar.dispose();
    _float.dispose();
    super.dispose();
  }

  // A soft glow circle that drifts and "breathes" slowly.
  Widget _glow({
    required double size,
    required double opacity,
    required Offset drift,
  }) {
    return AnimatedBuilder(
      animation: _float,
      builder: (context, child) {
        final v = Curves.easeInOut.transform(_float.value);
        return Transform.translate(
          offset: Offset(drift.dx * v, drift.dy * v),
          child: Transform.scale(scale: 1 + 0.08 * v, child: child),
        );
      },
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.roseGold.withValues(alpha: opacity),
        ),
      ),
    );
  }

  // Thin track with a light bar that keeps sliding from left to right.
  Widget _movingBar() {
    const trackWidth = 120.0;
    const barWidth = 44.0;

    return FadeTransition(
      opacity: _barFade,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: AnimatedBuilder(
          animation: _bar,
          builder: (context, _) {
            final t = Curves.easeInOut.transform(_bar.value);
            final left = -barWidth + (trackWidth + barWidth) * t;

            return SizedBox(
              width: trackWidth,
              height: 2,
              child: Stack(
                children: [
                  Container(color: Colors.white12),
                  Positioned(
                    left: left,
                    top: 0,
                    bottom: 0,
                    width: barWidth,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.roseGold.withValues(alpha: 0),
                            AppColors.roseGold,
                            AppColors.roseGold.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // Background glow (slowly moving)
          Positioned(
            top: -140,
            right: -100,
            child: _glow(
              size: 320,
              opacity: 0.08,
              drift: const Offset(-18, 16),
            ),
          ),

          Positioned(
            bottom: -180,
            left: -120,
            child: _glow(
              size: 360,
              opacity: 0.06,
              drift: const Offset(20, -14),
            ),
          ),

          SafeArea(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FadeTransition(
                    opacity: _logoFade,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: const AppLogo(showTagline: false),
                    ),
                  ),

                  const SizedBox(height: 22),

                  _movingBar(),

                  const SizedBox(height: 18),

                  SlideTransition(
                    position: _tagSlide,
                    child: FadeTransition(
                      opacity: _tagFade,
                      child: Text(
                        'Track.Plan.Progress',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 13,
                          fontWeight: FontWeight.w300,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
