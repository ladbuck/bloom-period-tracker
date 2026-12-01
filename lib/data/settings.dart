/// User preferences. Stored as JSON alongside the cycle data.
class Settings {
  Settings({
    this.onboarded = false,
    this.name = '',
    this.cycleLength = 28,
    this.periodLength = 5,
    this.lutealLength = 14,
    this.periodReminder = true,
    this.periodReminderDaysBefore = 2,
    this.fertileReminder = false,
    this.dailyReminder = false,
    this.dailyReminderMinutes = 21 * 60,
    this.pinHash,
    this.pinSalt,
    this.biometricUnlock = false,
  });

  bool onboarded;
  String name;

  /// Used for predictions until enough cycles have been logged.
  int cycleLength;
  int periodLength;
  int lutealLength;

  bool periodReminder;
  int periodReminderDaysBefore;
  bool fertileReminder;
  bool dailyReminder;

  /// Minutes after midnight.
  int dailyReminderMinutes;

  String? pinHash;
  String? pinSalt;

  /// Unlock with fingerprint / face instead of typing the PIN (device-only).
  bool biometricUnlock;

  bool get hasPin => pinHash != null && pinSalt != null;

  Map<String, dynamic> toJson() => {
        'onboarded': onboarded,
        'name': name,
        'cycleLength': cycleLength,
        'periodLength': periodLength,
        'lutealLength': lutealLength,
        'periodReminder': periodReminder,
        'periodReminderDaysBefore': periodReminderDaysBefore,
        'fertileReminder': fertileReminder,
        'dailyReminder': dailyReminder,
        'dailyReminderMinutes': dailyReminderMinutes,
        if (pinHash != null) 'pinHash': pinHash,
        if (pinSalt != null) 'pinSalt': pinSalt,
        'biometricUnlock': biometricUnlock,
      };

  static int _int(Object? v, int fallback, int min, int max) {
    if (v is! int) return fallback;
    if (v < min) return min;
    if (v > max) return max;
    return v;
  }

  static bool _bool(Object? v, bool fallback) => v is bool ? v : fallback;

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        onboarded: _bool(j['onboarded'], false),
        name: j['name'] is String ? j['name'] as String : '',
        cycleLength: _int(j['cycleLength'], 28, 18, 60),
        periodLength: _int(j['periodLength'], 5, 1, 12),
        lutealLength: _int(j['lutealLength'], 14, 9, 17),
        periodReminder: _bool(j['periodReminder'], true),
        periodReminderDaysBefore: _int(j['periodReminderDaysBefore'], 2, 1, 5),
        fertileReminder: _bool(j['fertileReminder'], false),
        dailyReminder: _bool(j['dailyReminder'], false),
        dailyReminderMinutes: _int(j['dailyReminderMinutes'], 21 * 60, 0, 1439),
        pinHash: j['pinHash'] is String ? j['pinHash'] as String : null,
        pinSalt: j['pinSalt'] is String ? j['pinSalt'] as String : null,
        biometricUnlock: _bool(j['biometricUnlock'], false),
      );
}
