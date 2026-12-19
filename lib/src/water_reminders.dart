import 'dart:async';
import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'local_alarms.dart';

class WaterSchedule {
  const WaterSchedule({
    this.enabled = false,
    this.start = 8,
    this.end = 20,
    this.interval = 2,
  });
  final bool enabled;
  final int start, end, interval;
  bool get valid =>
      start >= 0 && end <= 23 && start < end && [1, 2, 3, 4].contains(interval);
  List<int> get hours => !enabled || !valid
      ? []
      : [for (var h = start; h <= end; h += interval) h];
  // Matching the clock time alone can fire today even with tomorrow's date.
  // While paused, queue dated reminders instead, with room for ordinary alarms.
  List<({int offset, int hour, bool repeat})> slots(
    int currentHour,
    bool full,
  ) {
    final times = hours;
    if (times.isEmpty) return [];
    if (!full) {
      return [
        for (final h in times)
          (offset: h <= currentHour ? 1 : 0, hour: h, repeat: true),
      ];
    }
    return [
      for (var d = 1; d <= 48 ~/ times.length; d++)
        for (final h in times) (offset: d, hour: h, repeat: false),
    ];
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'start': start,
    'end': end,
    'interval': interval,
  };
  factory WaterSchedule.from(Map m) => WaterSchedule(
    enabled: m['enabled'],
    start: m['start'],
    end: m['end'],
    interval: m['interval'],
  );
}

class WaterReminders {
  WaterReminders(this.user, this.alert);
  final String user;
  final void Function() alert;
  static const _base = 0x7fffff00;
  static const _ownerKey = 'aio.water.scheduledOwner';
  // All accounts use the same device alarm IDs. Never interleave two schedules.
  static Future<void>? _pending;
  static Future<void> _serial(Future<void> Function() work) {
    final next = (_pending ?? Future<void>.value()).then((_) => work());
    final tail = next.catchError((Object _) {});
    _pending = tail;
    tail.then((_) {
      if (identical(_pending, tail)) _pending = null;
    });
    return next;
  }

  String get _key => 'aio.water.reminder.$user';
  late final _alarms = LocalAlarms(user);
  Timer? _timer;
  bool _disposed = false;
  DateTime? _last;
  WaterSchedule schedule = const WaterSchedule();
  String? _fullDay;
  String _day(DateTime d) => d.toIso8601String().substring(0, 10);
  Future<void> restore() => _serial(_restore);
  Future<void> _restore() async {
    try {
      final prefs = SharedPreferencesAsync();
      final saved = await prefs.getString(_key);
      if (_disposed) return;
      if (saved == null) {
        if (await prefs.getString(_ownerKey) != null && !_disposed) {
          await _clear(user);
        }
        return;
      }
      final m = jsonDecode(saved) as Map;
      final plan = WaterSchedule.from(m);
      if (!plan.valid) return;
      schedule = plan;
      _fullDay = m['fullDay'];
      if (_fullDay != _day(DateTime.now())) _fullDay = null;
      await _apply(plan, false);
    } catch (_) {
      schedule = const WaterSchedule();
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }

  Future<void> newDay() async {
    if (_fullDay != null && _day(DateTime.now()) != _fullDay) {
      try {
        await sync(false);
      } catch (_) {
        /* Retry when opening the water page. */
      }
    }
  }

  Future<void> save(WaterSchedule plan, bool full) =>
      _serial(() => _save(plan, full));
  Future<void> _save(WaterSchedule plan, bool full) async {
    if (_disposed) return;
    if (!plan.valid) {
      throw const FormatException('Giờ kết thúc phải sau giờ bắt đầu.');
    }
    final oldDay = _fullDay;
    _fullDay = full ? _day(DateTime.now()) : null;
    try {
      await _apply(plan, true);
      await SharedPreferencesAsync().setString(
        _key,
        jsonEncode({...plan.toJson(), 'fullDay': _fullDay}),
      );
      schedule = plan;
    } catch (_) {
      _fullDay = oldDay;
      if (!_disposed) await _apply(schedule, false);
      rethrow;
    }
  }

  Future<void> sync(bool full) => _serial(() async {
    if (schedule.enabled &&
        (full ? _fullDay != _day(DateTime.now()) : _fullDay != null)) {
      await _save(schedule, full);
    }
  });

  static Future<void> clear(String user) => _serial(() => _clear(user));
  static Future<void> _clear(String user) async {
    if (!LocalAlarms.native) return;
    final alarms = LocalAlarms(user);
    await alarms.init();
    await _cancel(alarms.plugin);
    await SharedPreferencesAsync().remove(_ownerKey);
  }

  static Future<void> _cancel(FlutterLocalNotificationsPlugin plugin) async {
    for (final entry in await plugin.pendingNotificationRequests()) {
      if (entry.id >= _base && entry.id < _base + 48) {
        await plugin.cancel(id: entry.id);
      }
    }
  }

  Future<void> _apply(WaterSchedule plan, bool request) async {
    if (_disposed) return;
    _timer?.cancel();
    if (!LocalAlarms.native) {
      if (plan.enabled) {
        _timer = Timer.periodic(const Duration(seconds: 15), (_) {
          final now = DateTime.now();
          final slot = DateTime(now.year, now.month, now.day, now.hour);
          if (now.minute == 0 &&
              plan.hours.contains(now.hour) &&
              slot != _last &&
              _day(now) != _fullDay) {
            _last = slot;
            alert();
          }
        });
      }
      return;
    }
    await _alarms.init();
    final plugin = _alarms.plugin;
    if (request && plan.enabled) {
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
        throw const FormatException('Hãy cho phép thông báo để nhận lời nhắc.');
      }
    }
    if (_disposed) return;
    await _cancel(plugin);
    if (plan.enabled) {
      await SharedPreferencesAsync().setString(_ownerKey, user);
    } else {
      await SharedPreferencesAsync().remove(_ownerKey);
    }
    final now = tz.TZDateTime.now(tz.local);
    final slots = plan.slots(now.hour, _day(now) == _fullDay);
    for (final (index, slot) in slots.indexed) {
      if (_disposed) return;
      final when = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + slot.offset,
        slot.hour,
      );
      await plugin.zonedSchedule(
        id: _base + index,
        scheduledDate: when,
        title: 'Nhắc uống nước',
        body: 'Nghỉ một chút và uống nước nhé!',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('aio_water_v1', 'Nhắc uống nước'),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        matchDateTimeComponents: slot.repeat ? DateTimeComponents.time : null,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
