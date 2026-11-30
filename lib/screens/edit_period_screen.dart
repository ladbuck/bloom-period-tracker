import 'package:flutter/material.dart';

import '../logic/dates.dart';
import '../theme.dart';
import '../widgets/calendar_widgets.dart';
import '../widgets/common.dart';

/// Flo-style period editor: scroll through months and tick period days.
class EditPeriodScreen extends StatefulWidget {
  const EditPeriodScreen({super.key});

  @override
  State<EditPeriodScreen> createState() => _EditPeriodScreenState();
}

class _EditPeriodScreenState extends State<EditPeriodScreen> {
  static const _monthsBack = 24;

  final Set<DateTime> _days = {};
  int _fill = 5;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    final store = StoreScope.read(context);
    _days.addAll(store.periodDays);
    _fill = store.engine.avgPeriodLength;
    _loaded = true;
  }

  void _toggle(DateTime day) {
    final t = todayDate();
    setState(() {
      if (_days.contains(day)) {
        _days.remove(day);
        return;
      }
      if (day.isAfter(t)) return;
      final startsNewPeriod = !_days.contains(addDays(day, -1)) &&
          !_days.contains(addDays(day, -2)) &&
          !_days.contains(addDays(day, 1));
      if (startsNewPeriod) {
        for (var i = 0; i < _fill; i++) {
          final d = addDays(day, i);
          if (i > 0 && (_days.contains(d) || _days.contains(addDays(d, 1)))) break;
          _days.add(d);
        }
      } else {
        _days.add(day);
      }
    });
  }

  void _save() {
    StoreScope.read(context).setPeriodDays(_days);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = todayDate();
    final endOfMonth = DateTime(t.year, t.month + 1, 0);
    final showNextMonth = _days.any((d) => d.isAfter(endOfMonth));
    final offset = showNextMonth ? 1 : 0;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Edit period'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
              onPressed: _save,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: BloomColors.roseSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'Tap days to mark or unmark your period. Tapping a new start day '
              'fills in your usual ${plural(_fill, 'day')}.',
              style: const TextStyle(color: BloomColors.plum, height: 1.35),
            ),
          ),
          Expanded(
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: _monthsBack + 1 + offset,
              itemBuilder: (context, i) {
                final month = DateTime(t.year, t.month - i + offset, 1);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: BloomCard(
                    padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
                    child: Column(
                      children: [
                        Text(
                          fmtMonth(month),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        MonthGrid(
                          month: month,
                          cellHeight: 62,
                          dayBuilder: (context, day) => _cell(day, t),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(DateTime day, DateTime today) {
    final marked = _days.contains(day);
    final future = day.isAfter(today);
    final isToday = sameDay(day, today);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: (future && !marked) ? null : () => _toggle(day),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 18,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                isToday ? 'Today' : '${day.day}',
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: isToday ? 11 : 13,
                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                  color: future ? BloomColors.muted : BloomColors.plum,
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: marked ? BloomColors.rose : Colors.transparent,
              border: marked
                  ? null
                  : Border.all(
                      color: future ? BloomColors.line : const Color(0xFFD9C3CD),
                      width: 1.5,
                    ),
            ),
            child: marked ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
          ),
        ],
      ),
    );
  }
}
