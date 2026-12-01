import 'dart:math' as math;

import '../data/day_log.dart';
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

/// How an ovulation date was worked out from body signals.
enum OvulationSource { temperature, lh, mucus }

String ovulationSourceLabel(OvulationSource s) {
  switch (s) {
    case OvulationSource.temperature:
      return 'temperature rise';
    case OvulationSource.lh:
      return 'positive LH test';
    case OvulationSource.mucus:
      return 'cervical mucus';
  }
}

/// Ovulation found from what the user logged (not just the calendar).
class OvulationEvent {
  const OvulationEvent(this.date, this.source);

  final DateTime date;
  final OvulationSource source;

  /// Temperature and LH are reliable enough to learn the luteal phase from.
  bool get reliable => source != OvulationSource.mucus;
}

/// One completed (or current) cycle, for the insights history.
class CycleRecord {
  const CycleRecord({
    required this.start,
    required this.length,
    required this.periodLength,
    required this.isCurrent,
    this.ovulationDay,
    this.ovulationSource,
  });

  final DateTime start;

  /// Full length for completed cycles; days so far for the current cycle.
  final int length;
  final int periodLength;
  final bool isCurrent;

  /// Ovulation as a 1-based cycle day (detected or estimated).
  final int? ovulationDay;

  /// Set when ovulation was detected from body signals.
  final OvulationSource? ovulationSource;

  DateTime get end => addDays(start, length - 1);
}

enum CyclePhase { menstrual, follicular, fertile, ovulation, luteal, unknown }

enum PregnancyChance { low, medium, high }

enum PredictionConfidence { low, medium, high }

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
    this.ovulationSource,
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

  /// Non-null when this day's ovulation was detected from body signals.
  final OvulationSource? ovulationSource;

  bool get anyPeriod => isPeriod || isPredictedPeriod;
}

/// The fertile window of one cycle.
class FertileWindow {
  const FertileWindow({
    required this.cycleStart,
    required this.start,
    required this.end,
    required this.ovulation,
    this.source,
  });

  final DateTime cycleStart;
  final DateTime start;
  final DateTime end;

  /// Detected ovulation, or the most likely day.
  final DateTime ovulation;
  final OvulationSource? source;

  bool contains(DateTime d) => !d.isBefore(start) && !d.isAfter(end);
}

/// A symptom or mood that keeps showing up at the same point of the cycle.
class SymptomPattern {
  const SymptomPattern({
    required this.option,
    required this.category,
    required this.offset,
    required this.hits,
    required this.cycles,
    required this.nextDate,
  });

  final LogOption option;
  final LogCategory category;

  /// Typical day relative to the period start (-2 = two days before).
  final int offset;

  /// Cycles in which it appeared / cycles with logs around the period.
  final int hits;
  final int cycles;

  /// When it is expected next.
  final DateTime nextDate;

  String get timingLabel {
    if (offset < 0) return '${plural(-offset, 'day')} before your period';
    if (offset == 0) return 'on the first day of your period';
    return 'on day ${offset + 1} of your period';
  }
}

/// How well past periods would have been predicted by this engine.
class BacktestResult {
  const BacktestResult(this.cycles, this.meanAbsError, this.within2Days);

  final int cycles;
  final double meanAbsError;

  /// Share (0–1) of predictions within ±2 days.
  final double within2Days;
}

/// Turns logged data into cycles, averages and forecasts — and learns.
///
/// * Periods: consecutive logged days (one-day gaps allowed).
/// * Cycle length: recency-weighted average of the last 8 cycles, ignoring
///   implausible ones and likely missed logs (about twice the median).
/// * Ovulation is detected from body signals when available — a sustained
///   basal temperature rise ("3 over 6" rule), a positive LH test (+1 day) or
///   the last day of fertile-quality cervical mucus.
/// * The luteal phase (ovulation → next period) is learned from detected
///   ovulations, starting from the user's setting.
/// * Forecasts come with a range based on how much the cycles vary; once
///   ovulation is detected, the next period is predicted from the luteal phase.
class CycleEngine {
  CycleEngine({
    required Set<DateTime> periodDays,
    required this.defaultCycleLength,
    required this.defaultPeriodLength,
    required int lutealLength,
    Map<DateTime, DayLog>? logs,
    DateTime? now,
    this.forecastCycles = 14,
  })  : today = dateOnly(now ?? DateTime.now()),
        defaultLutealLength = lutealLength,
        periodDays = periodDays.map(dateOnly).toSet(),
        logs = {for (final e in (logs ?? const {}).entries) dateOnly(e.key): e.value} {
    _build();
  }

  static const int minPlausibleCycle = 15;
  static const int maxPlausibleCycle = 60;
  static const int historyWindow = 8;
  static const int _lutealPriorWeight = 2;

  final Set<DateTime> periodDays;
  final Map<DateTime, DayLog> logs;
  final int defaultCycleLength;
  final int defaultPeriodLength;
  final int defaultLutealLength;
  final int forecastCycles;
  final DateTime today;

  final List<Period> periods = [];

  /// Lengths between consecutive period starts (oldest first), unfiltered.
  final List<int> cycleLengths = [];

  /// Cycle lengths used for learning (oldest first).
  final List<int> usedCycleLengths = [];

  /// Forecast period starts, soonest first.
  final List<DateTime> predictedStarts = [];

  /// Fertile windows of past, current and future cycles, in date order.
  final List<FertileWindow> windows = [];

  /// Ovulations detected from body signals, keyed by cycle start.
  final Map<DateTime, OvulationEvent> detectedOvulations = {};

  int avgCycleLength = 28;
  int avgPeriodLength = 5;
  double cycleSd = 0;
  int shortestCycle = 28;
  int longestCycle = 28;

  /// Luteal phase used for predictions (learned or from settings).
  int lutealLength = 14;

  /// Number of detected ovulations the luteal phase was learned from.
  int lutealSamples = 0;

  /// When the next period is due, and the likely range around it.
  DateTime? expectedNextStart;
  DateTime? nextStartEarliest;
  DateTime? nextStartLatest;
  bool isLate = false;
  int daysLate = 0;
  PredictionConfidence confidence = PredictionConfidence.low;

  final Set<DateTime> _predictedPeriodDays = {};
  final List<DateTime> _allStarts = [];

  bool get hasData => periods.isNotEmpty;

  Period? get lastPeriod => periods.isEmpty ? null : periods.last;

  /// Ovulation detected in the current cycle, if any.
  OvulationEvent? get currentOvulation {
    final last = lastPeriod;
    return last == null ? null : detectedOvulations[last.start];
  }

  /// Plausible cycle lengths (oldest first).
  List<int> get usableCycleLengths => usedCycleLengths;

  // ------------------------------------------------------------------ build

  void _build() {
    _groupPeriods();
    _learnCycleLength();
    _learnPeriodLength();
    _detectOvulations();
    _learnLutealPhase();
    _forecast();
    _allStarts
      ..addAll(periods.map((p) => p.start))
      ..addAll(predictedStarts)
      ..sort();
  }

  void _groupPeriods() {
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
    for (var i = 1; i < periods.length; i++) {
      cycleLengths.add(daysBetween(periods[i - 1].start, periods[i].start));
    }
  }

  /// Plausible lengths with likely missed logs removed.
  static List<int> cleanCycles(List<int> raw) {
    final plausible =
        raw.where((l) => l >= minPlausibleCycle && l <= maxPlausibleCycle).toList();
    if (plausible.length < 4) return plausible;
    final m = _median(plausible);
    return plausible.where((l) => l <= m * 1.6 && l >= m * 0.55).toList();
  }

  /// Recency-weighted average of the last [historyWindow] cycles.
  static double weightedAverage(List<int> cycles) {
    final recent = cycles.length > historyWindow
        ? cycles.sublist(cycles.length - historyWindow)
        : cycles;
    var sum = 0.0;
    var weights = 0.0;
    for (var i = 0; i < recent.length; i++) {
      final w = (i + 1).toDouble();
      sum += recent[i] * w;
      weights += w;
    }
    return sum / weights;
  }

  void _learnCycleLength() {
    usedCycleLengths.addAll(cleanCycles(cycleLengths));
    if (usedCycleLengths.isEmpty) {
      avgCycleLength = defaultCycleLength;
      shortestCycle = defaultCycleLength;
      longestCycle = defaultCycleLength;
      cycleSd = 0;
    } else {
      avgCycleLength = weightedAverage(usedCycleLengths).round();
      final recent = usedCycleLengths.length > historyWindow
          ? usedCycleLengths.sublist(usedCycleLengths.length - historyWindow)
          : usedCycleLengths;
      shortestCycle = recent.reduce(math.min);
      longestCycle = recent.reduce(math.max);
      cycleSd = _sd(recent);
    }
    avgCycleLength = _clampInt(avgCycleLength, minPlausibleCycle, maxPlausibleCycle);
  }

  void _learnPeriodLength() {
    final lengths = periods.map((p) => p.length).where((l) => l <= 15).toList();
    final recent =
        lengths.length > 6 ? lengths.sublist(lengths.length - 6) : lengths;
    avgPeriodLength = recent.isEmpty
        ? defaultPeriodLength
        : (recent.reduce((a, b) => a + b) / recent.length).round();
    avgPeriodLength = _clampInt(avgPeriodLength, 1, 15);
    if (avgCycleLength <= avgPeriodLength) avgCycleLength = avgPeriodLength + 1;
  }

  // --------------------------------------------------- ovulation detection

  void _detectOvulations() {
    for (var i = 0; i < periods.length; i++) {
      final p = periods[i];
      final end = i + 1 < periods.length ? addDays(periods[i + 1].start, -1) : today;
      if (end.isBefore(p.start)) continue;
      final ev = detectOvulation(p, end);
      if (ev != null) detectedOvulations[p.start] = ev;
    }
  }

  /// Finds ovulation in the cycle from [period] up to [cycleEnd] using the
  /// logged temperature, LH tests and cervical mucus.
  OvulationEvent? detectOvulation(Period period, DateTime cycleEnd) {
    final temps = <MapEntry<DateTime, double>>[];
    DateTime? lh;
    DateTime? lastMucus;
    for (var d = period.start; !d.isAfter(cycleEnd); d = addDays(d, 1)) {
      final log = logs[d];
      if (log == null) continue;
      if (log.temperature != null) temps.add(MapEntry(d, log.temperature!));
      if (d.isAfter(period.end)) {
        if (lh == null && log.lh == 'positive') lh = d;
        if (log.discharge.contains('egg_white') || log.discharge.contains('watery')) {
          lastMucus = d;
        }
      }
    }

    final tempOv = _thermalShift(temps, period.end);
    final lhOv = lh == null ? null : addDays(lh, 1);

    if (tempOv != null) {
      if (lhOv != null && daysBetween(tempOv, lhOv).abs() <= 2) {
        return OvulationEvent(lhOv, OvulationSource.temperature);
      }
      return OvulationEvent(tempOv, OvulationSource.temperature);
    }
    if (lhOv != null) return OvulationEvent(lhOv, OvulationSource.lh);
    // Mucus peak only counts once 3 days have passed without fertile mucus.
    if (lastMucus != null && daysBetween(lastMucus, cycleEnd) >= 3) {
      return OvulationEvent(lastMucus, OvulationSource.mucus);
    }
    return null;
  }

  /// "3 over 6": three readings above the highest of the previous six, the
  /// third at least 0.2 °C higher (or a fourth high reading). Ovulation is
  /// taken as the day before the first high reading.
  static DateTime? _thermalShift(List<MapEntry<DateTime, double>> temps, DateTime periodEnd) {
    for (var j = 6; j + 2 < temps.length; j++) {
      if (!temps[j].key.isAfter(periodEnd)) continue;
      final lows = temps.sublist(j - 6, j).map((e) => e.value);
      final cover = lows.reduce(math.max);
      final a = temps[j], b = temps[j + 1], c = temps[j + 2];
      if (daysBetween(a.key, c.key) > 4) continue;
      if (a.value <= cover || b.value <= cover || c.value <= cover) continue;
      final strongThird = c.value >= cover + 0.2 - 1e-9;
      final fourthHigh = j + 3 < temps.length &&
          temps[j + 3].value > cover &&
          daysBetween(c.key, temps[j + 3].key) <= 2;
      if (strongThird || fourthHigh) return addDays(a.key, -1);
    }
    return null;
  }

  void _learnLutealPhase() {
    final samples = <int>[];
    for (var i = 0; i + 1 < periods.length; i++) {
      final ev = detectedOvulations[periods[i].start];
      if (ev == null || !ev.reliable) continue;
      final l = daysBetween(ev.date, periods[i + 1].start);
      if (l >= 7 && l <= 19) samples.add(l);
    }
    lutealSamples = samples.length;
    final recent = samples.length > 6 ? samples.sublist(samples.length - 6) : samples;
    final sum = recent.fold<int>(0, (a, b) => a + b) +
        defaultLutealLength * _lutealPriorWeight;
    lutealLength = (sum / (recent.length + _lutealPriorWeight)).round();
    lutealLength = _clampInt(lutealLength, 7, 19);
  }

  // ---------------------------------------------------------------- forecast

  /// Offsets (relative to a cycle's most likely ovulation) of the earliest
  /// and latest likely ovulation, from how much the cycles vary.
  (int, int) get _ovulationSpread {
    if (usedCycleLengths.length < 3) return (-2, 2);
    return (shortestCycle - avgCycleLength, longestCycle - avgCycleLength);
  }

  FertileWindow _windowFor(DateTime cycleStart, DateTime mostLikely, {bool spread = true}) {
    final (lo, hi) = spread ? _ovulationSpread : (0, 0);
    final earliest = addDays(mostLikely, math.min(lo, 0));
    final latest = addDays(mostLikely, math.max(hi, 0));
    return FertileWindow(
      cycleStart: cycleStart,
      start: maxDate(addDays(earliest, -5), addDays(cycleStart, 1)),
      end: addDays(latest, 1),
      ovulation: mostLikely,
    );
  }

  FertileWindow _detectedWindow(DateTime cycleStart, OvulationEvent ev) => FertileWindow(
        cycleStart: cycleStart,
        start: maxDate(addDays(ev.date, -5), addDays(cycleStart, 1)),
        end: addDays(ev.date, 1),
        ovulation: ev.date,
        source: ev.source,
      );

  void _forecast() {
    // Past cycles.
    for (var i = 0; i + 1 < periods.length; i++) {
      final start = periods[i].start;
      final ev = detectedOvulations[start];
      final len = daysBetween(start, periods[i + 1].start);
      if (ev != null) {
        windows.add(_detectedWindow(start, ev));
      } else if (len >= minPlausibleCycle && len <= maxPlausibleCycle) {
        windows.add(_windowFor(start, addDays(periods[i + 1].start, -lutealLength), spread: false));
      }
    }

    final last = lastPeriod;
    if (last == null) return;

    // Current cycle.
    final current = detectedOvulations[last.start];
    DateTime expected;
    int margin;
    if (current != null && current.reliable) {
      expected = addDays(current.date, lutealLength);
      margin = lutealSamples >= 2 ? 1 : 2;
      windows.add(_detectedWindow(last.start, current));
    } else {
      expected = addDays(last.start, avgCycleLength);
      margin = usedCycleLengths.length >= 3
          ? _clampInt(cycleSd.round(), 1, 7)
          : 3;
      if (current != null) {
        windows.add(_detectedWindow(last.start, current));
      } else {
        windows.add(_windowFor(last.start, addDays(expected, -lutealLength)));
      }
    }
    if (!expected.isAfter(last.end)) expected = addDays(last.end, 1);
    expectedNextStart = expected;
    nextStartEarliest = maxDate(addDays(expected, -margin), addDays(last.end, 1));
    nextStartLatest = addDays(expected, margin);

    var base = expected;
    if (today.isAfter(expected)) {
      isLate = true;
      daysLate = daysBetween(expected, today);
      base = addDays(today, 1);
    }

    // Future cycles.
    for (var k = 0; k < forecastCycles; k++) {
      final start = addDays(base, k * avgCycleLength);
      predictedStarts.add(start);
      for (var j = 0; j < avgPeriodLength; j++) {
        _predictedPeriodDays.add(addDays(start, j));
      }
      windows.add(_windowFor(start, addDays(start, avgCycleLength - lutealLength)));
    }
    windows.sort((a, b) => a.start.compareTo(b.start));

    // Confidence.
    final n = usedCycleLengths.length;
    if ((current != null && current.reliable && lutealSamples >= 1) ||
        (n >= 6 && cycleSd <= 2.0)) {
      confidence = PredictionConfidence.high;
    } else if (n >= 3 && cycleSd <= 4.0) {
      confidence = PredictionConfidence.medium;
    } else {
      confidence = PredictionConfidence.low;
    }
  }

  // ----------------------------------------------------------------- queries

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

  FertileWindow? windowForCycle(DateTime cycleStart) {
    for (final w in windows) {
      if (sameDay(w.cycleStart, cycleStart)) return w;
    }
    return null;
  }

  FertileWindow? _windowContaining(DateTime d) {
    for (final w in windows) {
      if (w.contains(d)) return w;
      if (w.start.isAfter(d)) break;
    }
    return null;
  }

  /// Detected or most likely ovulation for the cycle starting at [cycleStart].
  DateTime? ovulationForCycle(DateTime cycleStart) =>
      windowForCycle(cycleStart)?.ovulation;

  /// All ovulation days (detected or most likely), sorted.
  List<DateTime> get ovulationDays => windows.map((w) => w.ovulation).toList();

  /// Days until the next forecast period (0 = today). Null when late or no data.
  int? get daysUntilNextPeriod {
    if (expectedNextStart == null || isLate) return null;
    return daysBetween(today, expectedNextStart!);
  }

  /// Fertile windows that haven't ended yet.
  List<FertileWindow> get upcomingWindows =>
      windows.where((w) => !w.end.isBefore(today)).toList();

  /// Upcoming ovulation estimates (today or later).
  List<DateTime> get upcomingOvulations => windows
      .map((w) => w.ovulation)
      .where((d) => !d.isBefore(today))
      .toList();

  DayInfo infoFor(DateTime raw) {
    final d = dateOnly(raw);
    final logged = periodDays.contains(d);
    final predicted =
        !logged && !d.isBefore(today) && _predictedPeriodDays.contains(d);
    final anyPeriod = logged || predicted;
    final w = anyPeriod ? null : _windowContaining(d);
    final fertile = w != null;
    final ovulation = w != null && sameDay(w.ovulation, d);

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
      final cw = windowForCycle(start);
      phase = (cw == null || d.isBefore(cw.start))
          ? CyclePhase.follicular
          : CyclePhase.luteal;
    }

    var chance = PregnancyChance.low;
    OvulationSource? source;
    if (w != null) {
      final diff = daysBetween(d, w.ovulation);
      chance = (diff >= 0 && diff <= 2) ? PregnancyChance.high : PregnancyChance.medium;
      if (ovulation) source = w.source;
    }

    return DayInfo(
      date: d,
      isPeriod: logged,
      isPredictedPeriod: predicted,
      isFertile: fertile,
      isOvulation: ovulation,
      isFuture: d.isAfter(today),
      isToday: sameDay(d, today),
      cycleDay: cycleDay,
      phase: phase,
      chance: chance,
      ovulationSource: source,
    );
  }

  /// Cycle history for insights, most recent first.
  List<CycleRecord> history({int limit = 12}) {
    final out = <CycleRecord>[];
    for (var i = periods.length - 1; i >= 0 && out.length < limit; i--) {
      final p = periods[i];
      final w = windowForCycle(p.start);
      final ev = detectedOvulations[p.start];
      final isCurrent = i == periods.length - 1;
      final len = isCurrent
          ? math.max(1, daysBetween(p.start, today) + 1)
          : daysBetween(p.start, periods[i + 1].start);
      out.add(CycleRecord(
        start: p.start,
        length: len,
        periodLength: p.length,
        isCurrent: isCurrent,
        ovulationDay: w == null ? null : daysBetween(p.start, w.ovulation) + 1,
        ovulationSource: ev?.source,
      ));
    }
    return out;
  }

  /// Difference between the longest and shortest of the recent cycles.
  int? get cycleVariation {
    if (usedCycleLengths.length < 2) return null;
    return longestCycle - shortestCycle;
  }

  /// Replays history: predicts each period from the cycles before it.
  BacktestResult? backtest() {
    final errors = <int>[];
    for (var i = 3; i < cycleLengths.length; i++) {
      final actual = cycleLengths[i];
      if (actual < minPlausibleCycle || actual > maxPlausibleCycle) continue;
      final previous = cleanCycles(cycleLengths.sublist(0, i));
      if (previous.length < 3) continue;
      errors.add((actual - weightedAverage(previous).round()).abs());
    }
    if (errors.length < 3) return null;
    final mean = errors.reduce((a, b) => a + b) / errors.length;
    final within = errors.where((e) => e <= 2).length / errors.length;
    return BacktestResult(errors.length, mean, within);
  }

  /// Symptoms and moods that recur around the period, learned from logs.
  List<SymptomPattern> symptomPatterns() {
    if (periods.length < 4) return const [];
    final next = predictedStarts.isEmpty ? null : predictedStarts.first;
    if (next == null) return const [];
    const window = (-7, 2);
    final starts = periods.map((p) => p.start).toList();
    final recentStarts =
        starts.length > historyWindow ? starts.sublist(starts.length - historyWindow) : starts;

    var cyclesWithLogs = 0;
    final firstOffsets = <String, List<int>>{};
    final categoryOf = <String, LogCategory>{};
    for (final s in recentStarts.skip(1)) {
      var anyLog = false;
      final seen = <String>{};
      for (var o = window.$1; o <= window.$2; o++) {
        final log = logs[addDays(s, o)];
        if (log == null || log.isEmpty) continue;
        anyLog = true;
        for (final c in [LogCatalog.symptoms, LogCatalog.moods]) {
          for (final id in log.selectionFor(c.id)) {
            if (c.exclusiveIds.contains(id)) continue;
            final key = '${c.id}:$id';
            categoryOf[key] = c;
            if (seen.add(key)) (firstOffsets[key] ??= []).add(o);
          }
        }
      }
      if (anyLog) cyclesWithLogs++;
    }
    if (cyclesWithLogs < 3) return const [];

    final out = <SymptomPattern>[];
    firstOffsets.forEach((key, offsets) {
      if (offsets.length < 3 || offsets.length / cyclesWithLogs < 0.5) return;
      final c = categoryOf[key]!;
      final option = c.byId(key.substring(key.indexOf(':') + 1));
      if (option == null) return;
      final offset = _median(offsets).round();
      out.add(SymptomPattern(
        option: option,
        category: c,
        offset: offset,
        hits: offsets.length,
        cycles: cyclesWithLogs,
        nextDate: addDays(next, offset),
      ));
    });
    out.sort((a, b) {
      final byShare = (b.hits / b.cycles).compareTo(a.hits / a.cycles);
      return byShare != 0 ? byShare : a.offset.compareTo(b.offset);
    });
    return out;
  }

  // ------------------------------------------------------------------ maths

  static double _median(List<int> xs) {
    final s = [...xs]..sort();
    final mid = s.length ~/ 2;
    return s.length.isOdd ? s[mid].toDouble() : (s[mid - 1] + s[mid]) / 2;
  }

  static double _sd(List<int> xs) {
    if (xs.length < 2) return 0;
    final mean = xs.reduce((a, b) => a + b) / xs.length;
    final v = xs.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b) / xs.length;
    return math.sqrt(v);
  }

  static int _clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);
}
