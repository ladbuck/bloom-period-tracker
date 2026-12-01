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
/// SharedPreferences as one JSON document. Each day carries a change
/// timestamp so two phones can be merged day-by-day when syncing.
class CycleStore extends ChangeNotifier {
  CycleStore._(this._prefs);

  static const storageKey = 'bloom.data.v1';
  static const backupFormat = 'bloom-backup';
  static const syncFormat = 'bloom-sync';

  final SharedPreferences _prefs;
  final Set<DateTime> _periodDays = {};
  final Map<String, DayLog> _logs = {};

  /// Day key → milliseconds since epoch of the last change to that day.
  final Map<String, int> _stamps = {};
  int _settingsStamp = 0;
  Settings _settings = Settings();
  CycleEngine? _engine;

  /// Increases with every local edit (not with merges from sync).
  int localRevision = 0;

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

  Map<DateTime, DayLog> get _logsByDate {
    final out = <DateTime, DayLog>{};
    _logs.forEach((k, v) {
      final d = tryParseKey(k);
      if (d != null) out[d] = v;
    });
    return out;
  }

  CycleEngine get engine {
    final now = todayDate();
    final cached = _engine;
    if (cached != null && sameDay(cached.today, now)) return cached;
    return _engine = CycleEngine(
      periodDays: _periodDays,
      defaultCycleLength: _settings.cycleLength,
      defaultPeriodLength: _settings.periodLength,
      lutealLength: _settings.lutealLength,
      logs: _logsByDate,
      now: now,
    );
  }

  DayLog logFor(DateTime day) => _logs[dateKey(day)]?.copy() ?? DayLog();

  bool hasLog(DateTime day) => _logs.containsKey(dateKey(day));

  // ---------------------------------------------------------------- writing

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  void _touch(Iterable<DateTime> days) {
    final t = _now;
    for (final d in days) {
      _stamps[dateKey(d)] = t;
    }
  }

  void _changed({bool schedule = true}) {
    _engine = null;
    localRevision++;
    _persist();
    notifyListeners();
    if (schedule) onScheduleChanged?.call(this);
  }

  void _persist() {
    _prefs.setString(storageKey, jsonEncode(_toJson(includePin: true, includeStamps: true)));
  }

  /// Marks a new period starting on [day] and fills in the usual period
  /// length (like most trackers do). Stops early if it reaches an
  /// already-logged period.
  void startPeriod(DateTime day) {
    final start = dateOnly(day);
    final length = engine.avgPeriodLength;
    final added = <DateTime>[];
    for (var i = 0; i < length; i++) {
      final d = addDays(start, i);
      if (i > 0 && _periodDays.contains(d)) break;
      if (_periodDays.add(d)) added.add(d);
    }
    _touch(added);
    _changed();
  }

  /// Ends the period that contains [day] on that day.
  void endPeriodOn(DateTime day) {
    final p = engine.periodContaining(day);
    if (p == null) return;
    final removed = _periodDays
        .where((d) => d.isAfter(dateOnly(day)) && !d.isAfter(p.end))
        .toList();
    _periodDays.removeAll(removed);
    _touch(removed);
    _changed();
  }

  void setPeriodDays(Set<DateTime> days) {
    final next = days.map(dateOnly).toSet();
    final changed = {
      ..._periodDays.difference(next),
      ...next.difference(_periodDays),
    };
    _periodDays
      ..clear()
      ..addAll(next);
    _touch(changed);
    _changed();
  }

  void setPeriodDay(DateTime day, bool isPeriod) {
    final d = dateOnly(day);
    if (isPeriod) {
      _periodDays.add(d);
    } else {
      _periodDays.remove(d);
    }
    _touch([d]);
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
    _touch([day]);
    _changed();
  }

  void updateSettings(void Function(Settings s) change) {
    change(_settings);
    _settingsStamp = _now;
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
    _settingsStamp = _now;
    _engine = null;
    if (lastPeriodStart != null) {
      final start = dateOnly(lastPeriodStart);
      final days = [for (var i = 0; i < periodLength; i++) addDays(start, i)];
      _periodDays.addAll(days);
      _touch(days);
    }
    _changed();
  }

  /// Adds periods imported from another app. Returns how many new days were added.
  int importPeriods(Iterable<Period> periods) {
    final added = <DateTime>[];
    for (final p in periods) {
      for (var d = p.start; !d.isAfter(p.end); d = addDays(d, 1)) {
        if (_periodDays.add(d)) added.add(d);
      }
    }
    if (added.isEmpty) return 0;
    _touch(added);
    _settings.onboarded = true;
    _changed();
    return added.length;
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
      ..pinHash = null
      ..biometricUnlock = false;
    _changed(schedule: false);
  }

  // ---------------------------------------------------------------- backup

  Map<String, dynamic> _toJson({required bool includePin, bool includeStamps = false}) {
    final days = _periodDays.map(dateKey).toList()..sort();
    final settings = _settings.toJson();
    if (!includePin) {
      settings.remove('pinHash');
      settings.remove('pinSalt');
      settings.remove('biometricUnlock');
    }
    return {
      'format': backupFormat,
      'version': 1,
      'periodDays': days,
      'logs': _logs.map((k, v) => MapEntry(k, v.toJson())),
      'settings': settings,
      if (includeStamps) 'stamps': _stamps,
      if (includeStamps) 'settingsStamp': _settingsStamp,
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
        ..pinSalt = _settings.pinSalt
        ..biometricUnlock = _settings.biometricUnlock;
    }
    _stamps.clear();
    final rawStamps = json['stamps'];
    if (rawStamps is Map) {
      rawStamps.forEach((k, v) {
        if (k is String && v is int) _stamps[k] = v;
      });
    }
    final ss = json['settingsStamp'];
    _settingsStamp = ss is int ? ss : 0;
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
      _touch([..._periodDays, ..._logs.keys.map(tryParseKey).whereType<DateTime>()]);
      _settingsStamp = _now;
      _changed();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Erases everything on this phone, including the PIN, and returns to onboarding.
  Future<void> eraseAll() async {
    _periodDays.clear();
    _logs.clear();
    _stamps.clear();
    _settingsStamp = 0;
    _settings = Settings();
    _engine = null;
    localRevision++;
    await _prefs.remove(storageKey);
    notifyListeners();
    onScheduleChanged?.call(this);
  }

  // ---------------------------------------------------------------- sync

  /// Everything that should be identical on all of the user's phones.
  /// Reminders and the PIN stay per-device.
  Map<String, dynamic> syncPayload() {
    final keys = <String>{..._periodDays.map(dateKey), ..._logs.keys, ..._stamps.keys};
    return {
      'format': syncFormat,
      'version': 1,
      'days': {
        for (final k in keys)
          k: {
            'p': _periodDays.contains(tryParseKey(k)),
            if (_logs[k] != null) 'log': _logs[k]!.toJson(),
            't': _stamps[k] ?? 0,
          },
      },
      'settings': {
        'onboarded': _settings.onboarded,
        'name': _settings.name,
        'cycleLength': _settings.cycleLength,
        'periodLength': _settings.periodLength,
        'lutealLength': _settings.lutealLength,
        't': _settingsStamp,
      },
    };
  }

  /// Merges another phone's data: for each day the most recent change wins.
  /// Returns true if anything here changed.
  bool mergeSyncPayload(Map<String, dynamic> remote) {
    if (remote['format'] != syncFormat) {
      throw const FormatException('Not a Bloom sync file');
    }
    var changed = false;
    final days = remote['days'];
    if (days is Map) {
      days.forEach((k, v) {
        if (k is! String || v is! Map) return;
        final d = tryParseKey(k);
        if (d == null) return;
        final t = v['t'] is int ? v['t'] as int : 0;
        final local = _stamps[k];
        final localKnown = local != null || _periodDays.contains(d) || _logs.containsKey(k);
        if (localKnown && t <= (local ?? 0)) return;
        if (v['p'] == true) {
          _periodDays.add(d);
        } else {
          _periodDays.remove(d);
        }
        final log = v['log'];
        if (log is Map<String, dynamic>) {
          final parsed = DayLog.fromJson(log);
          if (parsed.isEmpty) {
            _logs.remove(k);
          } else {
            _logs[k] = parsed;
          }
        } else {
          _logs.remove(k);
        }
        _stamps[k] = t;
        changed = true;
      });
    }
    final s = remote['settings'];
    if (s is Map<String, dynamic>) {
      final t = s['t'] is int ? s['t'] as int : 0;
      if (t > _settingsStamp) {
        final incoming = Settings.fromJson(s);
        _settings
          ..onboarded = _settings.onboarded || incoming.onboarded
          ..name = incoming.name
          ..cycleLength = incoming.cycleLength
          ..periodLength = incoming.periodLength
          ..lutealLength = incoming.lutealLength;
        _settingsStamp = t;
        changed = true;
      }
    }
    if (changed) {
      _engine = null;
      _persist();
      notifyListeners();
      onScheduleChanged?.call(this);
    }
    return changed;
  }
}
