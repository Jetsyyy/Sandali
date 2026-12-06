import 'dart:math' as math;

/// What the owl can offer under its message.
enum OwlAction { startFocus, openProgress, addCountdown }

class OwlLine {
  final String text;
  final OwlAction? action;
  const OwlLine(this.text, [this.action]);
}

/// Everything the owl knows about right now.
class OwlContext {
  final DateTime now;
  final String? runningLabel;
  final Duration? runningLeft;
  final bool onBreak;
  final int streakDays;
  final int todayMin;
  final int goalMin;
  final int level;
  final String? nextEvent;
  final int? nextEventDays;
  final int taps; // taps in a row (resets after a pause)

  const OwlContext({
    required this.now,
    this.runningLabel,
    this.runningLeft,
    this.onBreak = false,
    this.streakDays = 0,
    this.todayMin = 0,
    this.goalMin = 120,
    this.level = 1,
    this.nextEvent,
    this.nextEventDays,
    this.taps = 1,
  });
}

/// Sandali's owl talks: a warm, Taglish companion. The first tap gets a
/// greeting, later taps get something about what you're doing, and lots of
/// taps get a playful reaction. Pure Dart so it can be unit-tested.
class OwlTalk {
  static String greeting(DateTime now) {
    final h = now.hour;
    if (h < 5) return 'Hi! Gising ka pa? 🌙';
    if (h < 12) return 'Magandang umaga! ☀️';
    if (h < 13) return 'Hello! Kain ka muna? 🍚';
    if (h < 18) return 'Magandang hapon! 🌤️';
    return 'Magandang gabi! 🌙';
  }

  static List<OwlLine> candidates(OwlContext c) {
    final out = <OwlLine>[];
    final h = c.now.hour;

    // What's happening right now matters most.
    if (c.runningLeft != null) {
      final m = (c.runningLeft!.inSeconds / 60).ceil();
      final left = m <= 1 ? 'less than a minute' : '$m min';
      if (c.onBreak) {
        out.addAll([
          OwlLine('Break time! Stretch, drink water 💧. $left left.'),
          const OwlLine('Rest your eyes: look at something far away for 20 seconds 👀'),
        ]);
      } else {
        final label = c.runningLabel?.trim();
        out.addAll([
          OwlLine('Kaya mo \'yan! $left left${label == null || label.isEmpty ? '' : ' on "$label"'}. I\'m keeping time 🦉'),
          const OwlLine('Phone down, focus up. I\'ll hoot when it\'s done!'),
          const OwlLine('One step at a time. Isang sandali, isang hakbang ✨'),
        ]);
      }
      return out;
    }

    // Late night care.
    if (h >= 23 || h < 4) {
      out.add(const OwlLine('It\'s late na. Sleep helps you remember what you studied 😴'));
    }

    // Daily goal.
    final left = c.goalMin - c.todayMin;
    if (c.todayMin == 0) {
      out.add(const OwlLine('Wala pa tayong focus today. Start with just 25 minutes?', OwlAction.startFocus));
    } else if (left > 0) {
      out.add(OwlLine('${c.todayMin} min done today. $left more to reach your goal. Tara!', OwlAction.startFocus));
    } else {
      out.add(OwlLine('Goal reached today (${c.todayMin} min)! Proud of you 🎉', OwlAction.openProgress));
    }

    // Streak.
    if (c.streakDays >= 2) {
      out.add(OwlLine('🔥 ${c.streakDays}-day streak! Let\'s keep it going.'));
    } else if (c.streakDays == 0) {
      out.add(const OwlLine('Finish one focus timer today to start a streak 🔥', OwlAction.startFocus));
    }

    // Exams and events.
    if (c.nextEvent != null && c.nextEventDays != null) {
      final d = c.nextEventDays!;
      final when = d == 0 ? 'is today' : d == 1 ? 'is tomorrow' : 'is in $d days';
      out.add(OwlLine(
          d <= 1 ? '"${c.nextEvent}" $when. You\'ve got this! Light review lang 💪' : '"${c.nextEvent}" $when. A short session now?',
          d <= 1 ? null : OwlAction.startFocus));
    } else {
      out.add(const OwlLine('May exam ka ba soon? I can count down the days for you 📅', OwlAction.addCountdown));
    }

    // Owl facts and encouragement keep it fresh.
    out.addAll(const [
      OwlLine('Fun fact: owls can\'t move their eyes, so I turn my whole head to watch your timers 🦉'),
      OwlLine('Fun fact: a group of owls is called a "parliament." You can be my one-person parliament 😄'),
      OwlLine('Small steps every day beat cramming the night before 📚'),
      OwlLine('Tip: try Pomodoro: 25 min focus, 5 min break. Repeat 4 times 🍅'),
      OwlLine('Hindi kailangang perfect, basta tuloy-tuloy 💜'),
    ]);
    if (c.level > 1) out.add(OwlLine('Level ${c.level} ka na! Look how far you\'ve come ⭐', OwlAction.openProgress));
    return out;
  }

  static const _tickles = [
    'Hehe, that tickles! 🪶',
    'Hoo-hoo! 🦉',
    'Okay okay, I\'m awake! 👀',
    'You really like tapping me, ano? 😄',
    'Hoo… are you procrastinating? 🤭',
  ];

  /// Picks a line. [previous] avoids saying the same thing twice in a row.
  static OwlLine pick(OwlContext c, {String? previous, math.Random? random}) {
    final r = random ?? math.Random();
    if (c.taps == 1) {
      final g = greeting(c.now);
      final first = candidates(c).first;
      return OwlLine('$g ${first.text}', first.action);
    }
    if (c.taps >= 6) {
      final t = _tickles.where((x) => x != previous).toList();
      return OwlLine(t[r.nextInt(t.length)]);
    }
    final all = candidates(c).where((l) => l.text != previous).toList();
    return all[r.nextInt(all.length)];
  }
}
