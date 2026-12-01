import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../logic/cycle_engine.dart';
import '../logic/dates.dart';
import '../theme.dart';

const _weekdayLetters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

/// A Sunday-first month grid. Cells are square unless [cellHeight] is set.
class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.month,
    required this.dayBuilder,
    this.showWeekdays = true,
    this.cellHeight,
  });

  final DateTime month;
  final Widget Function(BuildContext context, DateTime day) dayBuilder;
  final bool showWeekdays;
  final double? cellHeight;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = first.weekday % 7;
    final total = ((leading + daysInMonth + 6) ~/ 7) * 7;

    final rows = <Widget>[];
    if (showWeekdays) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            for (final l in _weekdayLetters)
              Expanded(
                child: Center(
                  child: Text(
                    l,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: BloomColors.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ));
    }
    for (var r = 0; r < total ~/ 7; r++) {
      rows.add(Row(
        children: [
          for (var c = 0; c < 7; c++)
            Expanded(child: _cell(context, r * 7 + c - leading + 1, daysInMonth)),
        ],
      ));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }

  Widget _cell(BuildContext context, int dayNum, int daysInMonth) {
    final child = (dayNum < 1 || dayNum > daysInMonth)
        ? const SizedBox.shrink()
        : dayBuilder(context, DateTime(month.year, month.month, dayNum));
    if (cellHeight != null) return SizedBox(height: cellHeight, child: child);
    return AspectRatio(aspectRatio: 1, child: child);
  }
}

/// Visual style of one calendar day, Flo-style:
/// solid rose = logged period, dashed rose = predicted period,
/// teal = fertile window, teal ring = ovulation.
class CalendarDayCell extends StatelessWidget {
  const CalendarDayCell({
    super.key,
    required this.info,
    this.selected = false,
    this.hasLog = false,
    this.onTap,
    this.compact = false,
  });

  final DayInfo info;
  final bool selected;
  final bool hasLog;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    Color? fill;
    Color textColor = BloomColors.plum;
    Color? border;
    var dashed = false;
    var weight = FontWeight.w500;

    if (info.isPeriod) {
      fill = BloomColors.rose;
      textColor = Colors.white;
      weight = FontWeight.w700;
    } else if (info.isPredictedPeriod) {
      border = BloomColors.rose;
      dashed = true;
      textColor = BloomColors.roseDeep;
      weight = FontWeight.w700;
    } else if (info.isOvulation && info.ovulationSource != null) {
      // Detected from temperature / LH / mucus.
      fill = BloomColors.tealDeep;
      textColor = Colors.white;
      weight = FontWeight.w800;
    } else if (info.isOvulation) {
      fill = BloomColors.tealSoft;
      border = BloomColors.tealDeep;
      textColor = BloomColors.tealDeep;
      weight = FontWeight.w800;
    } else if (info.isFertile) {
      fill = BloomColors.tealSoft;
      textColor = BloomColors.tealDeep;
      weight = FontWeight.w600;
    } else if (info.isFuture) {
      textColor = BloomColors.plum.withValues(alpha: 0.75);
    }

    final circle = LayoutBuilder(builder: (context, constraints) {
      final d = math.min(constraints.maxWidth, constraints.maxHeight) * 0.78;
      return Center(
        child: SizedBox(
          width: d,
          height: d,
          child: CustomPaint(
            painter: _DayCirclePainter(
              fill: fill,
              border: border,
              dashed: dashed,
              selected: selected,
              today: info.isToday,
            ),
            child: Center(
              child: Text(
                '${info.date.day}',
                style: TextStyle(
                  fontSize: compact ? 13 : 15,
                  fontWeight: info.isToday ? FontWeight.w800 : weight,
                  color: textColor,
                ),
              ),
            ),
          ),
        ),
      );
    });

    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Stack(
        children: [
          Positioned.fill(child: circle),
          if (hasLog)
            Positioned(
              left: 0,
              right: 0,
              bottom: compact ? 1 : 3,
              child: Center(
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: const BoxDecoration(
                    color: BloomColors.lavender,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCirclePainter extends CustomPainter {
  _DayCirclePainter({
    required this.fill,
    required this.border,
    required this.dashed,
    required this.selected,
    required this.today,
  });

  final Color? fill;
  final Color? border;
  final bool dashed;
  final bool selected;
  final bool today;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    if (fill != null) {
      canvas.drawCircle(c, r, Paint()..color = fill!);
    }
    if (border != null) {
      final p = Paint()
        ..color = border!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      if (dashed) {
        drawDashedCircle(canvas, c, r - 1, p, dashes: 14);
      } else {
        canvas.drawCircle(c, r - 1, p);
      }
    }
    if (selected || today) {
      canvas.drawCircle(
        c,
        r + 3,
        Paint()
          ..color = selected ? BloomColors.plum : BloomColors.plum.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 2 : 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DayCirclePainter old) =>
      old.fill != fill ||
      old.border != border ||
      old.dashed != dashed ||
      old.selected != selected ||
      old.today != today;
}

void drawDashedCircle(Canvas canvas, Offset c, double r, Paint paint, {int dashes = 16}) {
  final sweep = 2 * math.pi / dashes;
  final rect = Rect.fromCircle(center: c, radius: r);
  for (var i = 0; i < dashes; i++) {
    canvas.drawArc(rect, i * sweep, sweep * 0.55, false, paint);
  }
}

/// Small legend row for the calendar.
class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(Widget dot, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            dot,
            const SizedBox(width: 6),
            Flexible(
              child: Text(label, style: const TextStyle(fontSize: 12, color: BloomColors.muted)),
            ),
          ],
        );
    Widget dot(Color fill, {Color? border, bool dashed = false}) => SizedBox(
          width: 14,
          height: 14,
          child: CustomPaint(
            painter: _DayCirclePainter(
              fill: fill == Colors.transparent ? null : fill,
              border: border,
              dashed: dashed,
              selected: false,
              today: false,
            ),
          ),
        );
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      children: [
        item(dot(BloomColors.rose), 'Period'),
        item(dot(Colors.transparent, border: BloomColors.rose, dashed: true), 'Predicted'),
        item(dot(BloomColors.tealSoft), 'Fertile'),
        item(dot(BloomColors.tealSoft, border: BloomColors.tealDeep), 'Ovulation'),
        item(dot(BloomColors.tealDeep), 'Detected ovulation'),
      ],
    );
  }
}

/// The big cycle ring on the Today screen.
class CycleRing extends StatelessWidget {
  const CycleRing({
    super.key,
    required this.totalDays,
    required this.currentDay,
    required this.periodDays,
    this.ovulationDay,
    required this.child,
    this.size = 260,
  });

  final int totalDays;
  final int? currentDay;
  final int periodDays;
  final int? ovulationDay;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          total: math.max(totalDays, 1),
          current: currentDay,
          period: periodDays,
          ovulation: ovulationDay,
        ),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(size * 0.14),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.total,
    required this.current,
    required this.period,
    required this.ovulation,
  });

  final int total;
  final int? current;
  final int period;
  final int? ovulation;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const stroke = 16.0;
    final r = size.width / 2 - stroke;
    final rect = Rect.fromCircle(center: c, radius: r);
    final per = 2 * math.pi / total;
    const start = -math.pi / 2;

    // Soft inner disc.
    canvas.drawCircle(c, r - stroke / 2 - 4, Paint()..color = BloomColors.roseSoft.withValues(alpha: 0.55));

    Paint arc(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, 0, 2 * math.pi, false, arc(const Color(0xFFF3E6EC)));

    if (ovulation != null) {
      final fs = math.max(1, ovulation! - 5);
      final fe = math.min(total, ovulation! + 1);
      if (fe >= fs) {
        canvas.drawArc(rect, start + (fs - 1) * per + 0.03, (fe - fs + 1) * per - 0.06, false,
            arc(BloomColors.teal.withValues(alpha: 0.55)));
      }
    }
    final p = math.min(period, total);
    if (p > 0) {
      canvas.drawArc(rect, start + 0.03, p * per - 0.06, false, arc(BloomColors.rose));
    }
    if (ovulation != null && ovulation! <= total) {
      final a = start + (ovulation! - 0.5) * per;
      final o = c + Offset(math.cos(a), math.sin(a)) * r;
      canvas.drawCircle(o, stroke / 2 + 1, Paint()..color = BloomColors.tealDeep);
      canvas.drawCircle(o, 3, Paint()..color = Colors.white);
    }
    if (current != null) {
      final day = math.min(current!, total);
      final a = start + (day - 0.5) * per;
      final o = c + Offset(math.cos(a), math.sin(a)) * r;
      canvas.drawCircle(o, stroke / 2 + 6, Paint()..color = Colors.white);
      canvas.drawCircle(
        o,
        stroke / 2 + 6,
        Paint()
          ..color = BloomColors.plum
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.total != total ||
      old.current != current ||
      old.period != period ||
      old.ovulation != ovulation;
}

/// A 7-day strip centred on today.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.engine,
    required this.hasLog,
    required this.onTapDay,
  });

  final CycleEngine engine;
  final bool Function(DateTime day) hasLog;
  final ValueChanged<DateTime> onTapDay;

  @override
  Widget build(BuildContext context) {
    final t = engine.today;
    return Row(
      children: [
        for (var i = -3; i <= 3; i++)
          Expanded(child: _day(context, addDays(t, i))),
      ],
    );
  }

  Widget _day(BuildContext context, DateTime d) {
    final info = engine.infoFor(d);
    return Column(
      children: [
        Text(
          info.isToday ? 'TODAY' : weekdayLetter(d),
          style: TextStyle(
            fontSize: info.isToday ? 10 : 12,
            fontWeight: FontWeight.w700,
            color: info.isToday ? BloomColors.roseDeep : BloomColors.muted,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 46,
          child: CalendarDayCell(
            info: info,
            hasLog: hasLog(d),
            compact: true,
            onTap: info.isFuture ? null : () => onTapDay(d),
          ),
        ),
      ],
    );
  }
}
