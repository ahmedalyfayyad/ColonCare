import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String medicineChannelId = 'medicine_channel';

  FlutterLocalNotificationsPlugin get plugin => _plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<void> initialize() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const settings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _plugin.initialize(settings);
    await _createChannels();

    if (Platform.isIOS) {
      await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }
  }

  Future<void> _createChannels() async {
    const channel = AndroidNotificationChannel(
      medicineChannelId,
      'Medicine Reminders',
      description: 'Scheduled medicine reminders',
      importance: Importance.max,
      playSound: true,
    );

    await _android?.createNotificationChannel(channel);
  }

  Future<bool> hasNotificationPermission() async {
    if (Platform.isAndroid) {
      final status = await Permission.notification.status;
      return status.isGranted;
    }
    return true;
  }

  Future<bool> requestNotificationPermission() async {
    if (Platform.isAndroid) {
      final pluginGranted = await _android?.requestNotificationsPermission();
      if (pluginGranted == true) return true;
      final result = await Permission.notification.request();
      return result.isGranted;
    }
    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final r = await ios?.requestPermissions(alert: true, badge: true, sound: true);
      return r ?? false;
    }
    return true;
  }

  Future<bool> hasExactAlarmPermission() async {
    if (!Platform.isAndroid) return true;
    final canSchedule = await _android?.canScheduleExactNotifications();
    if (canSchedule != null) return canSchedule;
    final status = await Permission.scheduleExactAlarm.status;
    return status.isGranted;
  }

  Future<bool> requestExactAlarmPermission() async {
    if (!Platform.isAndroid) return true;
    final pluginGranted = await _android?.requestExactAlarmsPermission();
    if (pluginGranted == true) return true;
    final result = await Permission.scheduleExactAlarm.request();
    return result.isGranted;
  }

  /// Requests notification + exact-alarm permissions needed for medicine reminders.
  Future<bool> ensureReminderPermissions() async {
    var ok = await hasNotificationPermission();
    if (!ok) {
      ok = await requestNotificationPermission();
    }
    var exact = await hasExactAlarmPermission();
    if (!exact) {
      exact = await requestExactAlarmPermission();
    }
    return ok && exact;
  }
}
