import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../widgets/ambient_card.dart';
import '../../widgets/clay.dart';
import '../../widgets/clock_ring.dart';
import '../../widgets/sound_picker.dart';
import '../../widgets/space_background.dart';
import '../owl/talking_owl.dart';
import 'timers_screen.dart';

/// Big, focused view of one timer with the 3D clock ring.
class TimerDetailScreen extends ConsumerWidget {
  final String id;
  const TimerDetailScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    final timers = ref.watch(timersProvider);
    final t = timers.where((x) => x.id == id).firstOrNull;
    if (t == null) {
      return const Scaffold(body: Center(child: Text('Timer removed')));
    }
    final n = ref.read(timersProvider.notifier);
    final rem = t.remaining(now);
    final done = t.status == TimerStatus.finished || t.status == TimerStatus.ringing;
    final frac = t.durationSec == 0 || done ? 0.0 : rem.inMilliseconds / 1000 / t.durationSec;
    final size = (MediaQuery.sizeOf(context).shortestSide * 0.78).clamp(220.0, 440.0);
    final customs = ref.watch(soundsProvider);

    return SpaceBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text(t.isPomodoro ? 'Pomodoro' : 'Timer')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  children: [
                    Text(t.displayLabel,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                    if (t.isPomodoro)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('🍅 ${t.cycle} focus session${t.cycle == 1 ? '' : 's'} done',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    const SizedBox(height: 20),
                    Hero(
                      tag: 'ring-${t.id}',
                      child: ClockRing(
                        remaining: frac,
                        size: size,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TalkingOwl(mood: ref.watch(owlMoodProvider), size: size * 0.32),
                            FittedBox(
                              child: Text(formatClock(rem),
                                  style: TextStyle(
                                      fontSize: size * 0.17, fontWeight: FontWeight.w900, fontFeatures: tabular)),
                            ),
                            Text(
                              t.isRunning
                                  ? 'ends ${formatDateTime(t.endAt!, ref.watch(settingsProvider).clock == ClockPref.h24)}'
                                  : t.status.name,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ClayIconButton(tooltip: 'Reset (R)', icon: Icons.restart_alt_rounded, size: 64, onPressed: () => n.reset(t.id)),
                        ClayIconButton(
                          tooltip: t.isRunning ? 'Pause (Space)' : 'Start (Space)',
                          icon: t.isRunning ? Icons.pause_rounded : (done ? Icons.replay_rounded : Icons.play_arrow_rounded),
                          color: t.isRunning ? SandaliColors.amber : SandaliColors.purple,
                          size: 88,
                          onPressed: () => n.toggle(t.id),
                        ),
                        ClayIconButton(tooltip: '+1 minute', icon: Icons.more_time_rounded, size: 64, onPressed: () => n.addMinute(t.id)),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Clay(
                      padding: EdgeInsets.zero,
                      onTap: () async {
                        final r = await pickSound(context, current: t.soundRef);
                        if (r != null) n.edit(t.id, soundRef: r);
                      },
                      child: ListTile(
                        minTileHeight: 60,
                        leading: const Icon(Icons.music_note_rounded),
                        title: const Text('Sound', style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(soundTitle(t.soundRef, customs)),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const AmbientCard(compact: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
