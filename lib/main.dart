import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'controllers/preferences_controller.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding/onboarding_flow.dart';
import 'services/preferences_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = PreferencesController(PreferencesService());
  await controller.load();
  runApp(MyApp(controller: controller));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.controller});

  final PreferencesController controller;

  ThemeData _buildTheme() {
    final base = ThemeData.light();
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: const Color(0xFF7F7FD5),
        secondary: const Color(0xFF91EAE4),
      ),
      scaffoldBackgroundColor: Colors.grey[50],
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF7F7FD5),
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<PreferencesController>.value(
      value: controller,
      child: Consumer<PreferencesController>(
        builder: (context, prefsController, _) {
          final prefs = prefsController.preferences;
          return MaterialApp(
            title: 'Photo Cleaner',
            debugShowCheckedModeBanner: false,
            theme: _buildTheme(),
            home:
                prefs.completedOnboarding ? const HomeScreen() : const OnboardingFlow(),
          );
        },
      ),
    );
  }
}
