import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/cycle_store.dart';
import '../logic/dates.dart';

/// Local (on-device) reminders. Nothing is sent to a server.
class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const int _morning = 9 * 60;

  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'bloom_reminders',
      'Cycle reminders',
      channelDescription: 'Period, fertile window and daily check-in reminders',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_bloom',
      color: Color(0xFFE84A76),
    ),
  );

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      _setLocalLocation();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_bloom'),
      );
      await _plugin.initialize(settings: settings);
      _ready = true;
    } catch (e) {
      debugPrint('Bloom: notifications unavailable: $e');
    }
  }

  /// The timezone package can't read the device zone by itself, so pick a
  /// zone whose current UTC offset matches the device's.
  static void _setLocalLocation() {
    final now = DateTime.now();
    final offset = now.timeZoneOffset;
    try {
      tz.setLocalLocation(tz.getLocation(now.timeZoneName));
      return;
    } catch (_) {
      // timeZoneName is usually an abbreviation such as "NPT"; fall through.
    }
    final ms = now.millisecondsSinceEpoch;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.timeZone(ms).offset == offset) {
        tz.setLocalLocation(loc);
        return;
      }
    }
    tz.setLocalLocation(tz.UTC);
  }

  static Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      return granted ?? true;
    } catch (e) {
      debugPrint('Bloom: permission request failed: $e');
      return false;
    }
  }

  /// Cancels and re-creates every reminder from the latest predictions.
  static Future<void> reschedule(CycleStore store) async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      final s = store.settings;
      if (!s.onboarded) return;
      final engine = store.engine;
      final now = tz.TZDateTime.now(tz.local);
      var id = 100;

      Future<void> at(DateTime day, int minutes, String title, String body) async {
        final when = tz.TZDateTime(
            tz.local, day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
        if (!when.isAfter(now)) return;
        await _plugin.zonedSchedule(
          id: id++,
          scheduledDate: when,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
        );
      }

      if (s.periodReminder && engine.hasData) {
        final before = s.periodReminderDaysBefore;
        for (final start in engine.predictedStarts.take(3)) {
          await at(
            addDays(start, -before),
            _morning,
            'Period coming soon 🌸',
            'Your period is expected in ${plural(before, 'day')} (${fmtShort(start)}).',
          );
          await at(
            start,
            _morning,
            'Period expected today',
            'Log it in Bloom when it starts to keep predictions accurate.',
          );
        }
      }

      if (s.fertileReminder && engine.hasData) {
        for (final w in engine.upcomingWindows.take(3)) {
          await at(
            w.start,
            _morning,
            'Fertile window starts today',
            'Higher chance of pregnancy until ${fmtShort(w.end)}. Ovulation most likely ${fmtShort(w.ovulation)}.',
          );
        }
      }

      if (s.dailyReminder) {
        final m = s.dailyReminderMinutes;
        var first =
            tz.TZDateTime(tz.local, now.year, now.month, now.day, m ~/ 60, m % 60);
        if (!first.isAfter(now)) first = first.add(const Duration(days: 1));
        await _plugin.zonedSchedule(
          id: 1,
          scheduledDate: first,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: 'How are you feeling today?',
          body: 'Take 10 seconds to log your symptoms and mood.',
          matchDateTimeComponents: DateTimeComponents.time,
        );
      }
    } catch (e) {
      debugPrint('Bloom: could not schedule reminders: $e');
    }
  }
}
