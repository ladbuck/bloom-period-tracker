import 'package:bloom/logic/cycle_engine.dart';
import 'package:bloom/logic/dates.dart';
import 'package:flutter_test/flutter_test.dart';

Set<DateTime> run(DateTime start, int n) =>
    {for (var i = 0; i < n; i++) addDays(start, i)};

CycleEngine engine(Set<DateTime> days, DateTime now) => CycleEngine(
      periodDays: days,
      defaultCycleLength: 28,
      defaultPeriodLength: 5,
      lutealLength: 14,
      now: now,
    );

/// Four periods: Aug 4, Sep 1 (+28), Sep 30 (+29), Oct 29 (+29).
final history = {
  ...run(DateTime(2026, 8, 4), 5),
  ...run(DateTime(2026, 9, 1), 5),
  ...run(DateTime(2026, 9, 30), 5),
  ...run(DateTime(2026, 10, 29), 5),
};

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

  test('averages recent cycles and forecasts the next period', () {
    final e = engine(history, DateTime(2026, 11, 20));
    expect(e.cycleLengths, [28, 29, 29]);
    expect(e.avgCycleLength, 29);
    expect(e.avgPeriodLength, 5);
    expect(e.expectedNextStart, DateTime(2026, 11, 27));
    expect(e.isLate, isFalse);
    expect(e.daysUntilNextPeriod, 7);
    expect(e.predictedStarts.first, DateTime(2026, 11, 27));
    expect(e.predictedStarts[1], DateTime(2026, 12, 26));
    expect(e.cycleVariation, 1);
  });

  test('estimates ovulation, fertile window and pregnancy chance', () {
    final e = engine(history, DateTime(2026, 11, 20));
    final ov = e.infoFor(DateTime(2026, 11, 13));
    expect(ov.isOvulation, isTrue);
    expect(ov.phase, CyclePhase.ovulation);
    expect(ov.chance, PregnancyChance.high);

    final early = e.infoFor(DateTime(2026, 11, 9));
    expect(early.isFertile, isTrue);
    expect(early.chance, PregnancyChance.medium);
    expect(e.infoFor(DateTime(2026, 11, 11)).chance, PregnancyChance.high);
    expect(e.infoFor(DateTime(2026, 11, 7)).isFertile, isFalse);

    final todayInfo = e.infoFor(DateTime(2026, 11, 20));
    expect(todayInfo.phase, CyclePhase.luteal);
    expect(todayInfo.chance, PregnancyChance.low);
    expect(todayInfo.cycleDay, 23);
    expect(e.infoFor(DateTime(2026, 11, 3)).phase, CyclePhase.follicular);
  });

  test('marks logged and predicted period days', () {
    final e = engine(history, DateTime(2026, 11, 20));
    final logged = e.infoFor(DateTime(2026, 10, 30));
    expect(logged.isPeriod, isTrue);
    expect(logged.phase, CyclePhase.menstrual);
    final predicted = e.infoFor(DateTime(2026, 11, 28));
    expect(predicted.isPredictedPeriod, isTrue);
    expect(predicted.isPeriod, isFalse);
    expect(predicted.cycleDay, 2);
    // Predictions never paint the past.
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

  test('ignores implausible cycles when averaging', () {
    final days = {
      ...run(DateTime(2026, 1, 1), 5),
      ...run(DateTime(2026, 4, 1), 5),
      ...run(DateTime(2026, 4, 29), 5),
    };
    final e = engine(days, DateTime(2026, 5, 10));
    expect(e.cycleLengths, [90, 28]);
    expect(e.avgCycleLength, 28);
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
