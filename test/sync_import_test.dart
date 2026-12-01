import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:bloom/data/cycle_store.dart';
import 'package:bloom/data/day_log.dart';
import 'package:bloom/services/flo_import.dart';
import 'package:bloom/services/sync_crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const floJson = '{"operationalData":{"cycles":['
    '{"period_start_date":"2026-09-01","period_end_date":"2026-09-05"},'
    '{"period_start_date":"2026-08-04T00:00:00","period_end_date":null},'
    '{"period_start_date":"nonsense"}'
    ']}}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sync merge: the newest change for each day wins', () async {
    final a = await CycleStore.load();
    a.completeOnboarding(
      name: 'A',
      lastPeriodStart: DateTime(2026, 10, 1),
      periodLength: 5,
      cycleLength: 28,
      periodReminder: true,
    );
    a.saveLog(DateTime(2026, 10, 3), DayLog(symptoms: {'cramps'}));
    final fromA = jsonDecode(jsonEncode(a.syncPayload())) as Map<String, dynamic>;

    // A second phone with no data.
    SharedPreferences.setMockInitialValues({});
    final b = await CycleStore.load();
    expect(b.mergeSyncPayload(fromA), isTrue);
    expect(b.periodDays.length, 5);
    expect(b.logFor(DateTime(2026, 10, 3)).symptoms, {'cramps'});
    expect(b.settings.name, 'A');
    expect(b.settings.onboarded, isTrue);

    // Later edits on phone B flow back to A.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    b.setPeriodDay(DateTime(2026, 10, 5), false);
    b.saveLog(DateTime(2026, 10, 3), DayLog(symptoms: {'headache'}));
    final fromB = jsonDecode(jsonEncode(b.syncPayload())) as Map<String, dynamic>;
    expect(a.mergeSyncPayload(fromB), isTrue);
    expect(a.periodDays.contains(DateTime(2026, 10, 5)), isFalse);
    expect(a.periodDays.length, 4);
    expect(a.logFor(DateTime(2026, 10, 3)).symptoms, {'headache'});

    // Nothing new → nothing changes.
    expect(a.mergeSyncPayload(fromB), isFalse);
    expect(() => a.mergeSyncPayload({'format': 'other'}), throwsFormatException);
  });

  test('encryption round-trip; a wrong passphrase cannot open it', () async {
    final salt = SyncCrypto.randomBytes(16);
    final key = await SyncCrypto.deriveKey('correct horse battery', salt, iterations: 1000);
    final envelope =
        await SyncCrypto.seal('{"hello":"world"}', key: key, salt: salt, iterations: 1000);
    expect(jsonEncode(envelope), isNot(contains('world')));
    expect(await SyncCrypto.open(envelope, key), '{"hello":"world"}');

    final wrong = await SyncCrypto.deriveKey(
      'wrong passphrase',
      SyncCrypto.saltOf(envelope),
      iterations: SyncCrypto.iterationsOf(envelope),
    );
    await expectLater(SyncCrypto.open(envelope, wrong), throwsA(anything));
  });

  test('reads periods from a Flo export', () {
    final r = FloImporter.parse(floJson, defaultPeriodLength: 4);
    expect(r.periods.length, 2);
    expect(r.skipped, 1);
    expect(r.periods.first.start, DateTime(2026, 8, 4));
    expect(r.periods.first.end, DateTime(2026, 8, 7));
    expect(r.periods.last.end, DateTime(2026, 9, 5));
    expect(r.shifted(1).periods.last.start, DateTime(2026, 9, 2));
    expect(() => FloImporter.parse('{"foo":1}'), throwsFormatException);
    expect(() => FloImporter.parse('not json'), throwsFormatException);
  });

  test('opens a password-protected Flo zip', () {
    final archive = Archive()..add(ArchiveFile.bytes('export/flo.json', utf8.encode(floJson)));
    final bytes = ZipEncoder(password: 'secret').encode(archive);
    expect(FloImporter.isZip(bytes), isTrue);
    expect(() => FloImporter.extractJson(bytes), throwsA(isA<FloPasswordNeeded>()));
    expect(FloImporter.extractJson(bytes, password: 'secret'), contains('period_start_date'));
  });

  test('imported periods are merged into the store', () async {
    final store = await CycleStore.load();
    final r = FloImporter.parse(floJson);
    expect(store.importPeriods(r.periods), 10);
    expect(store.settings.onboarded, isTrue);
    expect(store.engine.periods.length, 2);
    expect(store.importPeriods(r.periods), 0);
  });
}
