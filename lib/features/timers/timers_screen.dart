import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/engine.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../widgets/clay.dart';
import '../../widgets/clock_ring.dart';
import '../../widgets/common.dart';
import '../../widgets/owl.dart';
import 'history_screen.dart';
import 'timer_detail.dart';
import 'timer_editor.dart';

/// Mascot mood derived from app state.
final owlMoodProvider = Provider<OwlMood>((ref) {
  if (ref.watch(ringProvider).isNotEmpty) return OwlMood.ringing;
  final timers = ref.watch(timersProvider);
  final running = timers.where((t) => t.isRunning).toList();
  if (running.any((t) => t.isPomodoro && t.phase != PomodoroPhase.focus)) return OwlMood.sleeping;
  if (running.isNotEmpty) return OwlMood.focused;
  final now = DateTime.now();
  final justDone = timers.any((t) =>
      t.status == TimerStatus.finished && t.finishedAt != null && now.difference(t.finishedAt!).inMinutes < 2);
  if (justDone) return OwlMood.celebrating;
  return OwlMood.idle;
});

class TimersScreen extends ConsumerWidget {
  const TimersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timers = ref.watch(timersProvider);
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final mood = ref.watch(owlMoodProvider);

    final header = _Header(mood: mood);
    final quick = _QuickStart();
    final list = timers.isEmpty
        ? const _EmptyTimers()
        : LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth > 760 ? 2 : 1;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final (i, t) in timers.reversed.indexed)
                  SizedBox(
                    width: (c.maxWidth - (cols - 1) * 16) / cols,
                    child: TimerCard(timer: t).animate().fadeIn(delay: (40 * i).ms).moveY(begin: 10, end: 0),
                  ),
              ],
            );
          });

    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Timers'),
          actions: [
            IconButton(
              tooltip: 'History',
              icon: const Icon(Icons.insights_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
            ),
            const SizedBox(width: 8),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'newTimer',
          backgroundColor: SandaliColors.purple,
          foregroundColor: Colors.white,
          onPressed: () => showTimerEditor(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New timer', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: PageBody(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 340,
                      child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 8, 100), children: [header, quick]),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(12, 0, 20, 100),
                        children: [const NoticesBanner(), const SectionTitle('Your timers'), list],
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                  children: [
                    const NoticesBanner(),
                    header,
                    quick,
                    if (timers.isNotEmpty) const SectionTitle('Your timers'),
                    list,
                  ],
                ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  final OwlMood mood;
  const _Header({required this.mood});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final history = ref.watch(historyProvider);
    final today = startOfDay(now);
    final focusedToday = history
        .where((e) => e.kind == HistoryKind.timer && e.status == HistoryStatus.completed && !e.at.isBefore(today))
        .fold<int>(0, (a, e) => a + e.seconds);
    final msg = switch (mood) {
      OwlMood.focused => 'Focus mode. I\'m keeping time for you.',
      OwlMood.sleeping => 'Break time, rest your eyes.',
      OwlMood.celebrating => 'Tapos na! Great job!',
      OwlMood.ringing => 'Time\'s up!',
      OwlMood.idle => 'What will you focus on?',
    };
    return Clay(
      padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
      color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2B2370) : const Color(0xFFF1ECFF),
      child: Row(
        children: [
          OwlMascot(mood: mood, size: 128),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greeting(now), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
                const SizedBox(height: 4),
                Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: SandaliColors.amber.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('Today: ${humanDuration(Duration(seconds: focusedToday)).replaceAll('less than a minute', '0 min')} focused',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickStart extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presets = ref.watch(presetsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Quick start'),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.35,
          children: [
            for (final (i, m) in builtinPresetMinutes.indexed)
              Clay(
                padding: EdgeInsets.zero,
                radius: 22,
                color: [
                  const Color(0xFF8E7BFF),
                  SandaliColors.sky,
                  SandaliColors.mint,
                  SandaliColors.coral,
                  SandaliColors.amber,
                  const Color(0xFFB38CFF),
                ][i],
                onTap: () => showTimerEditor(context, seconds: m * 60),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$m', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: SandaliColors.navy)),
                    const Text('min', style: TextStyle(fontWeight: FontWeight.w800, color: SandaliColors.navy)),
                  ]),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Text('🍅'),
              label: const Text('Pomodoro'),
              onPressed: () => showTimerEditor(context, pomodoro: true, label: 'Study session'),
            ),
            for (final p in presets)
              ActionChip(
                avatar: const Icon(Icons.star_rounded, size: 18, color: SandaliColors.amber),
                label: Text(p.label),
                onPressed: () => showTimerEditor(context, seconds: p.seconds, label: p.label),
              ),
          ],
        ),
      ],
    );
  }
}

class _EmptyTimers extends StatelessWidget {
  const _EmptyTimers();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            const ClockRing(remaining: 0.72, size: 170, child: Text('🦉', style: TextStyle(fontSize: 44))),
            const SizedBox(height: 16),
            Text('No timers yet', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('Tap a quick start or "New timer". You can run several at once.', textAlign: TextAlign.center),
          ],
        ),
      );
}

class TimerCard extends ConsumerWidget {
  final TimerItem timer;
  const TimerCard({super.key, required this.timer});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    final n = ref.read(timersProvider.notifier);
    final t = timer;
    final rem = t.remaining(now);
    final frac = t.durationSec == 0 ? 0.0 : (rem.inMilliseconds / 1000 / t.durationSec);
    final status = switch (t.status) {
      TimerStatus.running => 'Ends ${formatDateTime(t.endAt!, ref.watch(settingsProvider).clock == ClockPref.h24)}',
      TimerStatus.paused => 'Paused',
      TimerStatus.idle => t.isPomodoro ? 'Ready · ${t.phaseLabel}' : 'Ready',
      TimerStatus.ringing => 'Ringing!',
      TimerStatus.finished => 'Done ✓',
    };
    final done = t.status == TimerStatus.finished || t.status == TimerStatus.ringing;

    return Clay(
      padding: const EdgeInsets.all(14),
      onTap: () {
        ref.read(focusedTimerProvider.notifier).set(t.id);
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => TimerDetailScreen(id: t.id)));
      },
      child: Column(
        children: [
          Row(
            children: [
              Hero(
                tag: 'ring-${t.id}',
                child: ClockRing(
                  remaining: done ? 0 : frac,
                  size: 84,
                  tilt: false,
                  child: Text(t.isPomodoro ? '🍅' : (done ? '✓' : '⏳'), style: const TextStyle(fontSize: 22)),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.displayLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(formatClock(rem),
                        style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, fontFeatures: tabular, height: 1.15)),
                    Text(status, style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (v) async {
                  if (v == 'delete') n.delete(t.id);
                  if (v == 'rename') {
                    final c = TextEditingController(text: t.label);
                    final name = await showDialog<String>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: const Text('Rename timer'),
                        content: TextField(controller: c, autofocus: true),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
                        ],
                      ),
                    );
                    if (name != null && name.trim().isNotEmpty) n.edit(t.id, label: name.trim());
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              ClayIconButton(
                tooltip: t.isRunning ? 'Pause' : (done ? 'Restart' : (t.status == TimerStatus.paused ? 'Resume' : 'Start')),
                icon: t.isRunning ? Icons.pause_rounded : (done ? Icons.replay_rounded : Icons.play_arrow_rounded),
                color: t.isRunning ? SandaliColors.amber : SandaliColors.purple,
                onPressed: () => n.toggle(t.id),
              ),
              ClayIconButton(tooltip: 'Reset', icon: Icons.restart_alt_rounded, onPressed: () => n.reset(t.id)),
              ClayIconButton(tooltip: 'Add 1 minute', icon: Icons.more_time_rounded, onPressed: () => n.addMinute(t.id)),
            ],
          ),
        ],
      ),
    );
  }
}
