import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class CrashMonitoringService {
  CrashMonitoringService._();

  static bool _initialized = false;

  static void initialize() {
    if (_initialized) return;
    _initialized = true;

    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      debugPrint('CrashMonitoringService FlutterError: ${details.exceptionAsString()}');
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      debugPrint('CrashMonitoringService PlatformError: $error');
      debugPrint(stack.toString());
      return true;
    };
  }
}
