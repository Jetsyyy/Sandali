import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sandali/core/models.dart';
import 'package:sandali/core/time_utils.dart';
import 'package:sandali/features/planet_race/race_engine.dart';

void main() {
  group('Planet Race fairness', () {
    test('winner crosses the line first, and every curve is monotonic', () {
      for (var seed = 0; seed < 300; seed++) {
        final n = 2 + seed % 19;
        final plan = RacePlan.create(n, length: seed % 3, random: Random(seed));
        for (var i = 0; i < n; i++) {
          if (i != plan.winner) expect(plan.finishTimes[i], greaterThan(plan.winnerTime));
          var prev = -1.0;
          for (var k = 0; k <= 200; k++) {
            final p = plan.progress(i, plan.finishTimes[i] * k / 200);
            expect(p, greaterThanOrEqualTo(prev - 1e-9), reason: 'racer $i went backwards');
            prev = p;
          }
          expect(plan.progress(i, plan.finishTimes[i]), closeTo(1, 1e-9));
        }
        // At the winner's finish moment nobody else has finished yet.
        for (var i = 0; i < n; i++) {
          if (i != plan.winner) expect(plan.progress(i, plan.winnerTime), lessThan(1));
        }
      }
    });

    test('each racer wins about equally often (uniform)', () {
      const n = 5, races = 20000;
      final wins = List.filled(n, 0);
      final rnd = Random(42);
      for (var i = 0; i < races; i++) {
        wins[RacePlan.create(n, random: rnd).winner]++;
      }
      for (final w in wins) {
        expect(w / races, closeTo(1 / n, 0.02));
      }
    });
  });

  group('Alarm next occurrence', () {
    Alarm a(int h, int m, Set<int> days) => Alarm(id: 'a', notifId: 1, hour: h, minute: m, repeatDays: days);
    final wed10 = DateTime(2026, 12, 2, 10, 0); // Wednesday

    test('once: later today, or tomorrow if passed', () {
      expect(nextOccurrence(a(11, 30, {}), wed10), DateTime(2026, 12, 2, 11, 30));
      expect(nextOccurrence(a(9, 0, {}), wed10), DateTime(2026, 12, 3, 9, 0));
      expect(nextOccurrence(a(10, 0, {}), wed10), DateTime(2026, 12, 3, 10, 0));
    });

    test('weekdays skip the weekend', () {
      final fri = DateTime(2026, 12, 4, 8, 0);
      expect(nextOccurrence(a(7, 0, {1, 2, 3, 4, 5}), fri), DateTime(2026, 12, 7, 7, 0)); // Monday
    });

    test('weekends and custom days', () {
      expect(nextOccurrence(a(9, 0, {6, 7}), wed10), DateTime(2026, 12, 5, 9, 0)); // Saturday
      expect(nextOccurrence(a(9, 0, {3}), wed10), DateTime(2026, 12, 9, 9, 0)); // next Wednesday
    });

    test('summary labels', () {
      expect(repeatSummary({}), 'Once');
      expect(repeatSummary({1, 2, 3, 4, 5, 6, 7}), 'Daily');
      expect(repeatSummary({1, 2, 3, 4, 5}), 'Weekdays');
      expect(repeatSummary({6, 7}), 'Weekends');
      expect(repeatSummary({1, 3}), 'Mon, Wed');
    });
  });

  group('Timers use the stored end time', () {
    final start = DateTime(2026, 12, 5, 10, 0, 0);
    final t = TimerItem(
      id: 't',
      notifId: 1,
      label: 'Review Biology Ch. 3',
      durationSec: 1500,
      remainingSec: 1500,
      status: TimerStatus.running,
      createdAt: start,
      endAt: start.add(const Duration(minutes: 25)),
    );

    test('remaining is computed from the clock, not ticks', () {
      expect(t.remaining(start.add(const Duration(minutes: 10))), const Duration(minutes: 15));
      // Simulates a throttled background tab or a closed app: no ticks for 24 min.
      expect(t.remaining(start.add(const Duration(minutes: 24, seconds: 59))), const Duration(seconds: 1));
      expect(t.remaining(start.add(const Duration(hours: 3))), Duration.zero);
    });

    test('display rounds up so 00:00 only shows when really done', () {
      expect(formatClock(const Duration(milliseconds: 200)), '00:01');
      expect(formatClock(Duration.zero), '00:00');
      expect(formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)), '1:02:03');
    });

    test('JSON round trip keeps the absolute end time', () {
      final back = TimerItem.fromJson(t.toJson());
      expect(back.endAt!.isAtSameMomentAs(t.endAt!), isTrue);
      expect(back.label, t.label);
      expect(back.status, TimerStatus.running);
    });
  });

  test('humanDuration for "Rings in"', () {
    expect(humanDuration(const Duration(hours: 7, minutes: 25)), '7 hr 25 min');
    expect(humanDuration(const Duration(seconds: 30)), '1 min');
    expect(humanDuration(Duration.zero), 'less than a minute');
  });
}
