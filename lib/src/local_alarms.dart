import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

class LocalAlarms {
  LocalAlarms(this.user);
  final String user;
  final times = <int, DateTime>{};
  String get key => 'aio.alarms.$user';
  static bool get native =>
      !kIsWeb &&
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform);
  final plugin = FlutterLocalNotificationsPlugin();
  Future<void> restore() async {
    if (!native) return;
    final json = await SharedPreferencesAsync().getString(key);
    if (json == null) return;
    final saved = jsonDecode(json) as Map;
    for (final e in saved.entries) {
      final time = DateTime.parse(e.value).toLocal();
      if (time.isAfter(DateTime.now())) times[int.parse(e.key)] = time;
    }
  }

  Future<void> save() async {
    if (native) {
      await SharedPreferencesAsync().setString(
        key,
        jsonEncode({
          for (final e in times.entries)
            e.key.toString(): e.value.toUtc().toIso8601String(),
        }),
      );
    }
  }

  Future<void> init() async {
    zones.initializeTimeZones();
    tz.setLocalLocation(
      tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier),
    );
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_aio_alarm'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  Future<void> add(DateTime time) async {
    if (times.values.contains(time)) {
      throw const FormatException('Giờ này đã có báo thức.');
    }
    // The last 256 IDs are reserved for recurring hydration reminders.
    final id = Random.secure().nextInt(0x7ffffeff) + 1;
    if (native) {
      await init();
      final android = plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final ios = plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if ((android != null &&
              await android.requestNotificationsPermission() != true) ||
          (ios != null &&
              await ios.requestPermissions(alert: true, sound: true) != true)) {
        throw const FormatException('Cần cho phép thông báo để đặt báo thức.');
      }
      if (android != null &&
          await android.canScheduleExactNotifications() != true &&
          await android.requestExactAlarmsPermission() != true) {
        throw const FormatException('Cho phép báo thức chính xác rồi thử lại.');
      }
      if (!time.isAfter(DateTime.now())) {
        throw const FormatException('Giờ đã qua, hãy chọn lại.');
      }
      await plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime.from(time, tz.local),
        title: 'All in one',
        body: 'Đến giờ rồi!',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'aio_alarm_v1',
            'Báo thức',
            category: AndroidNotificationCategory.alarm,
            importance: Importance.max,
            priority: Priority.high,
            audioAttributesUsage: AudioAttributesUsage.alarm,
          ),
          iOS: DarwinNotificationDetails(
            presentSound: true,
            presentAlert: true,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.alarmClock,
      );
    }
    times[id] = time;
    try {
      await save();
    } catch (_) {
      times.remove(id);
      if (native) await plugin.cancel(id: id);
      rethrow;
    }
  }

  Future<void> remove(int id) async {
    if (native) {
      await init();
      await plugin.cancel(id: id);
    }
    times.remove(id);
    await save();
  }
}
