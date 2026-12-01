import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/day_log.dart';
import '../logic/cycle_engine.dart';
import '../logic/dates.dart';
import '../theme.dart';
import '../widgets/common.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final e = store.engine;
    final history = e.history();
    final hasCycles = e.usableCycleLengths.isNotEmpty;
    final hasPeriods = e.hasData;

    final since = addDays(e.today, -90);
    final symptomCounts = <String, int>{};
    final moodCounts = <String, int>{};
    final temps = <MapEntry<DateTime, double>>[];
    final weights = <MapEntry<DateTime, double>>[];
    store.logs.forEach((key, log) {
      final d = tryParseKey(key);
      if (d == null || d.isBefore(since) || d.isAfter(e.today)) return;
      for (final s in log.symptoms) {
        if (s == 'fine') continue;
        symptomCounts[s] = (symptomCounts[s] ?? 0) + 1;
      }
      for (final m in log.moods) {
        moodCounts[m] = (moodCounts[m] ?? 0) + 1;
      }
      if (log.temperature != null) temps.add(MapEntry(d, log.temperature!));
      if (log.weight != null) weights.add(MapEntry(d, log.weight!));
    });
    temps.sort((a, b) => a.key.compareTo(b.key));
    weights.sort((a, b) => a.key.compareTo(b.key));

    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  title: 'Average cycle',
                  value: e.avgCycleLength,
                  note: hasCycles ? null : 'From your settings',
                  typical: e.avgCycleLength >= 21 && e.avgCycleLength <= 35,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  title: 'Average period',
                  value: e.avgPeriodLength,
                  note: hasPeriods ? null : 'From your settings',
                  typical: e.avgPeriodLength >= 2 && e.avgPeriodLength <= 7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _RegularityCard(
            variation: e.cycleVariation,
            cycles: e.usableCycleLengths.length,
          ),
          const SizedBox(height: 14),
          _LearningCard(engine: e),
          const SizedBox(height: 14),
          _HistoryCard(history: history, average: e.avgCycleLength),
          const SizedBox(height: 14),
          _PatternsCard(patterns: e.symptomPatterns()),
          const SizedBox(height: 14),
          _FrequencyCard(
            title: 'Top symptoms',
            category: LogCatalog.symptoms,
            counts: symptomCounts,
          ),
          const SizedBox(height: 14),
          _FrequencyCard(
            title: 'Top moods',
            category: LogCatalog.moods,
            counts: moodCounts,
          ),
          if (temps.length >= 2) ...[
            const SizedBox(height: 14),
            _LineChartCard(
              title: 'Basal body temperature',
              points: temps,
              unit: '°C',
              decimals: 2,
              color: BloomColors.teal,
            ),
          ],
          if (weights.length >= 2) ...[
            const SizedBox(height: 14),
            _LineChartCard(
              title: 'Weight',
              points: weights,
              unit: 'kg',
              decimals: 1,
              color: BloomColors.lavender,
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.title,
    required this.value,
    required this.typical,
    this.note,
  });

  final String title;
  final int value;
  final bool typical;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final Color badgeColor;
    final String badge;
    if (note != null) {
      badgeColor = BloomColors.muted;
      badge = note!;
    } else if (typical) {
      badgeColor = BloomColors.tealDeep;
      badge = 'Typical range';
    } else {
      badgeColor = BloomColors.amber;
      badge = 'Outside typical range';
    }
    return BloomCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: BloomColors.muted, fontSize: 13)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$value',
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 4),
              Text(value == 1 ? 'day' : 'days', style: const TextStyle(color: BloomColors.muted)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            badge,
            maxLines: 2,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: badgeColor),
          ),
        ],
      ),
    );
  }
}

class _RegularityCard extends StatelessWidget {
  const _RegularityCard({required this.variation, required this.cycles});

  final int? variation;
  final int cycles;

  @override
  Widget build(BuildContext context) {
    final v = variation;
    final regular = v != null && v <= 7;
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Cycle regularity'),
          if (v == null)
            const Text(
              'Log at least 3 periods to see how regular your cycle is.',
              style: TextStyle(color: BloomColors.muted, height: 1.4),
            )
          else ...[
            Text(
              regular ? 'Regular' : 'Irregular',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: regular ? BloomColors.tealDeep : BloomColors.amber,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Your last ${plural(math.min(cycles, CycleEngine.historyWindow), 'cycle')} '
              'varied by ${plural(v, 'day')}.',
              style: const TextStyle(height: 1.4),
            ),
          ],
          const SizedBox(height: 10),
          const Text(
            'Cycles that vary by up to 7–9 days are generally considered regular. '
            'If your cycles are often shorter than 21 or longer than 35 days, '
            'or periods last more than 7 days, consider talking to a doctor.',
            style: TextStyle(color: BloomColors.muted, fontSize: 12.5, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.history, required this.average});

  final List<CycleRecord> history;
  final int average;

  @override
  Widget build(BuildContext context) {
    final maxLen = history.fold<int>(average, (m, c) => math.max(m, c.length));
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Cycle history'),
          if (history.isEmpty)
            const Text(
              'Your cycles will appear here once you log a period.',
              style: TextStyle(color: BloomColors.muted),
            )
          else ...[
            for (final c in history) _row(c, maxLen),
            const SizedBox(height: 4),
            const Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LegendDot(color: BloomColors.rose),
                    SizedBox(width: 6),
                    Text('Period', style: TextStyle(fontSize: 12, color: BloomColors.muted)),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LegendDot(color: BloomColors.teal),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text('Ovulation (dark = detected)',
                          style: TextStyle(fontSize: 12, color: BloomColors.muted)),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(CycleRecord c, int maxLen) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  c.isCurrent
                      ? 'Current cycle · started ${fmtShort(c.start)}'
                      : '${fmtShort(c.start)} – ${fmtShort(c.end)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                c.isCurrent ? 'Day ${c.length}' : plural(c.length, 'day'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, constraints) {
            final w = constraints.maxWidth;
            final frac = math.max(0.06, math.min(1.0, c.length / maxLen));
            final total = w * frac;
            final periodW = total * math.min(c.periodLength, c.length) / c.length;
            final ov = c.ovulationDay;
            return SizedBox(
              height: 14,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    top: 1,
                    child: Container(
                      width: total,
                      height: 12,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3E6EC),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 1,
                    child: Container(
                      width: periodW,
                      height: 12,
                      decoration: BoxDecoration(
                        color: BloomColors.rose,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  if (ov != null && ov >= 1 && ov <= c.length)
                    Positioned(
                      left: total * (ov - 0.5) / c.length - 7,
                      top: 0,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: c.ovulationSource != null ? BloomColors.tealDeep : BloomColors.teal,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

class _FrequencyCard extends StatelessWidget {
  const _FrequencyCard({
    required this.title,
    required this.category,
    required this.counts,
  });

  final String title;
  final LogCategory category;
  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    final entries = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.take(6).toList();
    final max = top.isEmpty ? 1 : top.first.value;
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title,
            trailing: const Text(
              'Last 90 days',
              style: TextStyle(fontSize: 12, color: BloomColors.muted),
            ),
          ),
          if (top.isEmpty)
            const Text(
              'Nothing logged yet. Log how you feel each day to see your patterns.',
              style: TextStyle(color: BloomColors.muted, height: 1.4),
            )
          else
            for (final entry in top)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(category.byId(entry.key)?.emoji ?? '•',
                          style: const TextStyle(fontSize: 18)),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        category.byId(entry.key)?.label ?? entry.key,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(
                      flex: 6,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: entry.value / max,
                          minHeight: 10,
                          color: category.color,
                          backgroundColor: category.color.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${entry.value}×',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _LineChartCard extends StatelessWidget {
  const _LineChartCard({
    required this.title,
    required this.points,
    required this.unit,
    required this.decimals,
    required this.color,
  });

  final String title;
  final List<MapEntry<DateTime, double>> points;
  final String unit;
  final int decimals;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final values = points.map((p) => p.value).toList();
    final lo = values.reduce(math.min);
    final hi = values.reduce(math.max);
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            title,
            trailing: Text(
              '${points.last.value.toStringAsFixed(decimals)} $unit',
              style: TextStyle(fontWeight: FontWeight.w800, color: color),
            ),
          ),
          SizedBox(
            height: 140,
            width: double.infinity,
            child: CustomPaint(
              painter: _LinePainter(points: points, color: color),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(fmtShort(points.first.key),
                  style: const TextStyle(fontSize: 12, color: BloomColors.muted)),
              Expanded(
                child: Text(
                  '${lo.toStringAsFixed(decimals)}–${hi.toStringAsFixed(decimals)} $unit',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: BloomColors.muted),
                ),
              ),
              Text(fmtShort(points.last.key),
                  style: const TextStyle(fontSize: 12, color: BloomColors.muted)),
            ],
          ),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.points, required this.color});

  final List<MapEntry<DateTime, double>> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final first = points.first.key;
    final spanDays = math.max(1, daysBetween(first, points.last.key));
    final values = points.map((p) => p.value).toList();
    var lo = values.reduce(math.min);
    var hi = values.reduce(math.max);
    if (hi - lo < 0.001) {
      lo -= 0.5;
      hi += 0.5;
    }
    final pad = (hi - lo) * 0.15;
    lo -= pad;
    hi += pad;

    final grid = Paint()
      ..color = BloomColors.line
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    Offset pos(MapEntry<DateTime, double> p) => Offset(
          size.width * daysBetween(first, p.key) / spanDays,
          size.height * (1 - (p.value - lo) / (hi - lo)),
        );

    final path = Path()..moveTo(pos(points.first).dx, pos(points.first).dy);
    for (final p in points.skip(1)) {
      final o = pos(p);
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    for (final p in points) {
      canvas.drawCircle(pos(p), 3.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}


/// What Bloom has learned and how accurate it is for this user.
class _LearningCard extends StatelessWidget {
  const _LearningCard({required this.engine});

  final CycleEngine engine;

  @override
  Widget build(BuildContext context) {
    final b = engine.backtest();
    final detected = engine.detectedOvulations.values.where((o) => o.reliable).length;
    Widget row(String emoji, String label, String value, {String? note}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 28, child: Text(emoji, style: const TextStyle(fontSize: 18))),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (note != null)
                      Text(note,
                          style: const TextStyle(fontSize: 12, color: BloomColors.muted, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        );
    final confidence = switch (engine.confidence) {
      PredictionConfidence.low => 'Low',
      PredictionConfidence.medium => 'Medium',
      PredictionConfidence.high => 'High',
    };
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('What Bloom has learned'),
          row('🎯', 'Prediction confidence', confidence,
              note: 'Based on ${plural(engine.usedCycleLengths.length, 'cycle')}'
                  '${engine.cycleSd > 0 ? ', usually ±${engine.cycleSd.toStringAsFixed(1)} days' : ''}.'),
          if (b != null)
            row('📏', 'Accuracy on your history', '${(b.within2Days * 100).round()}%',
                note: 'Of your last ${b.cycles} periods, this share would have been predicted '
                    'within 2 days (average error ${b.meanAbsError.toStringAsFixed(1)} days).'),
          row('🌙', 'Luteal phase', plural(engine.lutealLength, 'day'),
              note: engine.lutealSamples > 0
                  ? 'Learned from ${plural(engine.lutealSamples, 'detected ovulation')}.'
                  : 'Default. Log morning temperature or LH tests so Bloom can learn yours.'),
          row('🥚', 'Ovulations detected', '$detected',
              note: 'From temperature rises and positive LH tests.'),
        ],
      ),
    );
  }
}

/// Symptoms and moods that recur at the same point of the cycle.
class _PatternsCard extends StatelessWidget {
  const _PatternsCard({required this.patterns});

  final List<SymptomPattern> patterns;

  @override
  Widget build(BuildContext context) {
    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Your patterns'),
          if (patterns.isEmpty)
            const Text(
              'Keep logging symptoms and moods around your period. After a few cycles '
              'Bloom will spot what tends to come back, and warn you ahead of time.',
              style: TextStyle(color: BloomColors.muted, height: 1.4),
            )
          else
            for (final p in patterns.take(8))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 28, child: Text(p.option.emoji, style: const TextStyle(fontSize: 18))),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.option.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            'Usually ${p.timingLabel} · ${p.hits} of ${p.cycles} cycles',
                            style: const TextStyle(fontSize: 12, color: BloomColors.muted),
                          ),
                        ],
                      ),
                    ),
                    Text(fmtShort(p.nextDate),
                        style: TextStyle(fontWeight: FontWeight.w700, color: p.category.color)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
