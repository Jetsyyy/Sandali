import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/engine.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../widgets/clay.dart';
import '../../widgets/owl.dart';
import '../../widgets/space_background.dart';

/// Full-screen ringing UI (shown over the lock screen on Android via the
/// activity's showWhenLocked/turnScreenOn flags + full-screen intent).
class RingingScreen extends ConsumerStatefulWidget {
  final RingEvent event;
  final int more;
  const RingingScreen({super.key, required this.event, this.more = 0});

  @override
  ConsumerState<RingingScreen> createState() => _RingingScreenState();
}

class _RingingScreenState extends ConsumerState<RingingScreen> {
  bool _solving = false;
  late (int, int, String) _problem = _newProblem();
  final _answer = TextEditingController();
  String? _error;

  static (int, int, String) _newProblem() {
    final r = Random();
    return r.nextBool() ? (r.nextInt(40) + 10, r.nextInt(40) + 10, '+') : (r.nextInt(8) + 3, r.nextInt(8) + 3, '×');
  }

  int get _expected => _problem.$3 == '+' ? _problem.$1 + _problem.$2 : _problem.$1 * _problem.$2;

  @override
  void didUpdateWidget(RingingScreen old) {
    super.didUpdateWidget(old);
    if (old.event.key != widget.event.key) {
      _solving = false;
      _problem = _newProblem();
      _answer.clear();
    }
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  void _stop() {
    if (widget.event.mathCheck && !_solving) {
      setState(() => _solving = true);
      return;
    }
    if (widget.event.mathCheck && int.tryParse(_answer.text.trim()) != _expected) {
      setState(() {
        _error = 'Not quite, try again!';
        _problem = _newProblem();
        _answer.clear();
      });
      return;
    }
    ref.read(engineProvider).stop(widget.event);
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(nowProvider);
    final e = widget.event;
    final use24 = ref.watch(use24hProvider(MediaQuery.alwaysUse24HourFormatOf(context)));
    final time = formatTimeOfDay(now.hour, now.minute, use24);
    final isTimer = e.kind == 'timer';

    return Material(
      color: Colors.transparent,
      child: SpaceBackground(
        forceDark: true,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: DefaultTextStyle(
                  style: const TextStyle(color: Colors.white),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(time,
                          style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w900, fontFeatures: tabular, color: Colors.white)),
                      const SizedBox(height: 8),
                      OwlMascot(mood: isTimer ? OwlMood.celebrating : OwlMood.ringing, size: 220),
                      const SizedBox(height: 12),
                      Text(isTimer ? '⏳ Timer done' : '⏰ Alarm',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: SandaliColors.amber)),
                      const SizedBox(height: 4),
                      Text(e.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white)),
                      Text(e.subtitle, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.8))),
                      if (widget.more > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('+${widget.more} more ringing', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      const SizedBox(height: 28),
                      if (_solving) ...[
                        Text('Solve to stop: ${_problem.$1} ${_problem.$3} ${_problem.$2} = ?',
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white)),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _answer,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white),
                          decoration: InputDecoration(errorText: _error, hintText: 'Answer', fillColor: Colors.white.withValues(alpha: 0.1)),
                          onSubmitted: (_) => _stop(),
                        ),
                        const SizedBox(height: 16),
                      ],
                      ClayButton(
                        label: _solving ? 'Check answer' : 'Stop',
                        icon: Icons.stop_circle_rounded,
                        color: SandaliColors.coral,
                        height: 72,
                        expand: true,
                        onPressed: _stop,
                      ),
                      const SizedBox(height: 16),
                      if (e.canSnooze)
                        ClayButton(
                          label: 'Snooze ${e.snoozeMin} min',
                          icon: Icons.snooze_rounded,
                          color: SandaliColors.lavender,
                          height: 64,
                          expand: true,
                          onPressed: () => ref.read(engineProvider).snooze(e),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
