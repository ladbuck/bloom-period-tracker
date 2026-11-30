import 'package:bloom/data/cycle_store.dart';
import 'package:bloom/data/day_log.dart';
import 'package:bloom/logic/dates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('onboarding stores the last period and settings', () async {
    final store = await CycleStore.load();
    store.completeOnboarding(
      name: ' Asha ',
      lastPeriodStart: DateTime(2026, 11, 1),
      periodLength: 6,
      cycleLength: 30,
      periodReminder: false,
    );
    expect(store.settings.onboarded, isTrue);
    expect(store.settings.name, 'Asha');
    expect(store.periodDays.length, 6);
    expect(store.engine.avgPeriodLength, 6);
    expect(store.engine.avgCycleLength, 30);

    // Data survives a restart.
    final reloaded = await CycleStore.load();
    expect(reloaded.periodDays.length, 6);
    expect(reloaded.settings.cycleLength, 30);
  });

  test('logging flow marks a period day; empty logs are removed', () async {
    final store = await CycleStore.load();
    final day = DateTime(2026, 11, 2);
    store.saveLog(day, DayLog(flow: 'medium', symptoms: {'cramps'}));
    expect(store.periodDays, contains(day));
    expect(store.logFor(day).symptoms, {'cramps'});
    store.saveLog(day, DayLog());
    expect(store.hasLog(day), isFalse);
  });

  test('exclusive options clear the others', () {
    final log = DayLog();
    log.toggle(LogCatalog.symptoms, 'cramps');
    log.toggle(LogCatalog.symptoms, 'headache');
    expect(log.symptoms, {'cramps', 'headache'});
    log.toggle(LogCatalog.symptoms, 'fine');
    expect(log.symptoms, {'fine'});
    log.toggle(LogCatalog.symptoms, 'acne');
    expect(log.symptoms, {'acne'});
    log.toggle(LogCatalog.flow, 'light');
    log.toggle(LogCatalog.flow, 'heavy');
    expect(log.flow, 'heavy');
  });

  test('start and end a period', () async {
    final store = await CycleStore.load();
    final start = addDays(todayDate(), -1);
    store.startPeriod(start);
    expect(store.periodDays.length, 5);
    store.endPeriodOn(addDays(start, 1));
    expect(store.periodDays.length, 2);
  });

  test('backup and restore round-trip', () async {
    final store = await CycleStore.load();
    store.completeOnboarding(
      name: 'A',
      lastPeriodStart: DateTime(2026, 11, 1),
      periodLength: 5,
      cycleLength: 28,
      periodReminder: true,
    );
    store.saveLog(
      DateTime(2026, 11, 3),
      DayLog(moods: {'calm'}, temperature: 36.55, note: 'hello'),
    );
    store.setPin('1234');
    final backup = store.exportBackup();
    expect(backup.contains('pinHash'), isFalse);

    await store.eraseAll();
    expect(store.periodDays, isEmpty);
    expect(store.settings.onboarded, isFalse);

    expect(store.importBackup(backup), isTrue);
    expect(store.periodDays.length, 5);
    final log = store.logFor(DateTime(2026, 11, 3));
    expect(log.moods, {'calm'});
    expect(log.temperature, 36.55);
    expect(log.note, 'hello');
    expect(store.settings.onboarded, isTrue);

    expect(store.importBackup('not a backup'), isFalse);
    expect(store.importBackup('{"format":"other"}'), isFalse);
  });

  test('PIN is hashed and checked', () async {
    final store = await CycleStore.load();
    expect(store.hasPin, isFalse);
    store.setPin('2580');
    expect(store.hasPin, isTrue);
    expect(store.settings.pinHash, isNot('2580'));
    expect(store.checkPin('2580'), isTrue);
    expect(store.checkPin('0000'), isFalse);
    store.clearPin();
    expect(store.hasPin, isFalse);
  });
}
