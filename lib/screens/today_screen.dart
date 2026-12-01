import 'package:flutter/material.dart';

import '../content/phase_content.dart';
import '../data/cycle_store.dart';
import '../logic/cycle_engine.dart';
import '../logic/dates.dart';
import '../theme.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/common.dart';
import 'edit_period_screen.dart';
import 'log_day_screen.dart';

String phaseShortName(CyclePhase p) {
  switch (p) {
    case CyclePhase.menstrual:
      return 'Period';
    case CyclePhase.follicular:
      return 'Follicular';
    case CyclePhase.fertile:
      return 'Fertile';
    case CyclePhase.ovulation:
      return 'Ovulation';
    case CyclePhase.luteal:
      return 'Luteal';
    case CyclePhase.unknown:
      return '—';
  }
}

void openLogDay(BuildContext context, DateTime day) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => LogDayScreen(date: day)),
  );
}

void openEditPeriod(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => const EditPeriodScreen(),
    ),
  );
}

void logPeriodStart(BuildContext context, DateTime day) {
  final store = StoreScope.read(context);
  final before = {...store.periodDays};
  store.startPeriod(day);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('Period logged from ${fmtShort(day)}. You can edit the dates anytime.'),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => store.setPeriodDays(before),
      ),
    ));
}

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key, required this.onOpenCalendar});

  final VoidCallback onOpenCalendar;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final e = store.engine;
    final t = e.today;
    final info = e.infoFor(t);
    final name = store.settings.name;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Hello 👋' : 'Hi, $name 👋',
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(fmtLong(t), style: const TextStyle(color: BloomColors.muted)),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Calendar',
                  onPressed: onOpenCalendar,
                  icon: const Icon(Icons.calendar_month),
                ),
              ],
            ),
            const SizedBox(height: 20),
            WeekStrip(
              engine: e,
              hasLog: store.hasLog,
              onTapDay: (d) => openLogDay(context, d),
            ),
            const SizedBox(height: 20),
            _StatusCard(store: store),
            const SizedBox(height: 16),
            _TodayLogCard(store: store),
            const SizedBox(height: 16),
            _HeadsUpCard(engine: e),
            Row(
              children: [
                Expanded(
                  child: _FactTile(
                    label: 'Cycle day',
                    value: info.cycleDay?.toString() ?? '—',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _FactTile(
                    label: 'Phase',
                    value: phaseShortName(info.phase),
                    color: phaseContent[info.phase]!.color,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _FactTile(
                    label: 'Pregnancy chance',
                    value: e.hasData ? chanceLabel(info.chance) : '—',
                    color: chanceColor(info.chance),
                  ),
                ),
              ],
            ),
            if (e.hasData) ...[
              const SizedBox(height: 16),
              _UpcomingCard(engine: e),
            ],
            const SizedBox(height: 16),
            _PhaseCard(phase: e.hasData ? info.phase : CyclePhase.unknown),
            const SizedBox(height: 20),
            const Text(
              'Predictions are estimates based on what you log. Bloom is not a '
              'method of contraception and does not replace medical advice.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: BloomColors.muted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.store});

  final CycleStore store;

  @override
  Widget build(BuildContext context) {
    final e = store.engine;
    final t = e.today;
    final info = e.infoFor(t);

    var ringTotal = e.avgCycleLength;
    var ringPeriod = e.avgPeriodLength;
    int? ringCurrent = info.cycleDay;
    int? ringOvulation;
    final start = e.cycleStartFor(t);
    if (start != null) {
      final p = e.periodContaining(start);
      if (p != null) ringPeriod = p.length;
      final ov = e.ovulationForCycle(start);
      if (ov != null) ringOvulation = daysBetween(start, ov) + 1;
      if (ringCurrent != null && ringCurrent > ringTotal) ringTotal = ringCurrent;
    }

    String eyebrow;
    String headline;
    String sub;
    final actions = <Widget>[];

    if (!e.hasData) {
      eyebrow = 'Welcome';
      headline = 'Log your period';
      sub = 'to start getting predictions';
      ringCurrent = null;
      ringOvulation = null;
      ringPeriod = 0;
      actions.add(FilledButton(
        onPressed: () => logPeriodStart(context, t),
        child: const Text('My period started today'),
      ));
      actions.add(TextButton(
        onPressed: () => openEditPeriod(context),
        child: const Text('Add past period dates'),
      ));
    } else if (info.isPeriod) {
      final p = e.periodContaining(t)!;
      eyebrow = 'Period';
      headline = 'Day ${daysBetween(p.start, t) + 1}';
      sub = 'Low chance of pregnancy';
      actions.add(FilledButton(
        onPressed: () => openEditPeriod(context),
        child: const Text('Edit period dates'),
      ));
      if (p.end.isAfter(t)) {
        actions.add(TextButton(
          onPressed: () {
            store.endPeriodOn(t);
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('Period marked as ended today.')));
          },
          child: const Text('My period ended today'),
        ));
      }
    } else {
      if (e.isLate) {
        eyebrow = 'Period late by';
        headline = plural(e.daysLate, 'day');
        sub = 'It was expected ${fmtShort(e.expectedNextStart!)}';
      } else {
        final n = e.daysUntilNextPeriod ?? 0;
        if (n == 0) {
          eyebrow = 'Period expected';
          headline = 'Today';
        } else {
          eyebrow = 'Period in';
          headline = plural(n, 'day');
        }
        final detected = e.currentOvulation;
        if (detected != null && detected.reliable && !t.isBefore(detected.date)) {
          sub = 'Ovulation detected ${fmtShort(detected.date)} from your ${ovulationSourceLabel(detected.source)}';
        } else if (info.isOvulation) {
          sub = 'Ovulation day · high chance of pregnancy';
        } else if (info.isFertile) {
          sub = 'Fertile window · ${chanceLabel(info.chance).toLowerCase()} chance of pregnancy';
        } else {
          sub = 'Low chance of pregnancy';
        }
      }
      actions.add(FilledButton(
        onPressed: () => logPeriodStart(context, t),
        child: const Text('Log period'),
      ));
      actions.add(TextButton(
        onPressed: () => openEditPeriod(context),
        child: const Text('Edit period dates'),
      ));
    }

    final accent = info.isPeriod || (!e.hasData)
        ? BloomColors.rose
        : (info.isFertile ? BloomColors.tealDeep : BloomColors.roseDeep);

    return BloomCard(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: Column(
        children: [
          CycleRing(
            totalDays: ringTotal,
            currentDay: ringCurrent,
            periodDays: ringPeriod,
            ovulationDay: ringOvulation,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  eyebrow,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: BloomColors.muted,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    headline,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      color: accent,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  sub,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: BloomColors.plum, height: 1.3),
                ),
              ],
            ),
          ),
          if (e.hasData && e.nextStartEarliest != null && !info.isPeriod) ...[
            const SizedBox(height: 12),
            _RangeLine(engine: e),
          ],
          const SizedBox(height: 16),
          for (final a in actions)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SizedBox(width: double.infinity, child: a),
            ),
        ],
      ),
    );
  }
}

class _TodayLogCard extends StatelessWidget {
  const _TodayLogCard({required this.store});

  final CycleStore store;

  @override
  Widget build(BuildContext context) {
    final t = store.engine.today;
    final log = store.logFor(t);
    final items = log.summary();
    return BloomCard(
      onTap: () => openLogDay(context, t),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            "Today's log",
            trailing: Icon(
              items.isEmpty ? Icons.add_circle : Icons.edit,
              color: BloomColors.rose,
            ),
          ),
          if (items.isEmpty)
            const Text(
              'How are you feeling? Log symptoms, mood and more to discover your patterns.',
              style: TextStyle(color: BloomColors.muted, height: 1.4),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in items.take(8)) InfoPill(emoji: o.emoji, label: o.label),
                if (items.length > 8) InfoPill(emoji: '➕', label: '${items.length - 8} more'),
              ],
            ),
        ],
      ),
    );
  }
}

class _FactTile extends StatelessWidget {
  const _FactTile({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return BloomCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: BloomColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: color ?? BloomColors.plum,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({required this.engine});

  final CycleEngine engine;

  @override
  Widget build(BuildContext context) {
    final nextStart = engine.predictedStarts.isEmpty ? null : engine.predictedStarts.first;
    final windows = engine.upcomingWindows;
    final next = windows.isEmpty ? null : windows.first;

    Widget row(String emoji, String label, String value, Color color) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text(emoji),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
              Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
            ],
          ),
        );

    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Coming up'),
          if (nextStart != null)
            row('🩸', 'Next period', fmtShort(nextStart), BloomColors.roseDeep),
          if (next != null)
            row('🌼', 'Fertile window', '${fmtShort(next.start)} – ${fmtShort(next.end)}',
                BloomColors.tealDeep),
          if (next != null)
            row(next.source == null ? '🥚' : '✅', next.source == null ? 'Ovulation (likely)' : 'Ovulation (detected)',
                fmtShort(next.ovulation), BloomColors.tealDeep),
          row('🔁', 'Average cycle', plural(engine.avgCycleLength, 'day'), BloomColors.plum),
          row('🌙', engine.lutealSamples > 0 ? 'Luteal phase (learned)' : 'Luteal phase',
              plural(engine.lutealLength, 'day'), BloomColors.plum),
        ],
      ),
    );
  }
}

class _PhaseCard extends StatelessWidget {
  const _PhaseCard({required this.phase});

  final CyclePhase phase;

  @override
  Widget build(BuildContext context) {
    final c = phaseContent[phase]!;
    return BloomCard(
      color: Color.alphaBlend(c.color.withValues(alpha: 0.07), Colors.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.color.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Text(c.emoji, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'YOUR PHASE',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: BloomColors.muted,
                      ),
                    ),
                    Text(
                      c.name,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: c.color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(c.summary, style: const TextStyle(height: 1.45)),
          const SizedBox(height: 10),
          for (final tip in c.tips)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7, right: 10),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: c.color, shape: BoxShape.circle),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tip,
                      style: const TextStyle(color: BloomColors.plum, height: 1.4),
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


String confidenceLabel(PredictionConfidence c) {
  switch (c) {
    case PredictionConfidence.low:
      return 'Low';
    case PredictionConfidence.medium:
      return 'Medium';
    case PredictionConfidence.high:
      return 'High';
  }
}

class _RangeLine extends StatelessWidget {
  const _RangeLine({required this.engine});

  final CycleEngine engine;

  @override
  Widget build(BuildContext context) {
    final from = engine.nextStartEarliest!;
    final to = engine.nextStartLatest!;
    final n = engine.usedCycleLengths.length;
    final basis = engine.currentOvulation?.reliable == true
        ? 'from your detected ovulation'
        : (n == 0 ? 'from your settings' : 'from ${plural(n, 'cycle')}');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: BloomColors.blush,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            engine.isLate
                ? 'Expected ${fmtShort(engine.expectedNextStart!)}'
                : 'Likely ${fmtShort(from)} – ${fmtShort(to)}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            '${confidenceLabel(engine.confidence)} confidence · $basis',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: BloomColors.muted),
          ),
        ],
      ),
    );
  }
}

/// Symptoms Bloom has learned to expect soon.
class _HeadsUpCard extends StatelessWidget {
  const _HeadsUpCard({required this.engine});

  final CycleEngine engine;

  @override
  Widget build(BuildContext context) {
    final t = engine.today;
    final soon = engine
        .symptomPatterns()
        .where((p) => !p.nextDate.isBefore(t) && daysBetween(t, p.nextDate) <= 10)
        .take(4)
        .toList();
    if (soon.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: BloomCard(
        color: const Color(0xFFFFFBF3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('🔮 Heads-up'),
            for (final p in soon)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.option.emoji, style: const TextStyle(fontSize: 18)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: '${p.option.label} ',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(
                            text: sameDay(p.nextDate, t)
                                ? 'likely today'
                                : 'likely around ${fmtShort(p.nextDate)}',
                          ),
                          TextSpan(
                            text: '\n${p.hits} of your last ${p.cycles} cycles',
                            style: const TextStyle(fontSize: 12, color: BloomColors.muted),
                          ),
                        ]),
                        style: const TextStyle(height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
