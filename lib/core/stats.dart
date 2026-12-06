import 'dart:math' as math;

import 'models.dart';

/// Owl levels, XP, streaks and badges, all derived from history so they stay
/// correct after a backup import and never drift out of sync.
///
/// XP rules (simple enough to explain on screen):
///   * 1 XP per focused minute (timer that ran to the end; breaks don't count)
///   * +10 XP per finished focus session of 5 min or more
///   * +5 XP for dismissing an alarm without snoozing ("up on time")
class FocusStats {
  final int totalXp;
  final int level;
  final int xpIntoLevel;
  final int xpForNextLevel;
  final int todaySeconds;
  final int todaySessions;
  final int streakDays;
  final int bestStreak;
  final int totalSeconds;
  final int totalSessions;
  final List<int> last7Seconds; // oldest → today
  final Set<String> badges;

  const FocusStats({
    required this.totalXp,
    required this.level,
    required this.xpIntoLevel,
    required this.xpForNextLevel,
    required this.todaySeconds,
    required this.todaySessions,
    required this.streakDays,
    required this.bestStreak,
    required this.totalSeconds,
    required this.totalSessions,
    required this.last7Seconds,
    required this.badges,
  });

  double get levelProgress => xpForNextLevel == 0 ? 0 : xpIntoLevel / xpForNextLevel;

  String get rank => rankFor(level);

  static String rankFor(int level) => switch (level) {
        < 3 => 'Owlet',
        < 6 => 'Fledgling',
        < 10 => 'Night Watcher',
        < 15 => 'Wise Owl',
        < 22 => 'Star Navigator',
        < 30 => 'Moon Keeper',
        _ => 'Time Sage',
      };

  /// XP needed to go from [level] to level + 1 (grows slowly).
  static int xpToNext(int level) => 60 + 25 * (level - 1);

  static (int level, int into, int need) levelFor(int xp) {
    var level = 1;
    var left = xp;
    while (left >= xpToNext(level)) {
      left -= xpToNext(level);
      level++;
    }
    return (level, left, xpToNext(level));
  }

  static bool isFocus(HistoryEntry e) =>
      e.kind == HistoryKind.timer &&
      e.status == HistoryStatus.completed &&
      !e.label.endsWith(' · Short break') &&
      !e.label.endsWith(' · Long break');

  // Calendar day as a UTC date, so day arithmetic is exact (no DST surprises).
  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static FocusStats compute(List<HistoryEntry> history, DateTime now) {
    var xp = 0;
    var totalSec = 0;
    var sessions = 0;
    final perDay = <DateTime, int>{};
    final badges = <String>{};
    final today = _day(now);
    var todaySec = 0, todaySessions = 0;
    final last7 = List<int>.filled(7, 0);

    for (final e in history) {
      if (e.kind == HistoryKind.alarm) {
        if (e.status == HistoryStatus.dismissed) {
          xp += 5;
          if (e.at.hour < 7) badges.add('early_alarm');
        }
        continue;
      }
      if (!isFocus(e)) continue;
      final mins = e.seconds ~/ 60;
      xp += mins;
      if (e.seconds >= 300) xp += 10;
      totalSec += e.seconds;
      sessions++;
      final d = _day(e.at);
      perDay[d] = (perDay[d] ?? 0) + e.seconds;
      if (d == today) {
        todaySec += e.seconds;
        todaySessions++;
      }
      final ago = today.difference(d).inDays;
      if (ago >= 0 && ago < 7) last7[6 - ago] += e.seconds;

      badges.add('first_step');
      if (e.seconds >= 60 * 60) badges.add('deep_focus');
      // The session ended at e.at; it started e.seconds earlier.
      if (e.at.hour >= 22 || e.at.hour < 3) badges.add('night_owl');
      final start = e.at.subtract(Duration(seconds: e.seconds));
      if (start.hour >= 4 && start.hour < 7) badges.add('early_bird');
      if (e.label.contains(' · Focus')) badges.add('pomodoro');
    }

    // Streaks: consecutive days with at least one focus session.
    final days = perDay.keys.toList()..sort();
    var best = 0, run = 0;
    DateTime? prev;
    for (final d in days) {
      run = (prev != null && d.difference(prev).inDays == 1) ? run + 1 : 1;
      best = math.max(best, run);
      prev = d;
    }
    var streak = 0;
    // Today still counts as "in progress": a streak survives until midnight.
    var cursor = perDay.containsKey(today) ? today : today.subtract(const Duration(days: 1));
    while (perDay.containsKey(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    best = math.max(best, streak);

    if (perDay.values.any((s) => s >= 3 * 3600)) badges.add('marathon');
    if (totalSec >= 10 * 3600) badges.add('ten_hours');
    if (totalSec >= 50 * 3600) badges.add('fifty_hours');
    if (sessions >= 100) badges.add('century');
    if (best >= 3) badges.add('streak_3');
    if (best >= 7) badges.add('streak_7');
    if (best >= 30) badges.add('streak_30');

    final (level, into, need) = levelFor(xp);
    if (level >= 10) badges.add('level_10');

    return FocusStats(
      totalXp: xp,
      level: level,
      xpIntoLevel: into,
      xpForNextLevel: need,
      todaySeconds: todaySec,
      todaySessions: todaySessions,
      streakDays: streak,
      bestStreak: best,
      totalSeconds: totalSec,
      totalSessions: sessions,
      last7Seconds: last7,
      badges: badges,
    );
  }
}

class AchievementBadge {
  final String id;
  final String emoji;
  final String title;
  final String how;
  const AchievementBadge(this.id, this.emoji, this.title, this.how);
}

const allBadges = [
  AchievementBadge('first_step', '👣', 'First step', 'Finish your first focus timer.'),
  AchievementBadge('pomodoro', '🍅', 'Tomato tamer', 'Finish a Pomodoro focus round.'),
  AchievementBadge('deep_focus', '🧠', 'Deep focus', 'Finish a single session of 60 minutes or more.'),
  AchievementBadge('early_bird', '🌅', 'Early bird', 'Start a focus session between 4 and 7 AM.'),
  AchievementBadge('night_owl', '🦉', 'Night owl', 'Finish a focus session after 10 PM.'),
  AchievementBadge('early_alarm', '⏰', 'Rise and shine', 'Dismiss an alarm before 7 AM without snoozing.'),
  AchievementBadge('streak_3', '🔥', 'On fire', 'Focus 3 days in a row.'),
  AchievementBadge('streak_7', '🌟', 'Week warrior', 'Focus 7 days in a row.'),
  AchievementBadge('streak_30', '🌙', 'Moon cycle', 'Focus 30 days in a row.'),
  AchievementBadge('marathon', '🏃', 'Marathon', 'Focus 3 hours in one day.'),
  AchievementBadge('ten_hours', '⏳', '10 hours', 'Focus 10 hours in total.'),
  AchievementBadge('fifty_hours', '🪐', '50 hours', 'Focus 50 hours in total.'),
  AchievementBadge('century', '💯', 'Century', 'Finish 100 focus sessions.'),
  AchievementBadge('level_10', '👑', 'Wise one', 'Reach owl level 10.'),
];
