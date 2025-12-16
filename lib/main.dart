import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';

import 'controllers/preferences_controller.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding/onboarding_flow.dart';
import 'screens/pending_deletions_check_screen.dart';
import 'services/preferences_service.dart';
import 'services/safe_photos_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Hive
  await Hive.initFlutter();
  
  // Initialize SafePhotosService
  final safePhotosService = SafePhotosService();
  await safePhotosService.init();
  
  final controller = PreferencesController(PreferencesService());
  await controller.load();
  runApp(MyApp(controller: controller));
}

class AppNavigator extends StatefulWidget {
  final PreferencesController controller;

  const AppNavigator({super.key, required this.controller});

  @override
  State<AppNavigator> createState() => _AppNavigatorState();
}

class _AppNavigatorState extends State<AppNavigator> {
  bool _pendingCheckCompleted = false;

  void _onPendingCheckCompleted() {
    setState(() {
      _pendingCheckCompleted = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.controller.preferences;
    
    if (!prefs.completedOnboarding) {
      return const OnboardingFlow();
    }

    if (!_pendingCheckCompleted) {
      return PendingDeletionsCheckScreen(
        onCompleted: _onPendingCheckCompleted,
      );
    }

    return const HomeScreen();
  }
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
      child: MaterialApp(
        title: 'Photo Cleaner',
        debugShowCheckedModeBanner: false,
        theme: _buildTheme(),
        home: AppNavigator(controller: controller),
      ),
    );
  }
}
