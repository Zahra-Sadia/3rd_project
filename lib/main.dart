import 'package:flutter/material.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/menu/menu_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'services/theme_controller.dart';
import 'theme/app_theme.dart';
import 'utils/app_routes.dart';
import 'screens/goals/goals_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://gxpitopdugqmxnckcwcd.supabase.co',
    publishableKey: 'sb_publishable_xvkOomNXQ4024A1GNPre0A_qG2gCbMh',
  );

  // Load the saved Dark / Light choice.
  await ThemeController.init();

  runApp(const AspireXApp());
}

class AspireXApp extends StatelessWidget {
  const AspireXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,

      title: 'Fort Vault',

      theme: AppTheme.darkTheme,

      // Switches the whole app between Dark and Light mode.
      builder: (context, child) =>
          ThemeFilter(child: child ?? const SizedBox.shrink()),
      navigatorObservers: [ThemeRouteObserver()],

      initialRoute: AppRoutes.splash,

      routes: {
        AppRoutes.splash: (context) => const SplashScreen(),

        AppRoutes.onboarding: (context) => const OnboardingScreen(),

        AppRoutes.welcome: (context) => const WelcomeScreen(),

        AppRoutes.login: (context) => const LoginScreen(),

        AppRoutes.register: (context) => const RegisterScreen(),

        AppRoutes.home: (context) => const HomeScreen(),

        AppRoutes.profile: (context) => const ProfileScreen(),

        AppRoutes.menu: (context) => const MenuScreen(),

        AppRoutes.goals: (context) => const GoalsScreen(),
      },
    );
  }
}
