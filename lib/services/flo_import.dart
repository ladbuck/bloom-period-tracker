import 'dart:convert';

import 'package:archive/archive.dart';

import '../logic/cycle_engine.dart';
import '../logic/dates.dart';

/// Thrown when a zip needs a password (or the one given is wrong).
class FloPasswordNeeded implements Exception {
  const FloPasswordNeeded(this.wrongPassword);
  final bool wrongPassword;
}

class FloImportResult {
  const FloImportResult(this.periods, this.skipped);

  /// Sorted oldest first.
  final List<Period> periods;

  /// Entries that couldn't be read.
  final int skipped;

  DateTime get first => periods.first.start;
  DateTime get last => periods.last.start;

  FloImportResult shifted(int days) => FloImportResult(
        [for (final p in periods) Period(addDays(p.start, days), addDays(p.end, days))],
        skipped,
      );
}

/// Reads the data export Flo sends on request (a JSON file, possibly inside
/// a password-protected zip). Periods are in `operationalData.cycles` as
/// `period_start_date` / `period_end_date`.
class FloImporter {
  FloImporter._();

  static bool isZip(List<int> bytes) =>
      bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;

  /// Returns the JSON text from a Flo export file (zip or plain JSON).
  static String extractJson(List<int> bytes, {String? password}) {
    if (!isZip(bytes)) return utf8.decode(bytes, allowMalformed: true);
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: true, password: password);
    } catch (_) {
      throw FloPasswordNeeded(password != null && password.isNotEmpty);
    }
    final jsonFiles = archive.files
        .where((f) => !f.name.endsWith('/') && f.name.toLowerCase().endsWith('.json'))
        .toList();
    if (jsonFiles.isEmpty) {
      throw const FormatException('No JSON file found in the zip.');
    }
    String? fallback;
    for (final f in jsonFiles) {
      List<int> content;
      try {
        content = f.content;
      } catch (_) {
        throw FloPasswordNeeded(password != null && password.isNotEmpty);
      }
      final text = utf8.decode(content, allowMalformed: true);
      if (text.contains('period_start_date')) return text;
      fallback ??= text;
    }
    return fallback!;
  }

  static FloImportResult parse(String jsonText, {int defaultPeriodLength = 5}) {
    final Object? data;
    try {
      data = jsonDecode(jsonText);
    } catch (_) {
      throw const FormatException("This file isn't valid JSON.");
    }
    final cycles = _findCycles(data);
    if (cycles == null || cycles.isEmpty) {
      throw const FormatException('No periods found. Is this a Flo data export?');
    }
    final periods = <Period>[];
    var skipped = 0;
    for (final c in cycles) {
      final start = _date(c['period_start_date']);
      if (start == null) {
        skipped++;
        continue;
      }
      var end = _date(c['period_end_date']);
      if (end == null || end.isBefore(start) || daysBetween(start, end) > 14) {
        end = addDays(start, defaultPeriodLength - 1);
      }
      periods.add(Period(start, end));
    }
    if (periods.isEmpty) {
      throw const FormatException('No readable period dates were found.');
    }
    periods.sort((a, b) => a.start.compareTo(b.start));
    return FloImportResult(periods, skipped);
  }

  /// Finds the list of cycle objects, wherever it sits in the document.
  static List<Map<String, dynamic>>? _findCycles(Object? node) {
    if (node is Map) {
      final op = node['operationalData'];
      if (op is Map && op['cycles'] is List) return _maps(op['cycles'] as List);
      for (final v in node.values) {
        final found = _findCycles(v);
        if (found != null) return found;
      }
    } else if (node is List) {
      if (node.isNotEmpty &&
          node.any((e) => e is Map && e.containsKey('period_start_date'))) {
        return _maps(node);
      }
      for (final v in node) {
        final found = _findCycles(v);
        if (found != null) return found;
      }
    }
    return null;
  }

  static List<Map<String, dynamic>> _maps(List list) => [
        for (final e in list)
          if (e is Map) e.map((k, v) => MapEntry(k.toString(), v)),
      ];

  /// Flo dates may be plain dates, ISO timestamps or epoch numbers.
  static DateTime? _date(Object? v) {
    if (v is String) {
      final s = v.trim();
      if (s.isEmpty) return null;
      if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return tryParseKey(s);
      final parsed = DateTime.tryParse(s);
      if (parsed == null) return null;
      return dateOnly(parsed.isUtc ? parsed.toLocal() : parsed);
    }
    if (v is num) {
      final ms = v > 100000000000 ? v.toInt() : (v * 1000).toInt();
      return dateOnly(DateTime.fromMillisecondsSinceEpoch(ms));
    }
    return null;
  }
}
