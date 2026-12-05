import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

enum OwlMood { idle, focused, celebrating, ringing, sleeping }

/// Sandali's mascot: a soft 3D owl holding a clock. Fully painted in code
/// (no asset files) so it is crisp at any size on Android and web.
class OwlMascot extends StatefulWidget {
  final OwlMood mood;
  final double size;
  const OwlMascot({super.key, this.mood = OwlMood.idle, this.size = 160});

  @override
  State<OwlMascot> createState() => _OwlMascotState();
}

class _OwlMascotState extends State<OwlMascot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Sandali owl, ${widget.mood.name}',
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(painter: OwlPainter(widget.mood, _c.value, DateTime.now())),
          ),
        ),
      ),
    );
  }
}

class OwlPainter extends CustomPainter {
  final OwlMood mood;
  final double t; // 0..1 loop
  final DateTime time;
  OwlPainter(this.mood, this.t, this.time);

  static const body = Color(0xFF7B5CF5);
  static const bodyDark = Color(0xFF4A32B8);
  static const belly = Color(0xFFF4ECFF);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 200; // design on a 200×200 grid
    canvas.save();
    canvas.scale(s);
    final wave = math.sin(t * 2 * math.pi);

    double bob;
    double squash = 1;
    switch (mood) {
      case OwlMood.celebrating:
        final j = (math.sin(t * 2 * math.pi * 4)).abs();
        bob = -14 * j;
        squash = 1 + 0.04 * (1 - j);
      case OwlMood.ringing:
        bob = 3 * math.sin(t * 2 * math.pi * 10);
      case OwlMood.sleeping:
        bob = 0;
        squash = 1 + 0.025 * wave;
      default:
        bob = 3 * wave;
    }

    // Ground shadow.
    final shadowW = 96 - bob.abs() * 1.5;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(100, 188), width: shadowW, height: 14),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    canvas.save();
    canvas.translate(100, 180 + bob);
    canvas.scale(1 / squash, squash);
    canvas.translate(-100, -180);

    _wings(canvas);
    _body(canvas);
    _face(canvas);
    _feet(canvas);
    _clock(canvas);
    canvas.restore();

    if (mood == OwlMood.sleeping) _zzz(canvas);
    if (mood == OwlMood.celebrating) _sparkles(canvas);
    if (mood == OwlMood.ringing) _ringLines(canvas);
    canvas.restore();
  }

  Paint _sphere(Rect r, Color c, Color dark, {Alignment light = const Alignment(-0.4, -0.5)}) => Paint()
    ..shader = RadialGradient(
      center: light,
      radius: 0.95,
      colors: [Color.lerp(c, Colors.white, 0.35)!, c, dark],
      stops: const [0, 0.55, 1],
    ).createShader(r);

  void _body(Canvas canvas) {
    final r = Rect.fromCenter(center: const Offset(100, 105), width: 130, height: 150);
    // Ear tufts.
    for (final side in [-1.0, 1.0]) {
      final p = Path()
        ..moveTo(100 + side * 30, 44)
        ..quadraticBezierTo(100 + side * 58, 18, 100 + side * 62, 30)
        ..quadraticBezierTo(100 + side * 60, 52, 100 + side * 50, 60)
        ..close();
      canvas.drawPath(p, _sphere(p.getBounds(), body, bodyDark));
    }
    canvas.drawOval(r, _sphere(r, body, bodyDark));
    // Belly.
    final b = Rect.fromCenter(center: const Offset(100, 128), width: 84, height: 92);
    canvas.drawOval(b, _sphere(b, belly, const Color(0xFFD9CCF5), light: const Alignment(-0.3, -0.7)));
    // Feather scallops.
    final sc = Paint()
      ..color = const Color(0xFFC9B8F2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    for (var row = 0; row < 3; row++) {
      for (var i = -1; i <= 1; i++) {
        final cx = 100 + i * 16.0 + (row.isOdd ? 8 : 0);
        if (row.isOdd && i == 1) continue;
        final cy = 104 + row * 13.0;
        canvas.drawArc(Rect.fromCenter(center: Offset(cx, cy), width: 13, height: 10), 0.2, math.pi - 0.4, false, sc);
      }
    }
    // Top gloss.
    final g = Rect.fromCenter(center: const Offset(80, 56), width: 50, height: 22);
    canvas.drawOval(
        g,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white.withValues(alpha: 0.45), Colors.white.withValues(alpha: 0)],
          ).createShader(g));
  }

  void _wings(Canvas canvas) {
    double angle;
    switch (mood) {
      case OwlMood.ringing:
        angle = 0.5 + 0.45 * math.sin(t * 2 * math.pi * 12);
      case OwlMood.celebrating:
        angle = 1.1 + 0.25 * math.sin(t * 2 * math.pi * 4);
      case OwlMood.sleeping:
        angle = 0.05;
      default:
        angle = 0.15 + 0.05 * math.sin(t * 2 * math.pi);
    }
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(100 + side * 54, 94);
      canvas.rotate(-side * angle);
      final r = Rect.fromCenter(center: Offset(side * 6, 30), width: 34, height: 74);
      canvas.drawOval(r, _sphere(r, const Color(0xFF6A4DE6), const Color(0xFF3B278F)));
      canvas.restore();
    }
  }

  void _face(Canvas canvas) {
    // Facial disc.
    for (final side in [-1.0, 1.0]) {
      final r = Rect.fromCenter(center: Offset(100 + side * 24, 74), width: 50, height: 48);
      canvas.drawOval(r, _sphere(r, const Color(0xFF9C84FF), const Color(0xFF7458EE)));
    }
    final blink = mood == OwlMood.idle && (t % 0.5) > 0.46;
    final closed = mood == OwlMood.sleeping;
    final happy = mood == OwlMood.celebrating;
    final focused = mood == OwlMood.focused;
    for (final side in [-1.0, 1.0]) {
      final c = Offset(100 + side * 24, 74);
      final eyeR = mood == OwlMood.ringing ? 19.0 : 17.0;
      // Amber iris ring.
      canvas.drawCircle(c, eyeR + 3,
          _sphere(Rect.fromCircle(center: c, radius: eyeR + 3), SandaliColors.amber, const Color(0xFFE08A12)));
      if (closed || blink || happy) {
        canvas.drawCircle(c, eyeR, Paint()..color = const Color(0xFFFFF4DD));
        final p = Paint()
          ..color = SandaliColors.navy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
        if (happy) {
          canvas.drawArc(Rect.fromCenter(center: c.translate(0, 4), width: 20, height: 18), math.pi + 0.3, math.pi - 0.6, false, p);
        } else {
          canvas.drawArc(Rect.fromCenter(center: c.translate(0, -2), width: 20, height: 14), 0.3, math.pi - 0.6, false, p);
        }
        continue;
      }
      canvas.drawCircle(c, eyeR, _sphere(Rect.fromCircle(center: c, radius: eyeR), Colors.white, const Color(0xFFE7E3F7)));
      // Pupils look down when focused (reading), wander when idle.
      final look = focused
          ? const Offset(0, 5)
          : mood == OwlMood.ringing
              ? Offset(2 * math.sin(t * 40), 0)
              : Offset(3 * math.sin(t * 2 * math.pi), 1);
      final pr = mood == OwlMood.ringing ? 7.0 : 9.0;
      canvas.drawCircle(c + look, pr, Paint()..color = SandaliColors.navy);
      canvas.drawCircle(c + look + const Offset(-3, -3.5), 3, Paint()..color = Colors.white);
    }
    if (focused) {
      // Little reading glasses.
      final gp = Paint()
        ..color = SandaliColors.navy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      for (final side in [-1.0, 1.0]) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(100 + side * 24, 82), width: 30, height: 20), const Radius.circular(8)),
            gp);
      }
      canvas.drawLine(const Offset(91, 80), const Offset(109, 80), gp);
    }
    // Beak.
    final beak = Path()
      ..moveTo(92, 90)
      ..quadraticBezierTo(100, 86, 108, 90)
      ..quadraticBezierTo(102, 104, 100, 106)
      ..quadraticBezierTo(98, 104, 92, 90)
      ..close();
    canvas.drawPath(beak, _sphere(beak.getBounds(), SandaliColors.amber, const Color(0xFFDB7B0A)));
    // Cheeks.
    for (final side in [-1.0, 1.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(100 + side * 40, 96), width: 14, height: 8),
          Paint()..color = SandaliColors.coral.withValues(alpha: 0.45));
    }
  }

  void _feet(Canvas canvas) {
    for (final side in [-1.0, 1.0]) {
      final r = Rect.fromCenter(center: Offset(100 + side * 22, 178), width: 28, height: 14);
      canvas.drawOval(r, _sphere(r, SandaliColors.amber, const Color(0xFFD9800F)));
    }
  }

  void _clock(Canvas canvas) {
    const c = Offset(100, 150);
    const R = 28.0;
    // Bezel.
    canvas.drawCircle(c + const Offset(0, 3), R + 2,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.2)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawCircle(c, R, _sphere(Rect.fromCircle(center: c, radius: R), SandaliColors.amber, const Color(0xFFC96F05)));
    canvas.drawCircle(c, R - 6, _sphere(Rect.fromCircle(center: c, radius: R - 6), Colors.white, const Color(0xFFE9E4FA)));
    // Bells on top.
    for (final side in [-1.0, 1.0]) {
      final bc = c + Offset(side * 17, -R + 2);
      canvas.drawCircle(bc, 7, _sphere(Rect.fromCircle(center: bc, radius: 7), SandaliColors.coral, const Color(0xFFC94636)));
    }
    final tick = Paint()
      ..color = SandaliColors.navy.withValues(alpha: 0.5)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final o = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(c + o * (R - 10), c + o * (R - (i % 3 == 0 ? 14 : 12)), tick);
    }
    // Hands show the real time (seconds hand spins faster when ringing).
    final h = (time.hour % 12 + time.minute / 60) / 12 * 2 * math.pi;
    final m = (time.minute + time.second / 60) / 60 * 2 * math.pi;
    final sec = mood == OwlMood.ringing ? t * 2 * math.pi * 8 : (time.second + time.millisecond / 1000) / 60 * 2 * math.pi;
    void hand(double a, double len, double w, Color col) => canvas.drawLine(
        c,
        c + Offset(math.sin(a), -math.cos(a)) * len,
        Paint()
          ..color = col
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round);
    hand(h, 10, 3.5, SandaliColors.navy);
    hand(m, 15, 2.5, SandaliColors.navy);
    hand(sec, 16, 1.4, SandaliColors.coral);
    canvas.drawCircle(c, 2.6, Paint()..color = SandaliColors.coral);
    // Gloss.
    canvas.drawArc(Rect.fromCircle(center: c, radius: R - 9), math.pi * 1.1, math.pi * 0.5, false,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    // Wing tips holding the clock.
    for (final side in [-1.0, 1.0]) {
      final r = Rect.fromCenter(center: c + Offset(side * (R + 2), 4), width: 16, height: 22);
      canvas.drawOval(r, _sphere(r, const Color(0xFF6A4DE6), const Color(0xFF3B278F)));
    }
  }

  void _zzz(Canvas canvas) {
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      final tp = TextPainter(
        text: TextSpan(
          text: 'z',
          style: TextStyle(
            fontSize: 14 + 10 * p,
            fontWeight: FontWeight.w900,
            color: SandaliColors.lavender.withValues(alpha: 1 - p),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(150 + 20 * p, 40 - 40 * p));
    }
  }

  void _sparkles(Canvas canvas) {
    final rnd = math.Random(3);
    for (var i = 0; i < 8; i++) {
      final a = rnd.nextDouble() * 2 * math.pi;
      final phase = (t * 2 + i / 8) % 1;
      final d = 70 + 40 * phase;
      final pos = const Offset(100, 100) + Offset(math.cos(a), math.sin(a)) * d;
      final col = [SandaliColors.amber, SandaliColors.mint, SandaliColors.coral, SandaliColors.sky][i % 4];
      _star(canvas, pos, 6 * (1 - phase) + 2, col.withValues(alpha: 1 - phase));
    }
  }

  void _ringLines(Canvas canvas) {
    final p = Paint()
      ..color = SandaliColors.amber
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final k = (t * 6) % 1;
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < 2; i++) {
        final r = 40.0 + i * 10 + k * 6;
        canvas.drawArc(Rect.fromCircle(center: const Offset(100, 150), radius: r),
            side < 0 ? math.pi * 0.85 : -math.pi * 0.15, math.pi * 0.3, false, p..color = SandaliColors.amber.withValues(alpha: 1 - k));
      }
    }
  }

  static void _star(Canvas canvas, Offset c, double r, Color col) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final rr = i.isEven ? r : r * 0.4;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path..close(), Paint()..color = col);
  }

  @override
  bool shouldRepaint(OwlPainter old) => true;
}
