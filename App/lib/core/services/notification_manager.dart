import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'notification_service.dart';

class NotificationManager {
  static final NotificationManager _instance = NotificationManager._internal();
  factory NotificationManager() => _instance;
  NotificationManager._internal();

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    try {
      final timezoneName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezoneName));
    } catch (e) {
      debugPrint('NotificationManager timezone fallback: $e');
      tz.setLocalLocation(tz.UTC);
    }
    await NotificationService().initialize();
    if (!kIsWeb && Platform.isAndroid) {
      await NotificationService().ensureReminderPermissions();
    }
    _initialized = true;
    debugPrint('Notifications initialized');
  }

  bool get isInitialized => _initialized;
}
