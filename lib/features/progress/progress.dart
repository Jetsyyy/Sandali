import 'dart:math' as math;

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio.dart';
import '../../core/engine.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/stats.dart';
import '../../core/theme.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/space_background.dart';
import '../../widgets/confetti.dart';
import '../owl/talking_owl.dart';
import '../../widgets/owl.dart';

String shortMinutes(int seconds) {
  final m = seconds ~/ 60;
  if (m < 60) return '${m}m';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '${h}h' : '${h}h ${r}m';
}

/// Level badge + XP bar + streak + daily goal ring. Sits in the home header.
class LevelStrip extends ConsumerWidget {
  const LevelStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(statsProvider);
    final goal = ref.watch(settingsProvider.select((x) => x.dailyGoalMin));
    final goalP = (s.todaySeconds / (goal * 60)).clamp(0.0, 1.0);
    final dark = Theme.of(context).brightness == Brightness.dark;
    void open() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProgressScreen()));
    return Semantics(
      container: true,
      button: true,
      onTap: open,
      label: 'Level ${s.level}, ${s.rank}. ${s.xpIntoLevel} of ${s.xpForNextLevel} XP. '
          '${s.streakDays} day streak. ${shortMinutes(s.todaySeconds)} of $goal minute daily goal. Open progress.',
      excludeSemantics: true,
      child: Clay(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        onTap: open,
        child: Row(
          children: [
            _LevelBadge(level: s.level, size: 46),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(s.rank,
                            overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                      ),
                      const SizedBox(width: 6),
                      Text('${s.xpIntoLevel}/${s.xpForNextLevel} XP',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: dark ? Colors.white60 : Colors.black54)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _XpBar(progress: s.levelProgress),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _StreakFlame(days: s.streakDays),
            const SizedBox(width: 8),
            _GoalRing(progress: goalP, label: shortMinutes(s.todaySeconds), size: 48),
          ],
        ),
      ),
    );
  }
}

class _LevelBadge extends StatelessWidget {
  final int level;
  final double size;
  const _LevelBadge({required this.level, required this.size});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            center: Alignment(-0.3, -0.4),
            colors: [Color(0xFFFFE08A), SandaliColors.amber, Color(0xFFD98A1E)],
            stops: [0, 0.6, 1],
          ),
          boxShadow: [
            BoxShadow(color: SandaliColors.amber.withValues(alpha: 0.5), blurRadius: 10, offset: const Offset(0, 3)),
          ],
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('LV', style: TextStyle(fontSize: size * 0.18, fontWeight: FontWeight.w900, color: SandaliColors.navy, height: 1)),
            Text('$level',
                style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.w900, color: SandaliColors.navy, height: 1.05)),
          ],
        ),
      );
}

class _XpBar extends StatelessWidget {
  final double progress;
  const _XpBar({required this.progress});
  @override
  Widget build(BuildContext context) => Container(
        height: 12,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress.clamp(0.02, 1.0)),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => FractionallySizedBox(
              widthFactor: v,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: const LinearGradient(colors: [SandaliColors.purple, SandaliColors.lavender]),
                  boxShadow: [BoxShadow(color: SandaliColors.purple.withValues(alpha: 0.5), blurRadius: 6)],
                ),
              ),
            ),
          ),
        ),
      );
}

class _StreakFlame extends StatelessWidget {
  final int days;
  const _StreakFlame({required this.days});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: days == 0 ? 'Finish a focus timer today to start a streak' : '$days-day streak',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(opacity: days == 0 ? 0.35 : 1, child: const Text('🔥', style: TextStyle(fontSize: 22))),
            Text('$days', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, height: 1)),
          ],
        ),
      );
}

class _GoalRing extends StatelessWidget {
  final double progress;
  final String label;
  final double size;
  const _GoalRing({required this.progress, required this.label, required this.size});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: progress),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, v, _) => CustomPaint(
            painter: _RingPainter(v, Theme.of(context).brightness == Brightness.dark),
            child: Center(
              child: progress >= 1
                  ? const Text('✅', style: TextStyle(fontSize: 18))
                  : Text(label, style: TextStyle(fontSize: size * 0.2, fontWeight: FontWeight.w900)),
            ),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double v;
  final bool dark;
  _RingPainter(this.v, this.dark);
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 - 4;
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: 0.12));
    if (v <= 0) return;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * v, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(colors: [SandaliColors.mint, SandaliColors.sky, SandaliColors.mint])
          .createShader(Rect.fromCircle(center: c, radius: r)));
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.dark != dark;
}

/// Full progress page: level, stats, week chart, daily goal, badges.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(statsProvider);
    final goal = ref.watch(settingsProvider.select((x) => x.dailyGoalMin));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final card = dark ? const Color(0xFF2B2370) : const Color(0xFFF1ECFF);
    final unlocked = allBadges.where((b) => s.badges.contains(b.id)).length;

    return SpaceBackground(
      child: Scaffold(
      appBar: AppBar(title: const Text('Your progress')),
      body: PageBody(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          children: [
            Clay(
              color: card,
              child: Row(
                children: [
                  TalkingOwl(mood: s.todaySeconds >= goal * 60 ? OwlMood.celebrating : OwlMood.idle, size: 110),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          _LevelBadge(level: s.level, size: 54),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(s.rank, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
                              Text('${s.totalXp} XP total', style: const TextStyle(fontWeight: FontWeight.w600)),
                            ]),
                          ),
                        ]),
                        const SizedBox(height: 12),
                        _XpBar(progress: s.levelProgress),
                        const SizedBox(height: 6),
                        Text('${s.xpForNextLevel - s.xpIntoLevel} XP to level ${s.level + 1} · '
                            'next rank: ${FocusStats.rankFor(_nextRankLevel(s.level))}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionTitle('Stats'),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth > 560 ? 4 : 2;
              final w = (c.maxWidth - (cols - 1) * 12) / cols;
              Widget tile(String emoji, String value, String label) => SizedBox(
                    width: w,
                    child: Clay(
                      radius: 22,
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(emoji, style: const TextStyle(fontSize: 22)),
                        const SizedBox(height: 4),
                        Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontFeatures: tabular)),
                        Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                      ]),
                    ),
                  );
              return Wrap(spacing: 12, runSpacing: 12, children: [
                tile('🔥', '${s.streakDays} days', 'Current streak'),
                tile('🏅', '${s.bestStreak} days', 'Best streak'),
                tile('⏱️', shortMinutes(s.totalSeconds), 'Total focus'),
                tile('✅', '${s.totalSessions}', 'Sessions finished'),
              ]);
            }),
            SectionTitle('Daily goal: $goal min',
                trailing: Text('${shortMinutes(s.todaySeconds)} today', style: const TextStyle(fontWeight: FontWeight.w800))),
            Clay(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Column(
                children: [
                  Slider(
                    value: goal.toDouble(),
                    min: 15,
                    max: 480,
                    divisions: 31,
                    label: shortMinutes(goal * 60),
                    semanticFormatterCallback: (v) => '${v.round()} minutes',
                    onChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(dailyGoalMin: v.round())),
                  ),
                  _WeekChart(last7: s.last7Seconds, goalSec: goal * 60),
                ],
              ),
            ),
            SectionTitle('Badges ($unlocked/${allBadges.length})'),
            LayoutBuilder(builder: (context, c) {
              final cols = math.max(2, (c.maxWidth / 170).floor());
              final w = (c.maxWidth - (cols - 1) * 12) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (i, b) in allBadges.indexed)
                    SizedBox(width: w, child: _BadgeTile(badge: b, unlocked: s.badges.contains(b.id)))
                        .animate()
                        .fadeIn(delay: (30 * i).ms)
                        .scale(begin: const Offset(0.9, 0.9)),
                ],
              );
            }),
            const SizedBox(height: 16),
            Text(
              'How XP works: 1 XP per focused minute, +10 XP for each finished session of 5 min or more, '
              '+5 XP for getting up on time (dismissing an alarm without snoozing). Breaks don\'t count.',
              style: TextStyle(fontSize: 12, color: dark ? Colors.white60 : Colors.black54),
            ),
          ],
        ),
      ),
      ),
    );
  }

  static int _nextRankLevel(int level) {
    for (final l in const [3, 6, 10, 15, 22, 30]) {
      if (level < l) return l;
    }
    return level;
  }
}

class _WeekChart extends StatelessWidget {
  final List<int> last7;
  final int goalSec;
  const _WeekChart({required this.last7, required this.goalSec});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final maxV = math.max(goalSec, last7.fold<int>(0, math.max)).toDouble();
    const names = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: SizedBox(
        height: 140,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Semantics(
                  label: '${shortMinutes(last7[i])} ${i == 6 ? 'today' : ''}',
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(last7[i] == 0 ? '' : shortMinutes(last7[i]),
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: last7[i] / maxV),
                        duration: Duration(milliseconds: 600 + 60 * i),
                        curve: Curves.easeOutBack,
                        builder: (_, v, _) => Container(
                          height: math.max(4, 96 * v),
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: last7[i] >= goalSec
                                  ? [SandaliColors.mint, const Color(0xFFB8F5DC)]
                                  : [SandaliColors.purple, SandaliColors.lavender],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(names[now.subtract(Duration(days: 6 - i)).weekday - 1],
                          style: TextStyle(fontWeight: i == 6 ? FontWeight.w900 : FontWeight.w600)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  final AchievementBadge badge;
  final bool unlocked;
  const _BadgeTile({required this.badge, required this.unlocked});
  @override
  Widget build(BuildContext context) => Semantics(
        label: '${badge.title}, ${unlocked ? 'unlocked' : 'locked'}. ${badge.how}',
        excludeSemantics: true,
        child: Clay(
          radius: 22,
          padding: const EdgeInsets.all(12),
          color: unlocked ? null : Colors.grey.withValues(alpha: 0.18),
          gloss: unlocked,
          child: Column(
            children: [
              Opacity(
                opacity: unlocked ? 1 : 0.3,
                child: Text(unlocked ? badge.emoji : '🔒', style: const TextStyle(fontSize: 34)),
              ),
              const SizedBox(height: 4),
              Text(badge.title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 2),
              Text(badge.how, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      );
}

/// Watches stats and celebrates level-ups and new badges right after a session.
class ProgressCelebrations extends ConsumerStatefulWidget {
  final Widget child;
  const ProgressCelebrations({super.key, required this.child});
  @override
  ConsumerState<ProgressCelebrations> createState() => _ProgressCelebrationsState();
}

class _ProgressCelebrationsState extends ConsumerState<ProgressCelebrations> {
  bool _fresh(List<HistoryEntry> h) => h.isNotEmpty && DateTime.now().difference(h.first.at).inMinutes.abs() < 2;

  @override
  Widget build(BuildContext context) {
    ref.listen<FocusStats>(statsProvider, (prev, next) {
      if (prev == null || !_fresh(ref.read(historyProvider))) return;
      final newBadges = allBadges.where((b) => next.badges.contains(b.id) && !prev.badges.contains(b.id)).toList();
      if (next.level > prev.level) {
        _celebrate(next, newBadges);
      } else if (newBadges.isNotEmpty) {
        toast(context, '${newBadges.first.emoji} Badge unlocked: ${newBadges.first.title}');
      } else if (prev.todaySeconds < ref.read(settingsProvider).dailyGoalMin * 60 &&
          next.todaySeconds >= ref.read(settingsProvider).dailyGoalMin * 60) {
        toast(context, '🎯 Daily goal reached! Galing!');
      }
    });
    return widget.child;
  }

  void _celebrate(FocusStats s, List<AchievementBadge> badges) {
    if (ref.read(ringProvider).isNotEmpty) {
      // Don't cover the ringing screen; show a toast instead.
      toast(context, '⭐ Level up! You are now level ${s.level} (${s.rank})');
      return;
    }
    SandaliAudio.instance.effect(BuiltinSound.chime, volume: 0.5);
    showDialog(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            const Positioned.fill(child: Confetti(active: true)),
            Clay(
              color: const Color(0xFF2B2370),
              child: DefaultTextStyle(
                style: const TextStyle(color: Colors.white),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const OwlMascot(mood: OwlMood.celebrating, size: 120),
                    const Text('LEVEL UP!', style: TextStyle(color: SandaliColors.amber, fontWeight: FontWeight.w900, letterSpacing: 3, fontSize: 18)),
                    const SizedBox(height: 8),
                    _LevelBadge(level: s.level, size: 84).animate().scale(begin: const Offset(0.3, 0.3), curve: Curves.elasticOut, duration: 900.ms),
                    const SizedBox(height: 10),
                    Text(s.rank, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white)),
                    for (final b in badges)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('${b.emoji} New badge: ${b.title}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: SandaliColors.mint)),
                      ),
                    const SizedBox(height: 16),
                    ClayButton(label: 'Yay!', icon: Icons.celebration_rounded, color: SandaliColors.amber, onPressed: () => Navigator.pop(d)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
