import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/cycle_engine.dart';
import '../logic/dates.dart';
import 'day_log.dart';
import 'settings.dart';

/// Single source of truth for the app. Everything lives on the device in
/// SharedPreferences as one JSON document — no account, no network.
class CycleStore extends ChangeNotifier {
  CycleStore._(this._prefs);

  static const storageKey = 'bloom.data.v1';
  static const backupFormat = 'bloom-backup';

  final SharedPreferences _prefs;
  final Set<DateTime> _periodDays = {};
  final Map<String, DayLog> _logs = {};
  Settings _settings = Settings();
  CycleEngine? _engine;

  /// Called whenever something that affects reminders changes.
  void Function(CycleStore store)? onScheduleChanged;

  static Future<CycleStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    final store = CycleStore._(prefs);
    final raw = prefs.getString(storageKey);
    if (raw != null) {
      try {
        store._apply(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('Bloom: could not read saved data: $e');
      }
    }
    return store;
  }

  // ---------------------------------------------------------------- reading

  Settings get settings => _settings;

  Set<DateTime> get periodDays => Set.unmodifiable(_periodDays);

  Map<String, DayLog> get logs => Map.unmodifiable(_logs);

  bool get hasPin => _settings.hasPin;

  CycleEngine get engine {
    final now = todayDate();
    final cached = _engine;
    if (cached != null && sameDay(cached.today, now)) return cached;
    return _engine = CycleEngine(
      periodDays: _periodDays,
      defaultCycleLength: _settings.cycleLength,
      defaultPeriodLength: _settings.periodLength,
      lutealLength: _settings.lutealLength,
      now: now,
    );
  }

  DayLog logFor(DateTime day) => _logs[dateKey(day)]?.copy() ?? DayLog();

  bool hasLog(DateTime day) => _logs.containsKey(dateKey(day));

  // ---------------------------------------------------------------- writing

  void _changed({bool schedule = true}) {
    _engine = null;
    _persist();
    notifyListeners();
    if (schedule) onScheduleChanged?.call(this);
  }

  void _persist() {
    _prefs.setString(storageKey, jsonEncode(_toJson(includePin: true)));
  }

  /// Marks a new period starting on [day] and fills in the usual period
  /// length (like most trackers do). Stops early if it reaches an
  /// already-logged period.
  void startPeriod(DateTime day) {
    final start = dateOnly(day);
    final length = engine.avgPeriodLength;
    for (var i = 0; i < length; i++) {
      final d = addDays(start, i);
      if (i > 0 && _periodDays.contains(d)) break;
      _periodDays.add(d);
    }
    _changed();
  }

  /// Ends the period that contains [day] on that day.
  void endPeriodOn(DateTime day) {
    final p = engine.periodContaining(day);
    if (p == null) return;
    _periodDays.removeWhere((d) => d.isAfter(dateOnly(day)) && !d.isAfter(p.end));
    _changed();
  }

  void setPeriodDays(Set<DateTime> days) {
    _periodDays
      ..clear()
      ..addAll(days.map(dateOnly));
    _changed();
  }

  void setPeriodDay(DateTime day, bool isPeriod) {
    final d = dateOnly(day);
    if (isPeriod) {
      _periodDays.add(d);
    } else {
      _periodDays.remove(d);
    }
    _changed();
  }

  void saveLog(DateTime day, DayLog log) {
    final key = dateKey(day);
    if (log.isEmpty) {
      _logs.remove(key);
    } else {
      _logs[key] = log.copy();
    }
    // Logging a real flow means it's a period day.
    if (log.flow != null && DayLog.heavyFlows.contains(log.flow)) {
      _periodDays.add(dateOnly(day));
    }
    _changed();
  }

  void updateSettings(void Function(Settings s) change) {
    change(_settings);
    _changed();
  }

  void completeOnboarding({
    required String name,
    required DateTime? lastPeriodStart,
    required int periodLength,
    required int cycleLength,
    required bool periodReminder,
  }) {
    _settings
      ..name = name.trim()
      ..periodLength = periodLength
      ..cycleLength = cycleLength
      ..periodReminder = periodReminder
      ..onboarded = true;
    _engine = null;
    if (lastPeriodStart != null) {
      final start = dateOnly(lastPeriodStart);
      for (var i = 0; i < periodLength; i++) {
        _periodDays.add(addDays(start, i));
      }
    }
    _changed();
  }

  // ---------------------------------------------------------------- PIN

  static String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  void setPin(String pin) {
    final rnd = Random.secure();
    final salt = base64Url.encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
    _settings
      ..pinSalt = salt
      ..pinHash = _hash(salt, pin);
    _changed(schedule: false);
  }

  bool checkPin(String pin) {
    final salt = _settings.pinSalt;
    final hash = _settings.pinHash;
    if (salt == null || hash == null) return true;
    return _hash(salt, pin) == hash;
  }

  void clearPin() {
    _settings
      ..pinSalt = null
      ..pinHash = null;
    _changed(schedule: false);
  }

  // ---------------------------------------------------------------- backup

  Map<String, dynamic> _toJson({required bool includePin}) {
    final days = _periodDays.map(dateKey).toList()..sort();
    final settings = _settings.toJson();
    if (!includePin) {
      settings.remove('pinHash');
      settings.remove('pinSalt');
    }
    return {
      'format': backupFormat,
      'version': 1,
      'periodDays': days,
      'logs': _logs.map((k, v) => MapEntry(k, v.toJson())),
      'settings': settings,
    };
  }

  void _apply(Map<String, dynamic> json, {bool keepPin = false}) {
    final days = <DateTime>{};
    final rawDays = json['periodDays'];
    if (rawDays is List) {
      for (final k in rawDays.whereType<String>()) {
        final d = tryParseKey(k);
        if (d != null) days.add(d);
      }
    }
    final logs = <String, DayLog>{};
    final rawLogs = json['logs'];
    if (rawLogs is Map) {
      rawLogs.forEach((k, v) {
        if (k is String && tryParseKey(k) != null && v is Map<String, dynamic>) {
          final log = DayLog.fromJson(v);
          if (!log.isEmpty) logs[k] = log;
        }
      });
    }
    final rawSettings = json['settings'];
    final settings = rawSettings is Map<String, dynamic>
        ? Settings.fromJson(rawSettings)
        : Settings();
    if (keepPin) {
      settings
        ..pinHash = _settings.pinHash
        ..pinSalt = _settings.pinSalt;
    }
    _periodDays
      ..clear()
      ..addAll(days);
    _logs
      ..clear()
      ..addAll(logs);
    _settings = settings;
    _engine = null;
  }

  /// A JSON backup the user can keep anywhere. The PIN is not included.
  String exportBackup() =>
      const JsonEncoder.withIndent(' ').convert(_toJson(includePin: false));

  /// Replaces all data with a backup. Returns false if the text isn't a backup.
  bool importBackup(String text) {
    try {
      final decoded = jsonDecode(text.trim());
      if (decoded is! Map<String, dynamic>) return false;
      if (decoded['format'] != backupFormat) return false;
      _apply(decoded, keepPin: true);
      _settings.onboarded = true;
      _changed();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Erases everything, including the PIN, and returns to onboarding.
  Future<void> eraseAll() async {
    _periodDays.clear();
    _logs.clear();
    _settings = Settings();
    _engine = null;
    await _prefs.remove(storageKey);
    notifyListeners();
    onScheduleChanged?.call(this);
  }
}
