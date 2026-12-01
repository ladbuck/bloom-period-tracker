import 'package:flutter/material.dart';

import '../content/phase_content.dart';
import '../data/cycle_store.dart';
import '../logic/cycle_engine.dart';
import '../logic/dates.dart';
import '../theme.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/common.dart';
import 'today_screen.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    final t = todayDate();
    _month = DateTime(t.year, t.month);
    _selected = t;
  }

  int _monthIndex(DateTime m) => m.year * 12 + m.month;

  void _shift(int delta) {
    final t = todayDate();
    final next = DateTime(_month.year, _month.month + delta);
    final diff = _monthIndex(next) - _monthIndex(DateTime(t.year, t.month));
    if (diff > 12 || diff < -60) return;
    setState(() => _month = next);
  }

  void _goToday() {
    final t = todayDate();
    setState(() {
      _month = DateTime(t.year, t.month);
      _selected = t;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final e = store.engine;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          TextButton(onPressed: _goToday, child: const Text('Today')),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'edit-period',
        backgroundColor: BloomColors.rose,
        foregroundColor: Colors.white,
        onPressed: () => openEditPeriod(context),
        icon: const Icon(Icons.edit_calendar),
        label: const Text('Edit period'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
        children: [
          BloomCard(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      onPressed: () => _shift(-1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          fmtMonth(_month),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      onPressed: () => _shift(1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                GestureDetector(
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v < -200) {
                      _shift(1);
                    } else if (v > 200) {
                      _shift(-1);
                    }
                  },
                  child: MonthGrid(
                    month: _month,
                    dayBuilder: (context, day) => CalendarDayCell(
                      info: e.infoFor(day),
                      selected: sameDay(day, _selected),
                      hasLog: store.hasLog(day),
                      onTap: () => setState(() => _selected = day),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: CalendarLegend(),
          ),
          const SizedBox(height: 16),
          _DayDetail(store: store, day: _selected),
        ],
      ),
    );
  }
}

class _DayDetail extends StatelessWidget {
  const _DayDetail({required this.store, required this.day});

  final CycleStore store;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final e = store.engine;
    final info = e.infoFor(day);
    final items = store.logFor(day).summary();

    String status;
    Color statusColor = BloomColors.plum;
    if (info.isPeriod) {
      final p = e.periodContaining(day);
      status = p == null ? 'Period' : 'Period · day ${daysBetween(p.start, day) + 1}';
      statusColor = BloomColors.roseDeep;
    } else if (info.isPredictedPeriod) {
      status = 'Predicted period';
      statusColor = BloomColors.roseDeep;
    } else if (info.isOvulation && info.ovulationSource != null) {
      status = 'Ovulation detected from your ${ovulationSourceLabel(info.ovulationSource!)}';
      statusColor = BloomColors.tealDeep;
    } else if (info.isOvulation) {
      status = 'Ovulation (most likely day) · high chance of pregnancy';
      statusColor = BloomColors.tealDeep;
    } else if (info.isFertile) {
      status = 'Fertile window · ${chanceLabel(info.chance).toLowerCase()} chance of pregnancy';
      statusColor = BloomColors.tealDeep;
    } else if (info.cycleDay != null) {
      status = 'Low chance of pregnancy';
    } else {
      status = 'No cycle data yet';
    }

    return BloomCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            fmtLong(day),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            status,
            style: TextStyle(fontWeight: FontWeight.w600, color: statusColor),
          ),
          if (info.cycleDay != null) ...[
            const SizedBox(height: 2),
            Text(
              'Cycle day ${info.cycleDay}',
              style: const TextStyle(color: BloomColors.muted),
            ),
          ],
          if (items.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in items) InfoPill(emoji: o.emoji, label: o.label),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (info.isFuture)
            const Text(
              'Predictions update automatically as you log your periods.',
              style: TextStyle(color: BloomColors.muted, fontSize: 13),
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => openLogDay(context, day),
                    icon: Icon(items.isEmpty ? Icons.add : Icons.edit, size: 18),
                    label: Text(items.isEmpty ? 'Log symptoms' : 'Edit log'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextButton(
                    onPressed: () => store.setPeriodDay(day, !info.isPeriod),
                    child: Text(info.isPeriod ? 'Remove period day' : 'Mark as period'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
