import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/cycle_store.dart';
import '../theme.dart';

/// Makes the store available to the whole widget tree and rebuilds
/// dependents when it changes.
class StoreScope extends InheritedNotifier<CycleStore> {
  const StoreScope({super.key, required CycleStore store, required super.child})
      : super(notifier: store);

  /// Read and subscribe to changes.
  static CycleStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// Read without subscribing (for callbacks).
  static CycleStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

/// Rounded white card used throughout the app.
class BloomCard extends StatelessWidget {
  const BloomCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color = Colors.white,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14C72F5E),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: BloomColors.plum,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// A small pill showing an emoji and a label.
class InfoPill extends StatelessWidget {
  const InfoPill({super.key, required this.emoji, required this.label, this.color});

  final String emoji;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? BloomColors.rose;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(40),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: BloomColors.plum,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// − value + control.
class NumberStepper extends StatelessWidget {
  const NumberStepper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.large = false,
    this.suffix,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final bool large;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final size = large ? 56.0 : 36.0;
    Widget button(IconData icon, bool enabled, int next) => SizedBox(
          width: size,
          height: size,
          child: Material(
            color: enabled ? BloomColors.roseSoft : const Color(0xFFF4EEF1),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: enabled ? () => onChanged(next) : null,
              child: Icon(
                icon,
                size: large ? 28 : 20,
                color: enabled ? BloomColors.roseDeep : BloomColors.muted,
              ),
            ),
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(Icons.remove, value > min, value - 1),
        SizedBox(
          width: large ? 120 : 64,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$value',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: large ? 56 : 18,
                  fontWeight: FontWeight.w800,
                  color: BloomColors.plum,
                  height: 1.1,
                ),
              ),
              if (suffix != null)
                Text(
                  suffix!,
                  style: TextStyle(
                    fontSize: large ? 16 : 11,
                    color: BloomColors.muted,
                  ),
                ),
            ],
          ),
        ),
        button(Icons.add, value < max, value + 1),
      ],
    );
  }
}

/// The Bloom flower mark, drawn in code so it scales crisply.
class BloomLogo extends StatelessWidget {
  const BloomLogo({super.key, this.size = 72, this.onRose = false});

  final double size;

  /// Draw a white flower on a rose disc (otherwise rose flower, no disc).
  final bool onRose;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _LogoPainter(onRose)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.onRose);

  final bool onRose;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    if (onRose) {
      final rect = Offset.zero & size;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF46A8F), BloomColors.roseDeep],
          ).createShader(rect),
      );
    }
    final petalColor = onRose ? Colors.white : BloomColors.rose;
    final petal = Paint()..color = petalColor;
    final pr = r * (onRose ? 0.28 : 0.36);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    for (var i = 0; i < 5; i++) {
      canvas.save();
      canvas.rotate(i * 2 * math.pi / 5);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(0, -pr * 0.95), width: pr * 1.25, height: pr * 1.9),
        petal,
      );
      canvas.restore();
    }
    canvas.drawCircle(
      Offset.zero,
      pr * 0.55,
      Paint()..color = onRose ? BloomColors.rose : Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) =>
      oldDelegate.onRose != onRose;
}
