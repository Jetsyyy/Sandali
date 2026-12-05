import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// A glossy 3D clock face with a countdown ring. [remaining] is 0..1
/// (fraction of time left). The child is centred on the face.
class ClockRing extends StatelessWidget {
  final double remaining;
  final double size;
  final Widget? child;
  final bool tilt;
  final Color? accent;

  const ClockRing({super.key, required this.remaining, this.size = 260, this.child, this.tilt = true, this.accent});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget w = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(remaining.clamp(0, 1), dark, accent ?? SandaliColors.purple),
        child: Center(child: child),
      ),
    );
    if (tilt) {
      w = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateX(0.12),
        child: w,
      );
    }
    return RepaintBoundary(child: w);
  }
}

class _RingPainter extends CustomPainter {
  final double remaining;
  final bool dark;
  final Color accent;
  _RingPainter(this.remaining, this.dark, this.accent);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final R = size.width / 2;
    final ringW = R * 0.13;

    // Drop shadow.
    canvas.drawCircle(c + Offset(0, R * 0.08), R * 0.96,
        Paint()
          ..color = (dark ? Colors.black : const Color(0xFF4B3BB0)).withValues(alpha: dark ? 0.55 : 0.28)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, R * 0.09));

    // Bezel: lit from top-left.
    final bezel = Rect.fromCircle(center: c, radius: R * 0.96);
    canvas.drawCircle(
        c,
        R * 0.96,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? [const Color(0xFF3A4190), const Color(0xFF1A1E4E)]
                : [Colors.white, const Color(0xFFCFC8F5)],
          ).createShader(bezel));

    // Face: recessed (inverse gradient).
    final faceR = R * 0.80;
    final face = Rect.fromCircle(center: c, radius: faceR);
    canvas.drawCircle(
        c,
        faceR,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0.2, 0.3),
            radius: 1,
            colors: dark
                ? [const Color(0xFF262C6A), const Color(0xFF12163A)]
                : [const Color(0xFFFDFCFF), const Color(0xFFE6E1FB)],
          ).createShader(face));
    // Inner shadow at the top edge of the recess.
    canvas.drawCircle(
        c,
        faceR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = R * 0.05
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black.withValues(alpha: dark ? 0.5 : 0.15), Colors.transparent],
          ).createShader(face)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, R * 0.02));

    // Minute ticks.
    final tickPaint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i++) {
      final a = i / 60 * 2 * math.pi;
      final o = Offset(math.sin(a), -math.cos(a));
      final major = i % 5 == 0;
      tickPaint
        ..strokeWidth = major ? R * 0.018 : R * 0.008
        ..color = (dark ? Colors.white : SandaliColors.navy).withValues(alpha: major ? 0.45 : 0.2);
      canvas.drawLine(c + o * (faceR * 0.70), c + o * (faceR * (major ? 0.62 : 0.66)), tickPaint);
    }

    // Track.
    final ringR = R * 0.88;
    final ringRect = Rect.fromCircle(center: c, radius: ringR);
    canvas.drawCircle(
        c,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringW
          ..color = (dark ? Colors.black : SandaliColors.purple).withValues(alpha: dark ? 0.35 : 0.10));

    if (remaining > 0.0005) {
      final sweep = 2 * math.pi * remaining;
      final grad = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        transform: const GradientRotation(-math.pi / 2),
        colors: [SandaliColors.amber, SandaliColors.coral, accent, SandaliColors.lavender, SandaliColors.amber],
        stops: const [0, 0.25, 0.55, 0.85, 1],
      ).createShader(ringRect);
      // Glow.
      canvas.drawArc(
          ringRect,
          -math.pi / 2,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = ringW * 1.2
            ..strokeCap = StrokeCap.round
            ..shader = grad
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, ringW * 0.6));
      canvas.drawArc(
          ringRect,
          -math.pi / 2,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = ringW
            ..strokeCap = StrokeCap.round
            ..shader = grad);
      // Glossy tube highlight.
      canvas.drawArc(
          Rect.fromCircle(center: c, radius: ringR - ringW * 0.22),
          -math.pi / 2,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = ringW * 0.22
            ..strokeCap = StrokeCap.round
            ..color = Colors.white.withValues(alpha: 0.45));
      // Knob at the head.
      final a = -math.pi / 2 + sweep;
      final k = c + Offset(math.cos(a), math.sin(a)) * ringR;
      final kr = ringW * 0.75;
      canvas.drawCircle(k + Offset(0, kr * 0.3), kr,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.3)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, kr * 0.4));
      canvas.drawCircle(
          k,
          kr,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(-0.4, -0.4),
              colors: [Colors.white, Color(0xFFFFE2B0), SandaliColors.amber],
              stops: [0, 0.4, 1],
            ).createShader(Rect.fromCircle(center: k, radius: kr)));
    }

    // Bezel gloss.
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: R * 0.93),
        math.pi * 1.08,
        math.pi * 0.55,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = R * 0.03
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: dark ? 0.18 : 0.9));
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.remaining != remaining || o.dark != dark || o.accent != accent;
}
