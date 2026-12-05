import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Soft space backdrop: gradient sky, stars and two blurred "planets".
class SpaceBackground extends StatelessWidget {
  final Widget child;
  final bool forceDark;
  const SpaceBackground({super.key, required this.child, this.forceDark = false});

  @override
  Widget build(BuildContext context) {
    final dark = forceDark || Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _SpacePainter(dark))),
        ),
        child,
      ],
    );
  }
}

class _SpacePainter extends CustomPainter {
  final bool dark;
  _SpacePainter(this.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [SandaliColors.navy, const Color(0xFF1B1650), const Color(0xFF2A1A5E)]
                : [const Color(0xFFE4E0FF), SandaliColors.lightBg, const Color(0xFFFFEEDC)],
          ).createShader(rect));

    void blob(Offset c, double r, Color col) => canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = col
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.6));
    blob(Offset(size.width * 0.9, size.height * 0.12), 140,
        (dark ? SandaliColors.purple : SandaliColors.lavender).withValues(alpha: dark ? 0.35 : 0.45));
    blob(Offset(size.width * 0.05, size.height * 0.85), 160,
        (dark ? const Color(0xFF3B2A8A) : SandaliColors.amber).withValues(alpha: dark ? 0.35 : 0.22));

    final rnd = math.Random(7);
    final n = (size.width * size.height / 9000).clamp(30, 220).toInt();
    final p = Paint();
    for (var i = 0; i < n; i++) {
      final o = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final r = rnd.nextDouble() * 1.4 + 0.3;
      p.color = (dark ? Colors.white : SandaliColors.purple).withValues(alpha: (dark ? 0.25 : 0.12) + rnd.nextDouble() * 0.5 * (dark ? 1 : 0.3));
      canvas.drawCircle(o, r, p);
    }
  }

  @override
  bool shouldRepaint(_SpacePainter o) => o.dark != dark;
}
