import 'dates.dart';

/// A run of logged period days.
class Period {
  const Period(this.start, this.end);

  final DateTime start;
  final DateTime end;

  int get length => daysBetween(start, end) + 1;

  bool contains(DateTime d) => !d.isBefore(start) && !d.isAfter(end);

  @override
  String toString() => 'Period(${dateKey(start)} → ${dateKey(end)})';
}

/// One completed (or current) cycle, for the insights history.
class CycleRecord {
  const CycleRecord({
    required this.start,
    required this.length,
    required this.periodLength,
    required this.isCurrent,
    this.ovulationDay,
  });

  final DateTime start;

  /// Full length for completed cycles; days so far for the current cycle.
  final int length;
  final int periodLength;
  final bool isCurrent;

  /// Estimated ovulation as a 1-based cycle day.
  final int? ovulationDay;

  DateTime get end => addDays(start, length - 1);
}

enum CyclePhase { menstrual, follicular, fertile, ovulation, luteal, unknown }

enum PregnancyChance { low, medium, high }

/// Everything the UI needs to know about a single calendar day.
class DayInfo {
  const DayInfo({
    required this.date,
    required this.isPeriod,
    required this.isPredictedPeriod,
    required this.isFertile,
    required this.isOvulation,
    required this.isFuture,
    required this.isToday,
    required this.phase,
    required this.chance,
    this.cycleDay,
  });

  final DateTime date;

  /// Logged by the user.
  final bool isPeriod;

  /// Forecast period day (only today or later).
  final bool isPredictedPeriod;
  final bool isFertile;
  final bool isOvulation;
  final bool isFuture;
  final bool isToday;
  final int? cycleDay;
  final CyclePhase phase;
  final PregnancyChance chance;

  bool get anyPeriod => isPeriod || isPredictedPeriod;
}

/// Turns logged period days into cycles, averages and forecasts.
///
/// Method (the same one most calendar-based trackers use):
/// * consecutive logged days (gaps of one day allowed) form a period;
/// * cycle length = days between consecutive period starts, averaged over
///   the last 6 plausible cycles (15–60 days), falling back to the user's
///   settings until there is history;
/// * ovulation is estimated `lutealLength` days before the next period, and
///   the fertile window is the 5 days before ovulation plus ovulation day and
///   the day after.
class CycleEngine {
  CycleEngine({
    required Set<DateTime> periodDays,
    required this.defaultCycleLength,
    required this.defaultPeriodLength,
    required this.lutealLength,
    DateTime? now,
    this.forecastCycles = 14,
  })  : today = dateOnly(now ?? DateTime.now()),
        periodDays = periodDays.map(dateOnly).toSet() {
    _build();
  }

  static const int minPlausibleCycle = 15;
  static const int maxPlausibleCycle = 60;
  static const int historyWindow = 6;

  final Set<DateTime> periodDays;
  final int defaultCycleLength;
  final int defaultPeriodLength;
  final int lutealLength;
  final int forecastCycles;
  final DateTime today;

  final List<Period> periods = [];

  /// Lengths between consecutive period starts (oldest first), unfiltered.
  final List<int> cycleLengths = [];

  /// Forecast period starts, soonest first.
  final List<DateTime> predictedStarts = [];

  /// Estimated ovulation days (past and future), sorted.
  final List<DateTime> ovulationDays = [];

  int avgCycleLength = 28;
  int avgPeriodLength = 5;

  /// When the next period was due, based on the last logged start.
  DateTime? expectedNextStart;
  bool isLate = false;
  int daysLate = 0;

  final Set<DateTime> _predictedPeriodDays = {};
  final Set<DateTime> _fertileDays = {};
  final Set<DateTime> _ovulationSet = {};
  final List<DateTime> _allStarts = [];

  bool get hasData => periods.isNotEmpty;

  Period? get lastPeriod => periods.isEmpty ? null : periods.last;

  /// Plausible cycle lengths used for averages (oldest first).
  List<int> get usableCycleLengths => cycleLengths
      .where((l) => l >= minPlausibleCycle && l <= maxPlausibleCycle)
      .toList();

  void _build() {
    // 1. Group logged days into periods.
    final days = periodDays.toList()..sort();
    DateTime? s;
    DateTime? e;
    for (final d in days) {
      if (s == null || e == null) {
        s = d;
        e = d;
      } else if (daysBetween(e, d) <= 2) {
        e = d;
      } else {
        periods.add(Period(s, e));
        s = d;
        e = d;
      }
    }
    if (s != null && e != null) periods.add(Period(s, e));

    // 2. Cycle lengths and averages.
    for (var i = 1; i < periods.length; i++) {
      cycleLengths.add(daysBetween(periods[i - 1].start, periods[i].start));
    }
    final usable = usableCycleLengths;
    final recentCycles = usable.length > historyWindow
        ? usable.sublist(usable.length - historyWindow)
        : usable;
    avgCycleLength =
        recentCycles.isEmpty ? defaultCycleLength : _mean(recentCycles);

    final periodLengths =
        periods.map((p) => p.length).where((l) => l <= 15).toList();
    final recentPeriods = periodLengths.length > historyWindow
        ? periodLengths.sublist(periodLengths.length - historyWindow)
        : periodLengths;
    avgPeriodLength =
        recentPeriods.isEmpty ? defaultPeriodLength : _mean(recentPeriods);

    avgPeriodLength = _clampInt(avgPeriodLength, 1, 15);
    avgCycleLength =
        _clampInt(avgCycleLength, minPlausibleCycle, maxPlausibleCycle);
    if (avgCycleLength <= avgPeriodLength) avgCycleLength = avgPeriodLength + 1;

    // 3. Historical ovulation estimates.
    for (var i = 1; i < periods.length; i++) {
      final len = daysBetween(periods[i - 1].start, periods[i].start);
      if (len >= minPlausibleCycle && len <= maxPlausibleCycle) {
        ovulationDays.add(addDays(periods[i].start, -lutealLength));
      }
    }

    // 4. Forecast.
    final last = lastPeriod;
    if (last != null) {
      final expected = addDays(last.start, avgCycleLength);
      expectedNextStart = expected;
      ovulationDays.add(addDays(expected, -lutealLength));

      var base = expected;
      if (today.isAfter(expected)) {
        isLate = true;
        daysLate = daysBetween(expected, today);
        base = addDays(today, 1);
      }
      if (!base.isAfter(last.end)) base = addDays(last.end, 1);

      for (var k = 0; k < forecastCycles; k++) {
        final start = addDays(base, k * avgCycleLength);
        predictedStarts.add(start);
        for (var j = 0; j < avgPeriodLength; j++) {
          _predictedPeriodDays.add(addDays(start, j));
        }
        ovulationDays.add(addDays(start, avgCycleLength - lutealLength));
      }
    }
    ovulationDays.sort();

    for (final ov in ovulationDays) {
      _ovulationSet.add(ov);
      for (var j = -5; j <= 1; j++) {
        _fertileDays.add(addDays(ov, j));
      }
    }

    _allStarts
      ..addAll(periods.map((p) => p.start))
      ..addAll(predictedStarts)
      ..sort();
  }

  static int _mean(List<int> xs) =>
      (xs.reduce((a, b) => a + b) / xs.length).round();

  static int _clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

  bool isLoggedPeriod(DateTime d) => periodDays.contains(dateOnly(d));

  Period? periodContaining(DateTime d) {
    final day = dateOnly(d);
    for (final p in periods.reversed) {
      if (p.contains(day)) return p;
      if (p.end.isBefore(day)) break;
    }
    return null;
  }

  /// The start of the (actual or forecast) cycle that [d] belongs to.
  DateTime? cycleStartFor(DateTime d) {
    final day = dateOnly(d);
    DateTime? found;
    for (final s in _allStarts) {
      if (s.isAfter(day)) break;
      found = s;
    }
    return found;
  }

  /// Estimated ovulation for the cycle starting at [cycleStart].
  DateTime? ovulationForCycle(DateTime cycleStart) {
    for (final ov in ovulationDays) {
      if (!ov.isBefore(cycleStart)) return ov;
    }
    return null;
  }

  /// Days until the next forecast period (0 = today). Null when late or no data.
  int? get daysUntilNextPeriod {
    if (expectedNextStart == null || isLate) return null;
    return daysBetween(today, expectedNextStart!);
  }

  /// Upcoming ovulation estimates (today or later).
  List<DateTime> get upcomingOvulations =>
      ovulationDays.where((d) => !d.isBefore(today)).toList();

  DayInfo infoFor(DateTime raw) {
    final d = dateOnly(raw);
    final logged = periodDays.contains(d);
    final predicted =
        !logged && !d.isBefore(today) && _predictedPeriodDays.contains(d);
    final anyPeriod = logged || predicted;
    final ovulation = !anyPeriod && _ovulationSet.contains(d);
    final fertile = !anyPeriod && _fertileDays.contains(d);

    final start = cycleStartFor(d);
    final cycleDay = start == null ? null : daysBetween(start, d) + 1;

    CyclePhase phase;
    if (anyPeriod) {
      phase = CyclePhase.menstrual;
    } else if (ovulation) {
      phase = CyclePhase.ovulation;
    } else if (fertile) {
      phase = CyclePhase.fertile;
    } else if (start == null) {
      phase = CyclePhase.unknown;
    } else {
      final ov = ovulationForCycle(start);
      phase = (ov == null || d.isBefore(ov))
          ? CyclePhase.follicular
          : CyclePhase.luteal;
    }

    var chance = PregnancyChance.low;
    if (fertile || ovulation) {
      final ov = _nearestOvulation(d);
      final diff = ov == null ? 99 : daysBetween(d, ov);
      chance = (diff >= 0 && diff <= 2)
          ? PregnancyChance.high
          : PregnancyChance.medium;
    }

    return DayInfo(
      date: d,
      isPeriod: logged,
      isPredictedPeriod: predicted,
      isFertile: fertile || ovulation,
      isOvulation: ovulation,
      isFuture: d.isAfter(today),
      isToday: sameDay(d, today),
      cycleDay: cycleDay,
      phase: phase,
      chance: chance,
    );
  }

  DateTime? _nearestOvulation(DateTime d) {
    DateTime? best;
    var bestDiff = 1 << 30;
    for (final ov in ovulationDays) {
      final diff = daysBetween(d, ov).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = ov;
      }
    }
    return best;
  }

  /// Cycle history for insights, most recent first.
  List<CycleRecord> history({int limit = 12}) {
    final out = <CycleRecord>[];
    for (var i = periods.length - 1; i >= 0 && out.length < limit; i--) {
      final p = periods[i];
      if (i == periods.length - 1) {
        final soFar = daysBetween(p.start, today) + 1;
        final ov = ovulationForCycle(p.start);
        out.add(CycleRecord(
          start: p.start,
          length: soFar < 1 ? 1 : soFar,
          periodLength: p.length,
          isCurrent: true,
          ovulationDay: ov == null ? null : daysBetween(p.start, ov) + 1,
        ));
      } else {
        final len = daysBetween(p.start, periods[i + 1].start);
        final plausible =
            len >= minPlausibleCycle && len <= maxPlausibleCycle;
        out.add(CycleRecord(
          start: p.start,
          length: len,
          periodLength: p.length,
          isCurrent: false,
          ovulationDay: plausible ? len - lutealLength + 1 : null,
        ));
      }
    }
    return out;
  }

  /// Difference between the longest and shortest of the recent cycles.
  int? get cycleVariation {
    final usable = usableCycleLengths;
    final recent = usable.length > historyWindow
        ? usable.sublist(usable.length - historyWindow)
        : usable;
    if (recent.length < 2) return null;
    final sorted = [...recent]..sort();
    return sorted.last - sorted.first;
  }
}
