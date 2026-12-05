import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Lightweight confetti burst (no package needed).
class Confetti extends StatefulWidget {
  final bool active;
  const Confetti({super.key, required this.active});

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _Piece {
  final double x, vx, vy, spin, size;
  final Color color;
  final bool circle;
  _Piece(math.Random r)
      : x = r.nextDouble(),
        vx = (r.nextDouble() - 0.5) * 0.4,
        vy = 0.25 + r.nextDouble() * 0.5,
        spin = (r.nextDouble() - 0.5) * 12,
        size = 6 + r.nextDouble() * 8,
        color = [
          SandaliColors.amber,
          SandaliColors.coral,
          SandaliColors.mint,
          SandaliColors.sky,
          SandaliColors.lavender,
          Colors.white,
        ][r.nextInt(6)],
        circle = r.nextBool();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  final _pieces = List.generate(140, (i) => _Piece(math.Random(i * 31 + 5)));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(Confetti old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => CustomPaint(
            size: Size.infinite,
            painter: _ConfettiPainter(_pieces, _c.value, _c.isAnimating || _c.value < 1),
          ),
        ),
      );
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t;
  final bool on;
  _ConfettiPainter(this.pieces, this.t, this.on);

  @override
  void paint(Canvas canvas, Size size) {
    if (!on || t == 0) return;
    final fade = t > 0.75 ? (1 - t) / 0.25 : 1.0;
    for (final p in pieces) {
      final secs = t * 4;
      final x = (p.x + p.vx * secs) * size.width;
      final y = -20 + (p.vy * secs + 0.35 * secs * secs * 0.25) * size.height;
      if (y > size.height + 20) continue;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * secs);
      final paint = Paint()..color = p.color.withValues(alpha: fade);
      if (p.circle) {
        canvas.drawCircle(Offset.zero, p.size / 2.4, paint);
      } else {
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5), const Radius.circular(2)),
            paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter o) => true;
}
