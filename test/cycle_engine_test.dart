import 'package:bloom/data/day_log.dart';
import 'package:bloom/logic/cycle_engine.dart';
import 'package:bloom/logic/dates.dart';
import 'package:flutter_test/flutter_test.dart';

Set<DateTime> run(DateTime start, int n) =>
    {for (var i = 0; i < n; i++) addDays(start, i)};

CycleEngine engine(Set<DateTime> days, DateTime now,
        {Map<DateTime, DayLog>? logs, int luteal = 14}) =>
    CycleEngine(
      periodDays: days,
      defaultCycleLength: 28,
      defaultPeriodLength: 5,
      lutealLength: luteal,
      logs: logs,
      now: now,
    );

/// Periods starting every [lengths] days from [first], 5 days each.
Set<DateTime> cyclesFrom(DateTime first, List<int> lengths) {
  final out = <DateTime>{...run(first, 5)};
  var s = first;
  for (final l in lengths) {
    s = addDays(s, l);
    out.addAll(run(s, 5));
  }
  return out;
}

/// Four periods: Aug 4, Sep 1 (+28), Sep 30 (+29), Oct 29 (+29).
final history = {
  ...run(DateTime(2026, 8, 4), 5),
  ...run(DateTime(2026, 9, 1), 5),
  ...run(DateTime(2026, 9, 30), 5),
  ...run(DateTime(2026, 10, 29), 5),
};

/// Temperatures: [lows] days at 36.30 from [from], then three high days.
Map<DateTime, DayLog> thermalShift(DateTime from, int lows) {
  final out = <DateTime, DayLog>{};
  for (var i = 0; i < lows; i++) {
    out[addDays(from, i)] = DayLog(temperature: 36.30 + (i % 2) * 0.05);
  }
  out[addDays(from, lows)] = DayLog(temperature: 36.60);
  out[addDays(from, lows + 1)] = DayLog(temperature: 36.65);
  out[addDays(from, lows + 2)] = DayLog(temperature: 36.70);
  return out;
}

void main() {
  test('daysBetween ignores daylight saving', () {
    expect(daysBetween(DateTime(2026, 3, 1), DateTime(2026, 4, 1)), 31);
    expect(daysBetween(DateTime(2026, 10, 29), DateTime(2026, 12, 5)), 37);
    expect(addDays(DateTime(2026, 12, 30), 3), DateTime(2027, 1, 2));
  });

  test('uses settings when nothing is logged', () {
    final e = CycleEngine(
      periodDays: {},
      defaultCycleLength: 30,
      defaultPeriodLength: 4,
      lutealLength: 14,
      now: DateTime(2026, 11, 30),
    );
    expect(e.hasData, isFalse);
    expect(e.avgCycleLength, 30);
    expect(e.avgPeriodLength, 4);
    expect(e.predictedStarts, isEmpty);
    expect(e.infoFor(DateTime(2026, 11, 30)).phase, CyclePhase.unknown);
  });

  test('groups logged days into periods, allowing a one-day gap', () {
    final days = {
      ...run(DateTime(2026, 10, 1), 3),
      DateTime(2026, 10, 5),
      ...run(DateTime(2026, 10, 29), 5),
    };
    final e = engine(days, DateTime(2026, 11, 10));
    expect(e.periods.length, 2);
    expect(e.periods.first.length, 5);
    expect(e.cycleLengths, [28]);
  });

  test('weights recent cycles and forecasts the next period with a range', () {
    final e = engine(history, DateTime(2026, 11, 20));
    expect(e.cycleLengths, [28, 29, 29]);
    expect(e.avgCycleLength, 29);
    expect(e.avgPeriodLength, 5);
    expect(e.expectedNextStart, DateTime(2026, 11, 27));
    expect(e.nextStartEarliest, DateTime(2026, 11, 26));
    expect(e.nextStartLatest, DateTime(2026, 11, 28));
    expect(e.isLate, isFalse);
    expect(e.daysUntilNextPeriod, 7);
    expect(e.predictedStarts.first, DateTime(2026, 11, 27));
    expect(e.predictedStarts[1], DateTime(2026, 12, 26));
    expect(e.cycleVariation, 1);
    expect(e.confidence, PredictionConfidence.medium);
  });

  test('recent cycles count more than old ones', () {
    // Older cycles were 26, recent ones 32: the average leans to 32.
    final e = engine(
      cyclesFrom(DateTime(2026, 1, 1), [26, 26, 26, 32, 32, 32]),
      DateTime(2026, 7, 1),
    );
    expect(e.avgCycleLength, greaterThan(29));
  });

  test('ignores likely missed logs and implausible cycles', () {
    final e = engine(
      cyclesFrom(DateTime(2026, 1, 1), [28, 29, 28, 57, 28, 29]),
      DateTime(2026, 8, 20),
    );
    expect(e.usedCycleLengths, [28, 29, 28, 28, 29]);
    expect(e.avgCycleLength, 28);

    final days = {
      ...run(DateTime(2026, 1, 1), 5),
      ...run(DateTime(2026, 4, 1), 5),
      ...run(DateTime(2026, 4, 29), 5),
    };
    final e2 = engine(days, DateTime(2026, 5, 10));
    expect(e2.cycleLengths, [90, 28]);
    expect(e2.avgCycleLength, 28);
  });

  test('fertile window widens with cycle variation and marks pregnancy chance', () {
    final e = engine(history, DateTime(2026, 11, 20));
    final ov = e.infoFor(DateTime(2026, 11, 13));
    expect(ov.isOvulation, isTrue);
    expect(ov.phase, CyclePhase.ovulation);
    expect(ov.chance, PregnancyChance.high);
    expect(ov.ovulationSource, isNull);

    expect(e.infoFor(DateTime(2026, 11, 9)).chance, PregnancyChance.medium);
    expect(e.infoFor(DateTime(2026, 11, 11)).chance, PregnancyChance.high);
    expect(e.infoFor(DateTime(2026, 11, 7)).isFertile, isTrue);
    expect(e.infoFor(DateTime(2026, 11, 6)).isFertile, isFalse);
    expect(e.infoFor(DateTime(2026, 11, 15)).isFertile, isFalse);

    final todayInfo = e.infoFor(DateTime(2026, 11, 20));
    expect(todayInfo.phase, CyclePhase.luteal);
    expect(todayInfo.chance, PregnancyChance.low);
    expect(todayInfo.cycleDay, 23);
    expect(e.infoFor(DateTime(2026, 11, 3)).phase, CyclePhase.follicular);
  });

  test('marks logged and predicted period days', () {
    final e = engine(history, DateTime(2026, 11, 20));
    expect(e.infoFor(DateTime(2026, 10, 30)).isPeriod, isTrue);
    final predicted = e.infoFor(DateTime(2026, 11, 28));
    expect(predicted.isPredictedPeriod, isTrue);
    expect(predicted.cycleDay, 2);
    expect(e.infoFor(DateTime(2026, 11, 19)).isPredictedPeriod, isFalse);
  });

  test('detects a late period and moves the forecast forward', () {
    final e = engine(history, DateTime(2026, 12, 5));
    expect(e.isLate, isTrue);
    expect(e.daysLate, 8);
    expect(e.daysUntilNextPeriod, isNull);
    expect(e.predictedStarts.first, DateTime(2026, 12, 6));
    expect(e.infoFor(DateTime(2026, 12, 5)).cycleDay, 38);
  });

  test('detects ovulation from a temperature rise and learns the luteal phase', () {
    // Cycle 1: period Oct 1, temperature rise on Oct 16 → ovulation Oct 15.
    // Next period Oct 27 → luteal phase of 12 days.
    final days = {...run(DateTime(2026, 10, 1), 5), ...run(DateTime(2026, 10, 27), 5)};
    final logs = {
      ...thermalShift(DateTime(2026, 10, 6), 10),
      // Current cycle: rise on Nov 9 → ovulation Nov 8.
      ...thermalShift(DateTime(2026, 10, 30), 10),
    };
    final e = engine(days, DateTime(2026, 11, 12), logs: logs);

    expect(e.detectedOvulations[DateTime(2026, 10, 1)]?.date, DateTime(2026, 10, 15));
    expect(e.detectedOvulations[DateTime(2026, 10, 1)]?.source, OvulationSource.temperature);
    expect(e.lutealSamples, 1);
    // Learned 12 days, blended with the 14-day starting point.
    expect(e.lutealLength, 13);

    expect(e.currentOvulation?.date, DateTime(2026, 11, 8));
    expect(e.expectedNextStart, DateTime(2026, 11, 21));
    expect(e.confidence, PredictionConfidence.high);

    final ovDay = e.infoFor(DateTime(2026, 11, 8));
    expect(ovDay.isOvulation, isTrue);
    expect(ovDay.ovulationSource, OvulationSource.temperature);
    expect(e.infoFor(DateTime(2026, 11, 10)).isFertile, isFalse);
    expect(e.infoFor(DateTime(2026, 11, 10)).phase, CyclePhase.luteal);
  });

  test('a positive LH test predicts ovulation the next day', () {
    final days = {...run(DateTime(2026, 10, 1), 5), ...run(DateTime(2026, 10, 29), 5)};
    final logs = {DateTime(2026, 11, 10): DayLog(lh: 'positive')};
    final e = engine(days, DateTime(2026, 11, 11), logs: logs);
    expect(e.currentOvulation?.date, DateTime(2026, 11, 11));
    expect(e.currentOvulation?.source, OvulationSource.lh);
    expect(e.infoFor(DateTime(2026, 11, 10)).chance, PregnancyChance.high);
    expect(e.expectedNextStart, DateTime(2026, 11, 25));
  });

  test('learns symptoms that recur before the period', () {
    final first = DateTime(2026, 3, 1);
    final days = cyclesFrom(first, [28, 28, 28, 28]);
    final logs = <DateTime, DayLog>{};
    for (var k = 1; k <= 4; k++) {
      final start = addDays(first, 28 * k);
      logs[addDays(start, -2)] = DayLog(symptoms: {'cramps'}, moods: {'irritated'});
      logs[addDays(start, -5)] = DayLog(symptoms: {'acne'});
    }
    // Acne only in 1 of 4 cycles → not a pattern.
    logs.remove(addDays(first, 28 * 2 - 5));
    logs.remove(addDays(first, 28 * 3 - 5));
    logs.remove(addDays(first, 28 * 4 - 5));
    final e = engine(days, addDays(first, 28 * 4 + 10), logs: logs);
    final patterns = e.symptomPatterns();
    final ids = patterns.map((p) => p.option.id).toSet();
    expect(ids, containsAll(['cramps', 'irritated']));
    expect(ids, isNot(contains('acne')));
    final cramps = patterns.firstWhere((p) => p.option.id == 'cramps');
    expect(cramps.offset, -2);
    expect(cramps.hits, 4);
    expect(cramps.nextDate, addDays(e.predictedStarts.first, -2));
    expect(cramps.timingLabel, '2 days before your period');
  });

  test('backtest measures how well past periods would have been predicted', () {
    final e = engine(
      cyclesFrom(DateTime(2026, 1, 1), [28, 28, 28, 28, 29, 28, 27]),
      DateTime(2026, 9, 1),
    );
    final b = e.backtest();
    expect(b, isNotNull);
    expect(b!.cycles, 4);
    expect(b.within2Days, 1.0);
    expect(b.meanAbsError, lessThan(1));
  });

  test('builds cycle history, newest first', () {
    final e = engine(history, DateTime(2026, 11, 20));
    final h = e.history();
    expect(h.length, 4);
    expect(h.first.isCurrent, isTrue);
    expect(h.first.length, 23);
    expect(h[1].start, DateTime(2026, 9, 30));
    expect(h[1].length, 29);
    expect(h[1].periodLength, 5);
    expect(h[1].ovulationDay, 16);
  });
}
