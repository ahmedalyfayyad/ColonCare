import 'package:coloncare/core/navigation/navigation_service.dart';
import 'package:coloncare/core/services/crash_monitoring_service.dart';
import 'package:coloncare/core/services/notification_manager.dart';
import 'package:coloncare/core/services/performance_baseline_service.dart';
import 'package:coloncare/core/themes/app_theme.dart';
import 'package:coloncare/features/auth/presentation/controllers/auth_controller.dart';
import 'package:coloncare/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'core/di/injector.dart';
import 'core/navigation/app_router.dart';
import 'package:flutter_background/flutter_background.dart';
import 'core/utils/doctor_phone_helper.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  CrashMonitoringService.initialize();
  PerformanceBaselineService.initialize();
  if (kIsWeb) {
    await Firebase.initializeApp();
  } else {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  // reCAPTCHA is primed in AuthRemoteDataSource right before sign-up (cold start
  // here often has no working DNS yet, which spams errors and helps nothing).
  await init();

  // flutter_background is Android-only; iOS has no implementation for this channel.
  if (!kIsWeb && Platform.isAndroid) {
    final androidConfig = FlutterBackgroundAndroidConfig(
      notificationTitle: "App Running",
      notificationText: "Running in background",
      notificationImportance: AndroidNotificationImportance.high,
    );

    final hasPermissions =
        await FlutterBackground.initialize(androidConfig: androidConfig);
    if (hasPermissions) {
      await FlutterBackground.enableBackgroundExecution();
    }
  }
  StorageService();
  await NotificationManager().initialize();
  Get.put<AuthController>(AuthController.fromInjector(), permanent: true);
  // await checkAppStatus();

  runApp(const MyApp());
}




class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Colon Care',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      initialRoute: AppRouter.splash,
      onGenerateRoute: AppRouter.generateRoute,
      navigatorKey: NavigationService().navigatorKey,
    );
  }
}