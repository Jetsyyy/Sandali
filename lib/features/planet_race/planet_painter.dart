import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';

const planetPalette = [
  0xFF7B5CF5, 0xFFFF7A6B, 0xFFFFB547, 0xFF6FDDB0, 0xFF7CC4FF, 0xFFFF8FD8,
  0xFF5AD1E6, 0xFFB7E36B, 0xFFE0A06B, 0xFF9B8CFF, 0xFFFF5E7E, 0xFF4CC38A,
];

/// Draws a glossy 3D planet. [spin] (0..1) animates surface details.
void paintPlanet(Canvas canvas, Offset c, double r, Racer racer, {double spin = 0, bool face = true}) {
  final color = Color(racer.color);
  final rect = Rect.fromCircle(center: c, radius: r);
  final dark = Color.lerp(color, Colors.black, 0.55)!;
  final light = Color.lerp(color, Colors.white, 0.45)!;

  void ring({required bool back}) {
    final ringRect = Rect.fromCenter(center: c, width: r * 3.1, height: r * 0.95);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.22
      ..shader = LinearGradient(colors: [light, Colors.white.withValues(alpha: 0.85), color]).createShader(ringRect);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.35);
    canvas.translate(-c.dx, -c.dy);
    canvas.drawArc(ringRect, back ? math.pi : 0, math.pi, false, p);
    canvas.restore();
  }

  // Glow for lava.
  if (racer.style == PlanetStyle.lava) {
    canvas.drawCircle(c, r * 1.35, Paint()
      ..color = const Color(0xFFFF6A2B).withValues(alpha: 0.35)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.5));
  }
  if (racer.style == PlanetStyle.ringed) ring(back: true);

  // Body.
  final baseColors = switch (racer.style) {
    PlanetStyle.icy => [Colors.white, Color.lerp(color, Colors.white, 0.6)!, Color.lerp(color, const Color(0xFF2A5D8F), 0.5)!],
    PlanetStyle.lava => [const Color(0xFF6B2A1F), const Color(0xFF3A1410), const Color(0xFF120605)],
    _ => [light, color, dark],
  };
  canvas.drawCircle(c, r, Paint()
    ..shader = RadialGradient(center: const Alignment(-0.4, -0.45), radius: 1.05, colors: baseColors, stops: const [0, 0.5, 1])
        .createShader(rect));

  canvas.save();
  canvas.clipPath(Path()..addOval(rect));
  switch (racer.style) {
    case PlanetStyle.gas:
      for (var i = -3; i <= 3; i++) {
        final y = c.dy + i * r * 0.3 + math.sin(spin * 2 * math.pi + i) * r * 0.05;
        canvas.drawRect(
          Rect.fromLTWH(c.dx - r, y - r * 0.07, r * 2, r * 0.14),
          Paint()..color = (i.isEven ? Colors.white : dark).withValues(alpha: 0.22),
        );
      }
      canvas.drawOval(Rect.fromCenter(center: c + Offset(r * 0.25 - spin * r * 0.4, r * 0.3), width: r * 0.45, height: r * 0.25),
          Paint()..color = dark.withValues(alpha: 0.4));
    case PlanetStyle.rocky:
      final rnd = math.Random(racer.id.hashCode);
      for (var i = 0; i < 5; i++) {
        final o = Offset((rnd.nextDouble() * 2 - 1) * r * 0.7 + ((spin * r * 2) % (r * 0.4)), (rnd.nextDouble() * 2 - 1) * r * 0.7);
        final cr = r * (0.1 + rnd.nextDouble() * 0.15);
        canvas.drawCircle(c + o, cr, Paint()..color = dark.withValues(alpha: 0.35));
        canvas.drawCircle(c + o + Offset(-cr * 0.2, -cr * 0.2), cr * 0.7, Paint()..color = light.withValues(alpha: 0.15));
      }
    case PlanetStyle.icy:
      final p = Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = r * 0.05
        ..style = PaintingStyle.stroke;
      canvas.drawLine(c + Offset(-r * 0.6, -r * 0.1), c + Offset(r * 0.2, r * 0.5), p);
      canvas.drawLine(c + Offset(-r * 0.1, -r * 0.6), c + Offset(r * 0.5, -r * 0.1), p);
    case PlanetStyle.lava:
      final p = Paint()
        ..color = const Color(0xFFFF8A2B)
        ..strokeWidth = r * 0.07
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.03);
      final rnd = math.Random(racer.id.hashCode);
      for (var i = 0; i < 4; i++) {
        final path = Path()..moveTo(c.dx + (rnd.nextDouble() * 2 - 1) * r, c.dy + (rnd.nextDouble() * 2 - 1) * r);
        for (var k = 0; k < 3; k++) {
          path.lineTo(c.dx + (rnd.nextDouble() * 2 - 1) * r * 0.8, c.dy + (rnd.nextDouble() * 2 - 1) * r * 0.8);
        }
        canvas.drawPath(path, p);
      }
    case PlanetStyle.ringed:
      canvas.drawRect(Rect.fromLTWH(c.dx - r, c.dy - r * 0.1, r * 2, r * 0.2), Paint()..color = dark.withValues(alpha: 0.2));
  }
  // Terminator shadow for 3D depth.
  canvas.drawCircle(c + Offset(r * 0.35, r * 0.35), r * 1.05, Paint()
    ..shader = RadialGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: 0.35)], stops: const [0.6, 1])
        .createShader(Rect.fromCircle(center: c + Offset(r * 0.35, r * 0.35), radius: r * 1.05)));
  canvas.restore();

  // Specular highlight.
  canvas.drawOval(Rect.fromCenter(center: c + Offset(-r * 0.38, -r * 0.45), width: r * 0.6, height: r * 0.32),
      Paint()..color = Colors.white.withValues(alpha: 0.55)..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.06));

  if (racer.style == PlanetStyle.ringed) ring(back: false);

  if (!face) return;
  if (racer.emoji.isNotEmpty) {
    final tp = TextPainter(
      text: TextSpan(text: racer.emoji, style: TextStyle(fontSize: r * 1.0)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  } else {
    final eye = Paint()..color = const Color(0xFF1A1440);
    canvas.drawCircle(c + Offset(-r * 0.28, -r * 0.05), r * 0.11, eye);
    canvas.drawCircle(c + Offset(r * 0.28, -r * 0.05), r * 0.11, eye);
    canvas.drawCircle(c + Offset(-r * 0.31, -r * 0.09), r * 0.04, Paint()..color = Colors.white);
    canvas.drawCircle(c + Offset(r * 0.25, -r * 0.09), r * 0.04, Paint()..color = Colors.white);
    canvas.drawArc(Rect.fromCenter(center: c + Offset(0, r * 0.12), width: r * 0.36, height: r * 0.26), 0.2, math.pi - 0.4, false,
        Paint()
          ..color = const Color(0xFF1A1440)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.07
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(c + Offset(-r * 0.5, r * 0.15), r * 0.1, Paint()..color = const Color(0xFFFF7A9B).withValues(alpha: 0.5));
    canvas.drawCircle(c + Offset(r * 0.5, r * 0.15), r * 0.1, Paint()..color = const Color(0xFFFF7A9B).withValues(alpha: 0.5));
  }
}

/// A single planet as a widget (for lists and the winner card).
class PlanetAvatar extends StatelessWidget {
  final Racer racer;
  final double size;
  const PlanetAvatar({super.key, required this.racer, this.size = 44});
  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _PlanetPainter(racer)),
      );
}

class _PlanetPainter extends CustomPainter {
  final Racer racer;
  _PlanetPainter(this.racer);
  @override
  void paint(Canvas canvas, Size size) {
    final r = racer.style == PlanetStyle.ringed ? size.width * 0.3 : size.width * 0.42;
    paintPlanet(canvas, size.center(Offset.zero), r, racer);
  }

  @override
  bool shouldRepaint(_PlanetPainter o) =>
      o.racer.color != racer.color || o.racer.style != racer.style || o.racer.emoji != racer.emoji;
}
