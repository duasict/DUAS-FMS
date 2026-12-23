import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'integration/app_modules.dart';
import 'integration/demo_data.dart';
import 'providers/app_provider.dart';
import 'providers/org_settings_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/user_profile_provider.dart';
import 'screens/splash_screen.dart';
import 'services/notification_service.dart';
import 'services/supabase_service.dart';
import 'theme/app_theme.dart';

void main() {
  runZonedGuarded(_boot, (error, stack) {
    debugPrint('[main] Uncaught zone error: $error\n$stack');
  });
}

Future<void> _boot() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  // A widget that fails to build takes up its own space only.
  if (!kDebugMode) ErrorWidget.builder = (_) => const _BrokenWidget();

  try {
    await SupabaseService.initialize();
  } catch (e) {
    debugPrint('[main] Supabase init failed: $e');
  }

  try {
    await NotificationService.initialize();
  } catch (e) {
    debugPrint('[main] Notification init failed: $e');
  }

  // Never throws: a module that fails is marked unavailable and the rest of
  // the app starts without it.
  final modules = AppModules()..install();
  await modules.open();
  if (kDebugMode) await DemoData(modules).seedIfEmpty();

  runApp(const _FmsApp());
}

class _FmsApp extends StatelessWidget {
  const _FmsApp();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => OrgSettingsProvider()..load()),
        ChangeNotifierProvider(create: (_) => AppProvider()..initialize()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => UserProfileProvider()..load()),
      ],
      child: const FmsApp(),
    );
  }
}

class FmsApp extends StatelessWidget {
  const FmsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode    = context.watch<ThemeProvider>().mode;
    final primaryColor = context.watch<OrgSettingsProvider>().primaryColor;
    return MaterialApp(
      title: 'FMS',
      debugShowCheckedModeBanner: false,
      theme:     AppTheme.lightTheme(primaryColor),
      darkTheme: AppTheme.darkTheme(primaryColor),
      themeMode: themeMode,
      home: const SplashScreen(),
    );
  }
}

class _BrokenWidget extends StatelessWidget {
  const _BrokenWidget();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'This part hit some turbulence! Go back and open it again.',
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: TextStyle(color: Color(0xFF888888), fontSize: 14),
          ),
        ),
      );
}
