import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio.dart';
import '../../core/models.dart';
import '../../core/owl_talk.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/owl.dart';
import '../countdowns/countdowns.dart';
import '../progress/progress.dart';
import '../timers/timer_editor.dart';

/// The mascot you can talk to: tap it and it hops, hoots softly and answers
/// in a speech bubble with something that fits the moment.
class TalkingOwl extends ConsumerStatefulWidget {
  final OwlMood mood;
  final double size;
  const TalkingOwl({super.key, this.mood = OwlMood.idle, this.size = 160});

  @override
  ConsumerState<TalkingOwl> createState() => _TalkingOwlState();
}

class _TalkingOwlState extends ConsumerState<TalkingOwl> with TickerProviderStateMixin {
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  late final _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
  late final _bubbleIn = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  Timer? _typer, _hide, _moodReset;
  OwlLine? _line;
  final _shown = ValueNotifier<String>('');
  int _taps = 0;
  DateTime _lastTap = DateTime(2000);
  bool _excited = false;
  bool _openRight = true;
  bool _openUp = true;

  @override
  void dispose() {
    _typer?.cancel();
    _hide?.cancel();
    _moodReset?.cancel();
    _hop.dispose();
    _bubbleIn.dispose();
    _shown.dispose();
    super.dispose();
  }

  OwlContext _context() {
    final now = DateTime.now();
    final timers = ref.read(timersProvider);
    final running = timers.where((t) => t.isRunning).toList()
      ..sort((a, b) => a.remaining(now).compareTo(b.remaining(now)));
    final stats = ref.read(statsProvider);
    final settings = ref.read(settingsProvider);
    final events = ref.read(countdownsProvider).where((c) => c.daysLeft(now) >= 0).toList();
    final r = running.isEmpty ? null : running.first;
    return OwlContext(
      now: now,
      runningLabel: r?.label,
      runningLeft: r?.remaining(now),
      onBreak: r != null && r.isPomodoro && r.phase != PomodoroPhase.focus,
      streakDays: stats.streakDays,
      todayMin: stats.todaySeconds ~/ 60,
      goalMin: settings.dailyGoalMin,
      level: stats.level,
      nextEvent: events.isEmpty ? null : events.first.title,
      nextEventDays: events.isEmpty ? null : events.first.daysLeft(now),
      taps: _taps,
    );
  }

  void _talk() {
    final now = DateTime.now();
    _taps = now.difference(_lastTap).inSeconds < 12 ? _taps + 1 : 1;
    _lastTap = now;
    final line = OwlTalk.pick(_context(), previous: _line?.text);

    // Decide which way the bubble opens so it stays on screen.
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final center = box.localToGlobal(box.size.center(Offset.zero));
      _openRight = center.dx < MediaQuery.sizeOf(context).width / 2;
      // Room for the bubble above the owl's head? Otherwise open below it.
      final top = box.localToGlobal(Offset.zero).dy + box.size.height * 0.2;
      _openUp = top > 200 + MediaQuery.paddingOf(context).top;
    }

    _hop.forward(from: 0);
    if (_taps == 1) SandaliAudio.instance.effect(BuiltinSound.hoot, volume: 0.22);
    _shown.value = '';
    setState(() {
      _line = line;
      _excited = true;
    });
    _portal.show();
    _bubbleIn.forward(from: 0);
    SemanticsService.sendAnnouncement(View.of(context), line.text, Directionality.of(context));

    // Typewriter effect, driven by elapsed time so slow devices don't lag.
    _typer?.cancel();
    final chars = line.text.characters.toList();
    final started = DateTime.now();
    _typer = Timer.periodic(const Duration(milliseconds: 30), (t) {
      if (!mounted) return t.cancel();
      final i = math.min(chars.length, DateTime.now().difference(started).inMilliseconds ~/ 12 + 1);
      _shown.value = chars.take(i).join();
      if (i >= chars.length) t.cancel();
    });
    _moodReset?.cancel();
    _moodReset = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _excited = false);
    });
    _hide?.cancel();
    _hide = Timer(Duration(milliseconds: 4500 + 45 * line.text.length), _dismiss);
  }

  Future<void> _dismiss() async {
    _hide?.cancel();
    if (!_portal.isShowing) return;
    await _bubbleIn.reverse();
    if (mounted && _portal.isShowing) _portal.hide();
  }

  void _act(OwlAction a) {
    _dismiss();
    switch (a) {
      case OwlAction.startFocus:
        showTimerEditor(context, seconds: 25 * 60);
      case OwlAction.openProgress:
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProgressScreen()));
      case OwlAction.addCountdown:
        showCountdownEditor(context, ref);
    }
  }

  Alignment get _anchor => switch ((_openRight, _openUp)) {
        (true, true) => Alignment.bottomLeft,
        (false, true) => Alignment.bottomRight,
        (true, false) => Alignment.topLeft,
        (false, false) => Alignment.topRight,
      };

  static String _actionLabel(OwlAction a) => switch (a) {
        OwlAction.startFocus => 'Start 25 min',
        OwlAction.openProgress => 'See my progress',
        OwlAction.addCountdown => 'Add a countdown',
      };

  @override
  Widget build(BuildContext context) {
    final mood = _excited && widget.mood == OwlMood.idle ? OwlMood.celebrating : widget.mood;
    final maxW = math.min(280.0, MediaQuery.sizeOf(context).width - 40);
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (_) => Stack(
          children: [
            // Tap anywhere else to close the bubble.
            Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: _dismiss)),
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: Alignment(_openRight ? 0.35 : -0.35, _openUp ? -0.55 : 0.75),
              followerAnchor: _anchor,
              child: Align(
                alignment: _anchor,
                widthFactor: 1,
                heightFactor: 1,
                child: ScaleTransition(
                  alignment: _anchor,
                  scale: CurvedAnimation(parent: _bubbleIn, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn),
                  child: FadeTransition(
                    opacity: _bubbleIn,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxW),
                      child: ValueListenableBuilder<String>(
                        valueListenable: _shown,
                        builder: (_, shown, _) => _Bubble(
                        tailLeft: _openRight,
                        tailUp: !_openUp,
                        text: shown,
                        fullText: _line?.text ?? '',
                        action: _line?.action == null ? null : _actionLabel(_line!.action!),
                        onAction: _line?.action == null ? null : () => _act(_line!.action!),
                        onTap: _talk,
                      ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        child: Semantics(
          button: true,
          label: 'Talk to the owl',
          excludeSemantics: true,
          onTap: _talk,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: _talk,
              child: AnimatedBuilder(
                animation: _hop,
                builder: (_, child) {
                  final v = _hop.value;
                  final jump = math.sin(v * math.pi) * widget.size * 0.08;
                  final squash = 1 + 0.06 * math.sin(v * math.pi * 2) * (1 - v);
                  final tilt = math.sin(v * math.pi * 3) * 0.08 * (1 - v);
                  return Transform.translate(
                    offset: Offset(0, -jump),
                    child: Transform.rotate(
                      angle: tilt,
                      child: Transform.scale(scaleX: 2 - squash, scaleY: squash, child: child),
                    ),
                  );
                },
                child: OwlMascot(mood: mood, size: widget.size),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final bool tailLeft, tailUp;
  final String text, fullText;
  final String? action;
  final VoidCallback? onAction;
  final VoidCallback onTap;
  const _Bubble({
    required this.tailLeft,
    required this.tailUp,
    required this.text,
    required this.fullText,
    required this.action,
    required this.onAction,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF2E2680) : Colors.white;
    final fg = dark ? Colors.white : SandaliColors.navy;
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: EdgeInsets.only(bottom: tailUp ? 0 : 14, top: tailUp ? 14 : 0),
        child: CustomPaint(
          painter: _BubblePainter(bg, tailLeft, tailUp),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onTap,
                  child: Stack(
                    children: [
                      // Reserve the full size so the bubble doesn't jump while typing.
                      Opacity(opacity: 0, child: Text(fullText, style: _style(fg))),
                      Text(text, style: _style(fg)),
                    ],
                  ),
                ),
                if (action != null) ...[
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: onAction,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: Text(action!),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: SandaliColors.purple,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static TextStyle _style(Color c) => TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 15, height: 1.35);
}

class _BubblePainter extends CustomPainter {
  final Color color;
  final bool tailLeft, tailUp;
  _BubblePainter(this.color, this.tailLeft, this.tailUp);

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(22));
    final tx = tailLeft ? 26.0 : size.width - 26;
    // Tail points from the bubble edge toward the owl (down, or up when the
    // bubble opens below it).
    final edge = tailUp ? 2.0 : size.height - 2;
    final dir = tailUp ? -1.0 : 1.0;
    final side = tailLeft ? -1.0 : 1.0;
    final tail = Path()
      ..moveTo(tx - 10, edge)
      ..quadraticBezierTo(tx + 14 * side, edge + 18 * dir, tx + 18 * side, edge + 16 * dir)
      ..quadraticBezierTo(tx + 2 * -side, edge + 10 * dir, tx + 10, edge)
      ..close();
    final shape = Path()
      ..addRRect(r)
      ..addPath(tail, Offset.zero);
    canvas.drawShadow(shape, Colors.black, 8, false);
    canvas.drawPath(shape, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BubblePainter o) => o.color != color || o.tailLeft != tailLeft || o.tailUp != tailUp;
}
