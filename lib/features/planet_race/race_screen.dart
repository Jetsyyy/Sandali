import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/audio.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../platform/platform_services.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/confetti.dart';
import '../../widgets/owl.dart';
import 'planet_painter.dart';
import 'race_engine.dart';

enum _Phase { countdown, racing, done }

class RaceScreen extends ConsumerStatefulWidget {
  final List<Racer> racers;
  const RaceScreen({super.key, required this.racers});
  @override
  ConsumerState<RaceScreen> createState() => _RaceScreenState();
}

class _RaceScreenState extends ConsumerState<RaceScreen> with SingleTickerProviderStateMixin {
  late List<Racer> _racers = [...widget.racers];
  final List<Racer> _picked = [];
  late RacePlan _plan;
  late RaceMode _mode;
  late int _teamCount;
  late final Ticker _ticker;
  late final PlatformHost _host = ref.read(platformProvider).host;
  Duration _elapsed = Duration.zero;
  _Phase _phase = _Phase.countdown;
  int _lastBeep = -1;
  int _crossed = 0; // racers past the finish line (for the place badges)
  final _cardKey = GlobalKey();

  static const _countdown = 3.0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _host; // capture before dispose (ref is unusable there)
    _newRace();
  }

  void _newRace() {
    final st = ref.read(settingsProvider);
    _plan = RacePlan.create(_racers.length, length: st.raceLength);
    _mode = st.raceMode;
    _teamCount = st.teamCount.clamp(2, math.max(2, _racers.length ~/ 2));
    _crossed = 0;
    _elapsed = Duration.zero;
    _phase = _Phase.countdown;
    _lastBeep = -1;
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
  }

  bool get _sound => ref.read(settingsProvider).raceSound;

  void _tick(Duration e) {
    final secs = e.inMicroseconds / 1e6;
    if (_phase == _Phase.countdown) {
      final n = secs.floor();
      if (n != _lastBeep && n < 3) {
        _lastBeep = n;
        if (_sound) SandaliAudio.instance.effect(BuiltinSound.beep, volume: 0.35);
      }
      if (secs >= _countdown) _phase = _Phase.racing;
    } else if (_phase == _Phase.racing) {
      final t = secs - _countdown;
      final crossed = _plan.order.where((i) => _plan.finishTimes[i] <= t).length;
      if (crossed > _crossed) {
        if (_crossed == 0 && _sound) SandaliAudio.instance.effect(BuiltinSound.bell, volume: 0.5);
        _crossed = crossed;
      }
      if (t >= _resultAt + 0.6) {
        _phase = _Phase.done;
        if (_sound) SandaliAudio.instance.effect(BuiltinSound.chime);
      }
    }
    if (_phase == _Phase.done && secs - _countdown > _plan.endTime + 1) _ticker.stop();
    setState(() => _elapsed = e);
  }

  @override
  void dispose() {
    _ticker.dispose();
    if (_host.isFullscreen) _host.toggleFullscreen();
    super.dispose();
  }

  Racer get _winner => _racers[_plan.winner];

  /// Race time at which the result for the current mode is known.
  double get _resultAt => switch (_mode) {
        RaceMode.winner => _plan.winnerTime,
        RaceMode.podium => _plan.finishTimes[_plan.order[math.min(2, _plan.order.length - 1)]],
        RaceMode.fullOrder || RaceMode.teams => _plan.endTime,
      };

  String get _shareText {
    final names = [for (final i in _plan.order) _racers[i].name];
    return switch (_mode) {
      RaceMode.winner => '🪐 ${_winner.name} won the Sandali Planet Race!',
      RaceMode.podium => '🪐 Sandali Planet Race podium: 🥇 ${names[0]}  🥈 ${names[1]}${names.length > 2 ? '  🥉 ${names[2]}' : ''}',
      RaceMode.fullOrder => '🪐 Sandali Planet Race order:\n${[for (final (i, n) in names.indexed) '${i + 1}. $n'].join('\n')}',
      RaceMode.teams => '🪐 Sandali Planet Race teams:\n${[
          for (final (i, t) in RacePlan.teams(_plan.order, _teamCount).indexed) 'Team ${i + 1}: ${t.map((x) => _racers[x].name).join(', ')}'
        ].join('\n')}',
    };
  }

  void _raceAgain({required bool removeWinner}) {
    setState(() {
      if (removeWinner) {
        _picked.add(_winner);
        _racers = [..._racers]..removeAt(_plan.winner);
      }
      if (_racers.length < 2) {
        if (_racers.length == 1) _picked.add(_racers.first);
        _phase = _Phase.done;
        return;
      }
      _newRace();
    });
  }

  Future<void> _share() async {
    try {
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final bytes = data.buffer.asUint8List();
      final name = 'sandali-planet-race-${DateTime.now().millisecondsSinceEpoch}.png';
      final text = _shareText;
      try {
        final r = await SharePlus.instance.share(ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'image/png', name: name)],
          fileNameOverrides: [name],
          text: text,
        ));
        if (r.status == ShareResultStatus.unavailable) throw StateError('unavailable');
      } catch (_) {
        // Web Share API not available: download the image instead.
        await ref.read(platformProvider).host.saveFile(name, bytes, 'image/png');
        if (mounted) toast(context, 'Image downloaded');
      }
    } catch (e) {
      if (mounted) toast(context, 'Could not share: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final secs = _elapsed.inMicroseconds / 1e6;
    final raceT = math.max(0.0, secs - _countdown);
    final host = ref.read(platformProvider).host;
    final finishedAll = _racers.length < 2;

    // Leader for the header.
    var leader = 0;
    var best = -1.0;
    for (var i = 0; i < _racers.length && !finishedAll; i++) {
      final p = _plan.progress(i, raceT);
      if (p > best) {
        best = p;
        leader = i;
      }
    }

    return Scaffold(
      backgroundColor: SandaliColors.navy,
      appBar: AppBar(
        foregroundColor: Colors.white,
        title: const Text('Planet Race', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
            tooltip: host.isFullscreen ? 'Exit fullscreen' : 'Fullscreen',
            icon: Icon(host.isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
            onPressed: () async {
              await host.toggleFullscreen();
              setState(() {});
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: finishedAll
                ? const SizedBox()
                : CustomPaint(painter: _TrackPainter(_racers, _plan, raceT, secs, showPlaces: _mode != RaceMode.winner)),
          ),
          if (!finishedAll)
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: Center(
                child: _phase == _Phase.countdown
                    ? Text('${(_countdown - secs).ceil().clamp(1, 3)}',
                            key: ValueKey((_countdown - secs).ceil()),
                            style: const TextStyle(fontSize: 72, fontWeight: FontWeight.w900, color: SandaliColors.amber))
                        .animate()
                        .scale(begin: const Offset(1.6, 1.6), duration: 300.ms)
                        .fadeIn()
                    : Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _phase == _Phase.done
                              ? '🏁 Finish!'
                              : _crossed > 0 && _mode != RaceMode.winner
                                  ? '🏁 $_crossed of ${_racers.length} finished'
                                  : '🚀 Leading: ${_racers[leader].name}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                      ),
              ),
            ),
          if (_phase == _Phase.done) ...[
            Positioned.fill(child: Container(color: Colors.black.withValues(alpha: 0.45))),
            const Positioned.fill(child: Confetti(active: true)),
            Positioned.fill(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        RepaintBoundary(
                          key: _cardKey,
                          child: finishedAll || _mode == RaceMode.winner
                              ? _WinnerCard(winner: finishedAll ? null : _winner, picked: _picked)
                              : _ResultCard(mode: _mode, racers: _racers, plan: _plan, teamCount: _teamCount),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.center,
                          children: [
                            if (!finishedAll) ...[
                              ClayButton(label: 'Race again', icon: Icons.replay_rounded, color: SandaliColors.purple,
                                  onPressed: () => _raceAgain(removeWinner: false)),
                              if (_mode == RaceMode.winner)
                                ClayButton(label: 'Remove winner & race again', icon: Icons.person_remove_rounded,
                                    color: SandaliColors.amber, onPressed: () => _raceAgain(removeWinner: true)),
                            ],
                            ClayButton(label: 'Share', icon: Icons.share_rounded, color: SandaliColors.mint, onPressed: _share),
                            ClayButton(label: 'Close', icon: Icons.close_rounded, color: Colors.white, onPressed: () => Navigator.pop(context)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ).animate().fadeIn(duration: 300.ms).scale(begin: const Offset(0.9, 0.9), curve: Curves.easeOutBack),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WinnerCard extends StatelessWidget {
  final Racer? winner;
  final List<Racer> picked;
  const _WinnerCard({required this.winner, required this.picked});

  @override
  Widget build(BuildContext context) {
    return Clay(
      color: const Color(0xFF2B2370),
      padding: const EdgeInsets.all(20),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const OwlMascot(mood: OwlMood.celebrating, size: 90),
                if (winner != null) PlanetAvatar(racer: winner!, size: 120),
              ],
            ),
            const SizedBox(height: 8),
            if (winner != null) ...[
              const Text('🏆 WINNER', style: TextStyle(color: SandaliColors.amber, fontWeight: FontWeight.w900, letterSpacing: 2)),
              Text(winner!.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Colors.white)),
            ] else
              const Text('All picked!', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white)),
            if (picked.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('Picked so far', style: TextStyle(fontWeight: FontWeight.w800, color: SandaliColors.lavender)),
              const SizedBox(height: 4),
              for (final (i, r) in picked.indexed)
                Text('${i + 1}. ${r.name}', style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white)),
            ],
            const SizedBox(height: 10),
            Text('Sandali Planet Race · Isang sandali, isang hakbang.',
                style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.6))),
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final RaceMode mode;
  final List<Racer> racers;
  final RacePlan plan;
  final int teamCount;
  const _ResultCard({required this.mode, required this.racers, required this.plan, required this.teamCount});

  static const _teamColors = [SandaliColors.coral, SandaliColors.mint, SandaliColors.amber, SandaliColors.lavender, Color(0xFF5AB8FF), Color(0xFFFF8AD8)];

  @override
  Widget build(BuildContext context) {
    final ordered = [for (final i in plan.order) racers[i]];
    const title = TextStyle(color: SandaliColors.amber, fontWeight: FontWeight.w900, letterSpacing: 2);
    final Widget body = switch (mode) {
      RaceMode.podium => _podium(ordered),
      RaceMode.teams => _teams(),
      _ => _list(ordered),
    };
    return Clay(
      color: const Color(0xFF2B2370),
      padding: const EdgeInsets.all(20),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(switch (mode) {
              RaceMode.podium => '🏆 PODIUM',
              RaceMode.teams => '🤝 TEAMS',
              _ => '🏁 FINISHING ORDER',
            }, style: title),
            const SizedBox(height: 12),
            body,
            const SizedBox(height: 10),
            Text('Sandali Planet Race · Isang sandali, isang hakbang.',
                style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.6))),
          ],
        ),
      ),
    );
  }

  Widget _podium(List<Racer> o) {
    Widget step(int place, double h) {
      if (place >= o.length) return const SizedBox(width: 96);
      final medal = ['🥇', '🥈', '🥉'][place];
      return SizedBox(
        width: 104,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PlanetAvatar(racer: o[place], size: place == 0 ? 76 : 60),
            const SizedBox(height: 4),
            Text(o[place].name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: place == 0 ? 18 : 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Container(
              height: h,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    [const Color(0xFFFFD66B), const Color(0xFFE4E8F0), const Color(0xFFF0A86A)][place],
                    [const Color(0xFFE0A21E), const Color(0xFF9EA6B8), const Color(0xFFB8682E)][place],
                  ],
                ),
              ),
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 6),
              child: Text(medal, style: const TextStyle(fontSize: 28)),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [step(1, 70), step(0, 100), step(2, 50)],
        ),
        if (o.length > 3) ...[
          const SizedBox(height: 10),
          Text('Then: ${[for (final (i, r) in o.skip(3).indexed) '${i + 4}. ${r.name}'].join('  ·  ')}',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75))),
        ],
      ],
    );
  }

  Widget _list(List<Racer> o) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, r) in o.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}.',
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                  PlanetAvatar(racer: r, size: 30),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                ],
              ),
            ),
        ],
      );

  Widget _teams() {
    final teams = RacePlan.teams(plan.order, teamCount);
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: [
        for (final (k, t) in teams.indexed)
          Container(
            width: 190,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _teamColors[k % _teamColors.length].withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _teamColors[k % _teamColors.length], width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Team ${k + 1}', style: TextStyle(color: _teamColors[k % _teamColors.length], fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(height: 6),
                for (final i in t)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      PlanetAvatar(racer: racers[i], size: 22),
                      const SizedBox(width: 6),
                      Expanded(child: Text(racers[i].name, overflow: TextOverflow.ellipsis)),
                    ]),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TrackPainter extends CustomPainter {
  final List<Racer> racers;
  final RacePlan plan;
  final double t; // race seconds
  final double clock; // total seconds (for twinkle)
  final bool showPlaces;
  _TrackPainter(this.racers, this.plan, this.t, this.clock, {this.showPlaces = false});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Space.
    canvas.drawRect(Offset.zero & size, Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [SandaliColors.navy, Color(0xFF241A63), Color(0xFF3A1E6E)],
      ).createShader(Offset.zero & size));
    final rnd = math.Random(11);
    for (var i = 0; i < 160; i++) {
      final o = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
      final tw = 0.4 + 0.6 * (0.5 + 0.5 * math.sin(clock * (1 + rnd.nextDouble() * 3) + i));
      // Parallax drift while racing.
      final dx = (o.dx - t * 18 * (0.3 + rnd.nextDouble())) % w;
      canvas.drawCircle(Offset(dx, o.dy), rnd.nextDouble() * 1.5 + 0.3, Paint()..color = Colors.white.withValues(alpha: 0.6 * tw));
    }

    final n = racers.length;
    final top = h * 0.16, bottom = h * 0.96;
    double depth(int i) => n == 1 ? 1 : i / (n - 1);
    double laneY(int i) {
      // Far lanes are closer together (perspective).
      final d = (i + 0.5) / n;
      return top + (bottom - top) * (0.55 * d + 0.45 * d * d);
    }

    double startX(double d) => w * 0.16 + (1 - d) * w * 0.07;
    double finishX(double d) => w * 0.90 - (1 - d) * w * 0.07;

    // Track surface (trapezoid).
    final track = Path()
      ..moveTo(startX(0) - 30, top - 10)
      ..lineTo(finishX(0) + 30, top - 10)
      ..lineTo(finishX(1) + 50, bottom + 6)
      ..lineTo(startX(1) - 50, bottom + 6)
      ..close();
    canvas.drawPath(track, Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white.withValues(alpha: 0.03), Colors.white.withValues(alpha: 0.09)],
      ).createShader(track.getBounds()));

    // Lane lines.
    for (var i = 0; i <= n; i++) {
      final y = i == n ? bottom : (i == 0 ? top : (laneY(i - 1) + laneY(i)) / 2);
      final d = i / n;
      canvas.drawLine(Offset(startX(d) - 20, y), Offset(finishX(d) + 20, y),
          Paint()
            ..color = SandaliColors.lavender.withValues(alpha: 0.12)
            ..strokeWidth = 1);
    }

    // Glowing finish line.
    final f0 = Offset(finishX(0), top - 10), f1 = Offset(finishX(1), bottom + 6);
    canvas.drawLine(f0, f1, Paint()
      ..color = SandaliColors.amber.withValues(alpha: 0.6)
      ..strokeWidth = 14
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    const checks = 24;
    for (var k = 0; k < checks; k++) {
      final a = Offset.lerp(f0, f1, k / checks)!, b = Offset.lerp(f0, f1, (k + 1) / checks)!;
      for (var col = 0; col < 2; col++) {
        final white = (k + col).isEven;
        final off = Offset(col * 6.0, 0);
        canvas.drawLine(a + off, b + off, Paint()
          ..color = white ? Colors.white : SandaliColors.navy
          ..strokeWidth = 6);
      }
    }

    final laneH = (bottom - top) / n;
    final nameStyle = TextStyle(fontSize: (laneH * 0.32).clamp(9, 15), fontWeight: FontWeight.w800, color: Colors.white);

    // Draw far lanes first so near planets overlap correctly.
    for (var i = 0; i < n; i++) {
      final d = depth(i);
      final s = 0.7 + 0.3 * d;
      final y = laneY(i);
      final p = plan.progress(i, t);
      final x0 = startX(d), x1 = finishX(d);
      final x = x0 + (x1 - x0) * p;
      final r = (math.min(laneH * 0.44, 30.0) * s).clamp(6.0, 30.0);
      final racer = racers[i];

      // Trail.
      if (p > 0.01) {
        final trail = Rect.fromLTRB(math.max(x0, x - w * 0.25), y - r * 0.45, x, y + r * 0.45);
        canvas.drawRRect(RRect.fromRectAndRadius(trail, Radius.circular(r)), Paint()
          ..shader = LinearGradient(colors: [Color(racer.color).withValues(alpha: 0), Color(racer.color).withValues(alpha: 0.55)])
              .createShader(trail));
      }
      // Name at the start.
      final tp = TextPainter(
        text: TextSpan(text: racer.name, style: nameStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: x0 - 12);
      tp.paint(canvas, Offset(x0 - tp.width - 10 - r * 0.2, y - tp.height / 2));

      // Shadow + planet (with a little bob).
      final bob = math.sin(clock * 6 + i) * r * 0.08;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y + r * 0.95), width: r * 1.6, height: r * 0.35),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.35)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.2));
      paintPlanet(canvas, Offset(x, y + bob), racer.style == PlanetStyle.ringed ? r * 0.75 : r, racer, spin: p * 3);

      // Place badge once the planet has crossed the line.
      if (t >= plan.finishTimes[i] && (showPlaces || plan.winner == i)) {
        final place = plan.placeOf(i);
        final br = (r * 0.55).clamp(8.0, 16.0);
        final c = Offset(x + r * 0.85, y - r * 0.85);
        final medal = const [Color(0xFFFFC94A), Color(0xFFD9DEE8), Color(0xFFE59A5B)];
        canvas.drawCircle(c, br, Paint()..color = place < 3 ? medal[place] : Colors.white);
        canvas.drawCircle(c, br, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = SandaliColors.navy);
        final lp = TextPainter(
          text: TextSpan(text: '${place + 1}', style: TextStyle(fontSize: br * 1.1, fontWeight: FontWeight.w900, color: SandaliColors.navy)),
          textDirection: TextDirection.ltr,
        )..layout();
        lp.paint(canvas, c - Offset(lp.width / 2, lp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(_TrackPainter o) => true;
}
