import 'package:flutter/material.dart';

/// One selectable thing the user can log (a symptom, a mood, ...).
class LogOption {
  const LogOption(this.id, this.label, this.emoji);

  final String id;
  final String label;
  final String emoji;
}

/// A group of options shown together on the log screen.
class LogCategory {
  const LogCategory({
    required this.id,
    required this.title,
    required this.color,
    required this.options,
    this.singleChoice = false,
    this.exclusiveIds = const {},
  });

  final String id;
  final String title;
  final Color color;
  final List<LogOption> options;

  /// Only one option may be selected.
  final bool singleChoice;

  /// Options that clear every other option when chosen (e.g. "Everything is fine").
  final Set<String> exclusiveIds;

  LogOption? byId(String id) {
    for (final o in options) {
      if (o.id == id) return o;
    }
    return null;
  }
}

class LogCatalog {
  LogCatalog._();

  static const flow = LogCategory(
    id: 'flow',
    title: 'Menstrual flow',
    color: Color(0xFFE84A76),
    singleChoice: true,
    options: [
      LogOption('spotting', 'Spotting', '🔸'),
      LogOption('light', 'Light', '💧'),
      LogOption('medium', 'Medium', '💧💧'),
      LogOption('heavy', 'Heavy', '💧💧💧'),
    ],
  );

  static const lh = LogCategory(
    id: 'lh',
    title: 'Ovulation test (LH)',
    color: Color(0xFF12808C),
    singleChoice: true,
    options: [
      LogOption('negative', 'Negative', '➖'),
      LogOption('positive', 'Positive', '➕'),
    ],
  );

  static const symptoms = LogCategory(
    id: 'symptoms',
    title: 'Symptoms',
    color: Color(0xFF8E7CF0),
    exclusiveIds: {'fine'},
    options: [
      LogOption('fine', 'Everything is fine', '👌'),
      LogOption('cramps', 'Cramps', '⚡'),
      LogOption('tender_breasts', 'Tender breasts', '🫶'),
      LogOption('headache', 'Headache', '🤕'),
      LogOption('acne', 'Acne', '🔴'),
      LogOption('backache', 'Backache', '🦴'),
      LogOption('fatigue', 'Fatigue', '😴'),
      LogOption('bloating', 'Bloating', '🎈'),
      LogOption('cravings', 'Cravings', '🍫'),
      LogOption('insomnia', 'Insomnia', '🌙'),
      LogOption('nausea', 'Nausea', '🤢'),
      LogOption('abdominal_pain', 'Abdominal pain', '💢'),
      LogOption('diarrhea', 'Diarrhea', '🚽'),
      LogOption('constipation', 'Constipation', '🧱'),
      LogOption('dizziness', 'Dizziness', '💫'),
    ],
  );

  static const moods = LogCategory(
    id: 'moods',
    title: 'Mood',
    color: Color(0xFFF2A23A),
    options: [
      LogOption('calm', 'Calm', '😌'),
      LogOption('happy', 'Happy', '😊'),
      LogOption('energetic', 'Energetic', '⚡'),
      LogOption('playful', 'Playful', '😜'),
      LogOption('mood_swings', 'Mood swings', '🎢'),
      LogOption('irritated', 'Irritated', '😠'),
      LogOption('sad', 'Sad', '😢'),
      LogOption('anxious', 'Anxious', '😰'),
      LogOption('low', 'Feeling low', '😞'),
      LogOption('guilty', 'Feeling guilty', '😔'),
      LogOption('apathetic', 'Apathetic', '😶'),
      LogOption('confused', 'Confused', '😕'),
      LogOption('self_critical', 'Self-critical', '😤'),
    ],
  );

  static const sex = LogCategory(
    id: 'sex',
    title: 'Sex and sex drive',
    color: Color(0xFFD0457E),
    exclusiveIds: {'none'},
    options: [
      LogOption('none', "Didn't have sex", '🚫'),
      LogOption('protected', 'Protected sex', '🛡️'),
      LogOption('unprotected', 'Unprotected sex', '❤️'),
      LogOption('high_drive', 'High sex drive', '🔥'),
      LogOption('low_drive', 'Low sex drive', '🧊'),
      LogOption('masturbation', 'Masturbation', '✨'),
    ],
  );

  static const discharge = LogCategory(
    id: 'discharge',
    title: 'Vaginal discharge',
    color: Color(0xFF2BB3C0),
    exclusiveIds: {'none'},
    options: [
      LogOption('none', 'No discharge', '⭕'),
      LogOption('creamy', 'Creamy', '🥛'),
      LogOption('watery', 'Watery', '💦'),
      LogOption('sticky', 'Sticky', '🍯'),
      LogOption('egg_white', 'Egg white', '🥚'),
      LogOption('spotting', 'Spotting', '🟤'),
      LogOption('unusual', 'Unusual', '⚠️'),
      LogOption('clumpy', 'Clumpy white', '☁️'),
    ],
  );

  static const List<LogCategory> multi = [symptoms, moods, sex, discharge];
}

/// Everything logged for one day.
class DayLog {
  DayLog({
    this.flow,
    this.lh,
    Set<String>? symptoms,
    Set<String>? moods,
    Set<String>? sex,
    Set<String>? discharge,
    this.temperature,
    this.weight,
    this.water = 0,
    this.note = '',
  })  : symptoms = symptoms ?? <String>{},
        moods = moods ?? <String>{},
        sex = sex ?? <String>{},
        discharge = discharge ?? <String>{};

  String? flow;

  /// Ovulation (LH) test result: 'negative' or 'positive'.
  String? lh;
  Set<String> symptoms;
  Set<String> moods;
  Set<String> sex;
  Set<String> discharge;

  /// Basal body temperature in °C.
  double? temperature;

  /// Weight in kg.
  double? weight;

  /// Glasses of water.
  int water;
  String note;

  static const heavyFlows = {'light', 'medium', 'heavy'};

  bool get isEmpty =>
      flow == null &&
      lh == null &&
      symptoms.isEmpty &&
      moods.isEmpty &&
      sex.isEmpty &&
      discharge.isEmpty &&
      temperature == null &&
      weight == null &&
      water == 0 &&
      note.trim().isEmpty;

  Set<String> selectionFor(String categoryId) {
    switch (categoryId) {
      case 'symptoms':
        return symptoms;
      case 'moods':
        return moods;
      case 'sex':
        return sex;
      case 'discharge':
        return discharge;
      case 'flow':
        return {if (flow != null) flow!};
      case 'lh':
        return {if (lh != null) lh!};
    }
    return <String>{};
  }

  /// Toggle an option, honouring single-choice and exclusive options.
  void toggle(LogCategory category, String id) {
    if (category.id == 'flow') {
      flow = flow == id ? null : id;
      return;
    }
    if (category.id == 'lh') {
      lh = lh == id ? null : id;
      return;
    }
    final set = selectionFor(category.id);
    if (set.contains(id)) {
      set.remove(id);
      return;
    }
    if (category.exclusiveIds.contains(id)) {
      set.clear();
    } else {
      set.removeAll(category.exclusiveIds);
    }
    set.add(id);
  }

  /// Emoji + label pairs for a compact summary.
  List<LogOption> summary() {
    final out = <LogOption>[];
    if (flow != null) {
      final o = LogCatalog.flow.byId(flow!);
      if (o != null) out.add(LogOption(o.id, '${o.label} flow', '🩸'));
    }
    if (lh != null) {
      out.add(LogOption('lh', 'LH test ${lh == 'positive' ? 'positive' : 'negative'}', '🧪'));
    }
    for (final c in LogCatalog.multi) {
      for (final id in selectionFor(c.id)) {
        final o = c.byId(id);
        if (o != null) out.add(o);
      }
    }
    if (temperature != null) {
      out.add(LogOption('bbt', '${temperature!.toStringAsFixed(2)} °C', '🌡️'));
    }
    if (weight != null) {
      out.add(LogOption('weight', '${_trim(weight!)} kg', '⚖️'));
    }
    if (water > 0) out.add(LogOption('water', '$water glasses', '🥤'));
    if (note.trim().isNotEmpty) out.add(const LogOption('note', 'Note', '📝'));
    return out;
  }

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  DayLog copy() => DayLog(
        flow: flow,
        lh: lh,
        symptoms: {...symptoms},
        moods: {...moods},
        sex: {...sex},
        discharge: {...discharge},
        temperature: temperature,
        weight: weight,
        water: water,
        note: note,
      );

  Map<String, dynamic> toJson() => {
        if (flow != null) 'flow': flow,
        if (lh != null) 'lh': lh,
        if (symptoms.isNotEmpty) 'symptoms': symptoms.toList(),
        if (moods.isNotEmpty) 'moods': moods.toList(),
        if (sex.isNotEmpty) 'sex': sex.toList(),
        if (discharge.isNotEmpty) 'discharge': discharge.toList(),
        if (temperature != null) 'temperature': temperature,
        if (weight != null) 'weight': weight,
        if (water > 0) 'water': water,
        if (note.trim().isNotEmpty) 'note': note,
      };

  static Set<String> _strings(Object? v) =>
      v is List ? v.whereType<String>().toSet() : <String>{};

  static double? _double(Object? v) => v is num ? v.toDouble() : null;

  factory DayLog.fromJson(Map<String, dynamic> j) => DayLog(
        flow: j['flow'] is String ? j['flow'] as String : null,
        lh: j['lh'] is String ? j['lh'] as String : null,
        symptoms: _strings(j['symptoms']),
        moods: _strings(j['moods']),
        sex: _strings(j['sex']),
        discharge: _strings(j['discharge']),
        temperature: _double(j['temperature']),
        weight: _double(j['weight']),
        water: j['water'] is int ? j['water'] as int : 0,
        note: j['note'] is String ? j['note'] as String : '',
      );
}
