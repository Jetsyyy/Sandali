// Renders Sandali's owl into every icon the app needs (PWA, favicon, Open
// Graph preview, Android launcher + splash). Run:
//   flutter test tool/render_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sandali/core/theme.dart';
import 'package:sandali/widgets/owl.dart';

Future<void> _png(String path, int w, int h, void Function(Canvas, Size) draw) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  draw(canvas, Size(w.toDouble(), h.toDouble()));
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File(path);
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(data!.buffer.asUint8List());
}

void _bg(Canvas c, Rect r, {double radius = 0}) {
  final paint = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF2A1F7A), SandaliColors.navy],
    ).createShader(r);
  c.save();
  c.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
  c.drawRect(r, paint);
  c.drawCircle(r.topRight + Offset(-r.width * 0.15, r.height * 0.18), r.width * 0.35,
      Paint()
        ..color = SandaliColors.purple.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r.width * 0.15));
  final stars = [(0.15, 0.2), (0.8, 0.12), (0.88, 0.7), (0.1, 0.75), (0.3, 0.1), (0.7, 0.88)];
  for (final (x, y) in stars) {
    c.drawCircle(Offset(r.left + x * r.width, r.top + y * r.height), r.width * 0.008 + 0.6,
        Paint()..color = Colors.white.withValues(alpha: 0.8));
  }
  c.restore();
}

void _owl(Canvas c, Offset center, double size) {
  c.save();
  c.translate(center.dx - size / 2, center.dy - size / 2);
  OwlPainter(OwlMood.idle, 0.1, DateTime(2026, 1, 1, 10, 9, 30)).paint(c, Size.square(size));
  c.restore();
}

void main() {
  testWidgets('render icons', (tester) async {
    await tester.runAsync(() async {
      final fonts = '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter'}/bin/cache/artifacts/material_fonts';
      final loader = FontLoader('Roboto')
        ..addFont(Future.value(ByteData.sublistView(File('$fonts/Roboto-Black.ttf').readAsBytesSync())));
      await loader.load();

      Future<void> appIcon(String path, int s, {bool maskable = false, bool rounded = true}) => _png(path, s, s, (c, size) {
            final r = Offset.zero & size;
            _bg(c, r, radius: maskable || !rounded ? 0 : s * 0.22);
            _owl(c, r.center + Offset(0, s * 0.02), s * (maskable ? 0.62 : 0.86));
          });

      await appIcon('web/icons/Icon-192.png', 192);
      await appIcon('web/icons/Icon-512.png', 512);
      await appIcon('web/icons/Icon-maskable-192.png', 192, maskable: true);
      await appIcon('web/icons/Icon-maskable-512.png', 512, maskable: true);
      await appIcon('web/favicon.png', 64);
      await appIcon('web/icons/apple-touch-icon.png', 180, rounded: false);

      // Android legacy launcher icons + adaptive foreground (108dp canvas, 66dp safe zone).
      const dens = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
      for (final e in dens.entries) {
        final dir = 'android/app/src/main/res/mipmap-${e.key}';
        await appIcon('$dir/ic_launcher.png', (48 * e.value).round());
        final fg = (108 * e.value).round();
        await _png('$dir/ic_launcher_foreground.png', fg, fg, (c, size) {
          _owl(c, size.center(Offset.zero), size.width * 0.62);
        });
      }
      // Splash image.
      await _png('android/app/src/main/res/drawable/splash_owl.png', 288, 288, (c, size) {
        _owl(c, size.center(Offset.zero), size.width);
      });

      // Open Graph preview 1200×630.
      await _png('web/og-image.png', 1200, 630, (c, size) {
        _bg(c, Offset.zero & size);
        _owl(c, const Offset(330, 315), 470);
        void text(String s, double y, double fs, Color col, {FontStyle style = FontStyle.normal}) {
          final tp = TextPainter(
            text: TextSpan(text: s, style: TextStyle(fontFamily: 'Roboto', fontSize: fs, color: col, fontStyle: style, fontWeight: FontWeight.w900)),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: 620);
          tp.paint(c, Offset(600, y));
        }

        text('Sandali', 150, 110, Colors.white);
        text('Isang sandali, isang hakbang.', 290, 38, SandaliColors.amber);
        text('Labeled timers · Alarms with your music · Planet Race picker', 360, 30, Colors.white.withValues(alpha: 0.85));
      });
    });
  });
}
