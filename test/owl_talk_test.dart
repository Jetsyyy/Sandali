import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sandali/core/owl_talk.dart';

void main() {
  test('first tap greets by time of day', () {
    expect(OwlTalk.pick(OwlContext(now: DateTime(2026, 1, 1, 8))).text, startsWith('Magandang umaga!'));
    expect(OwlTalk.pick(OwlContext(now: DateTime(2026, 1, 1, 15))).text, startsWith('Magandang hapon!'));
    expect(OwlTalk.pick(OwlContext(now: DateTime(2026, 1, 1, 20))).text, startsWith('Magandang gabi!'));
  });

  test('a running timer is what the owl talks about', () {
    final c = OwlContext(now: DateTime(2026, 1, 1, 10), runningLabel: 'Biology', runningLeft: const Duration(minutes: 17, seconds: 5), taps: 2);
    for (var i = 0; i < 20; i++) {
      final l = OwlTalk.pick(c, random: Random(i));
      expect(l.text.contains('Biology') || l.text.contains('focus') || l.text.contains('step'), isTrue, reason: l.text);
    }
    expect(OwlTalk.candidates(c).first.text, contains('18 min left on "Biology"'));
  });

  test('goal, streak and exam lines', () {
    final c = OwlContext(now: DateTime(2026, 1, 1, 10), todayMin: 45, goalMin: 120, streakDays: 4, nextEvent: 'Finals', nextEventDays: 6);
    final texts = OwlTalk.candidates(c).map((l) => l.text).join('\n');
    expect(texts, contains('75 more'));
    expect(texts, contains('4-day streak'));
    expect(texts, contains('"Finals" is in 6 days'));
  });

  test('never repeats the previous line, and gets playful on many taps', () {
    final c = OwlContext(now: DateTime(2026, 1, 1, 10), taps: 3);
    var prev = '';
    for (var i = 0; i < 50; i++) {
      final l = OwlTalk.pick(c, previous: prev, random: Random(i));
      expect(l.text, isNot(prev));
      prev = l.text;
    }
    final t = OwlTalk.pick(OwlContext(now: DateTime(2026, 1, 1, 10), taps: 7)).text;
    expect(t.contains('Hoo') || t.contains('tickles') || t.contains('awake') || t.contains('tapping'), isTrue);
  });
}
