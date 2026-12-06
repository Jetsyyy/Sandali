import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sandali/core/models.dart';
import 'package:sandali/core/stats.dart';
import 'package:sandali/features/planet_race/race_engine.dart';

HistoryEntry focus(DateTime at, int minutes, {String label = 'Study'}) => HistoryEntry(
    id: '${at.microsecondsSinceEpoch}$label',
    kind: HistoryKind.timer,
    label: label,
    seconds: minutes * 60,
    at: at,
    status: HistoryStatus.completed);

void main() {
  group('Planet Race order', () {
    test('full order is a permutation and finish times follow it', () {
      final r = Random(3);
      for (var k = 0; k < 300; k++) {
        final n = 2 + r.nextInt(19);
        final plan = RacePlan.create(n, length: k % 3, random: r);
        expect(plan.order.toSet().length, n);
        expect(plan.winner, plan.order.first);
        for (var p = 1; p < n; p++) {
          expect(plan.finishTimes[plan.order[p]], greaterThan(plan.finishTimes[plan.order[p - 1]]));
        }
        // Each racer reaches the line exactly at its finish time.
        for (var i = 0; i < n; i++) {
          expect(plan.progress(i, plan.finishTimes[i]), closeTo(1, 1e-9));
        }
      }
    });

    test('every place is uniform (5 racers, 30k races)', () {
      final r = Random(42);
      const n = 5, runs = 30000;
      final counts = List.generate(n, (_) => List.filled(n, 0)); // [racer][place]
      for (var k = 0; k < runs; k++) {
        final o = RacePlan.fairOrder(n, r);
        for (var p = 0; p < n; p++) {
          counts[o[p]][p]++;
        }
      }
      for (final row in counts) {
        for (final c in row) {
          expect(c / runs, closeTo(1 / n, 0.015));
        }
      }
    });

    test('teams are balanced snake drafts', () {
      final order = List.generate(11, (i) => i);
      final t = RacePlan.teams(order, 3);
      expect(t.map((x) => x.length).toList()..sort(), [3, 4, 4]);
      expect(t.expand((x) => x).toSet().length, 11);
      expect(t[0].first, 0);
      expect(t[2].contains(3), isTrue); // 4th pick goes back to team 3
    });
  });

  group('Stats', () {
    final now = DateTime(2026, 3, 10, 15);

    test('XP, level and breaks', () {
      final s = FocusStats.compute([
        focus(now.subtract(const Duration(hours: 1)), 25),
        focus(now.subtract(const Duration(hours: 2)), 5, label: 'Bio · Short break'),
      ], now);
      expect(s.totalXp, 35); // 25 min + 10 bonus; the break is ignored
      expect(s.totalSessions, 1);
      expect(s.todaySeconds, 25 * 60);
      expect(s.level, 1);
      expect(FocusStats.levelFor(60).$1, 2);
      expect(FocusStats.levelFor(59).$1, 1);
      expect(FocusStats.levelFor(60 + 85).$1, 3);
    });

    test('streak counts consecutive days and survives until midnight', () {
      final h = [
        for (var d = 1; d <= 4; d++) focus(DateTime(2026, 3, 10 - d, 20), 30),
        focus(DateTime(2026, 3, 2, 20), 30),
      ];
      final s = FocusStats.compute(h, now);
      expect(s.streakDays, 4); // nothing today yet, yesterday back to Mar 6
      expect(s.bestStreak, 4);
      final s2 = FocusStats.compute([...h, focus(DateTime(2026, 3, 10, 9), 10)], now);
      expect(s2.streakDays, 5);
      final s3 = FocusStats.compute(h, DateTime(2026, 3, 11, 9));
      expect(s3.streakDays, 0);
      expect(s3.bestStreak, 4);
    });

    test('streak across a DST change', () {
      // US DST started 2026-03-08; days are still consecutive.
      final h = [for (final d in [7, 8, 9]) focus(DateTime(2026, 3, d, 23, 30), 20)];
      expect(FocusStats.compute(h, DateTime(2026, 3, 9, 23, 59)).streakDays, 3);
    });

    test('badges', () {
      final s = FocusStats.compute([
        focus(DateTime(2026, 3, 10, 6, 30), 60), // started 5:30 → early bird, 60 min → deep focus
        focus(DateTime(2026, 3, 9, 22, 30), 25, label: 'Math · Focus'),
      ], now);
      expect(s.badges, containsAll(['first_step', 'deep_focus', 'early_bird', 'night_owl', 'pomodoro']));
      expect(s.badges.contains('marathon'), isFalse);
    });
  });

  group('Countdown', () {
    test('days left by calendar day', () {
      final c = Countdown(id: 'x', title: 'Exam', date: DateTime(2026, 3, 20));
      expect(c.daysLeft(DateTime(2026, 3, 10, 23, 59)), 10);
      expect(c.daysLeft(DateTime(2026, 3, 20, 0, 1)), 0);
      expect(c.daysLeft(DateTime(2026, 3, 21)), -1);
      expect(Countdown.fromJson(c.toJson()).date, DateTime(2026, 3, 20));
    });

    test('settings round trip keeps new fields', () {
      const a = AppSettings(dailyGoalMin: 90, raceMode: RaceMode.teams, teamCount: 4, ambientVolume: 0.3);
      final b = AppSettings.fromJson(a.toJson());
      expect(b.dailyGoalMin, 90);
      expect(b.raceMode, RaceMode.teams);
      expect(b.teamCount, 4);
      expect(b.ambientVolume, 0.3);
      expect(AppSettings.fromJson(const {}).dailyGoalMin, 120);
    });
  });
}
