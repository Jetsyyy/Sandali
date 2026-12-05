import 'dart:math' as math;

/// Fair race planning.
///
/// The winner is drawn uniformly with [math.Random.secure] BEFORE the race
/// starts; the animation is then generated to match. Each racer gets a
/// monotonic position curve that speeds up and slows down for suspense but
/// reaches the finish line exactly at its planned finish time, and the winner's
/// finish time is strictly the earliest. So every racer has exactly a 1/n chance.
class RacePlan {
  final int winner;
  final List<double> finishTimes; // seconds
  final List<_Curve> _curves;
  final double winnerTime;

  RacePlan._(this.winner, this.finishTimes, this._curves, this.winnerTime);

  /// [length]: 0 short, 1 normal, 2 long.
  factory RacePlan.create(int racers, {int length = 1, math.Random? random}) {
    assert(racers >= 2);
    final secure = random ?? math.Random.secure();
    final winner = secure.nextInt(racers);
    // Visual variation only (the result is already decided).
    final rnd = math.Random(secure.nextInt(1 << 31));
    final base = const [6.0, 10.0, 16.0][length.clamp(0, 2)];
    final times = <double>[];
    final curves = <_Curve>[];
    for (var i = 0; i < racers; i++) {
      final isWinner = i == winner;
      times.add(isWinner ? base : base + 0.25 + rnd.nextDouble() * base * 0.18);
      curves.add(_Curve.random(rnd, comeback: isWinner));
    }
    return RacePlan._(winner, times, curves, base);
  }

  /// Progress 0..1 of racer [i] at [t] seconds since the start.
  double progress(int i, double t) {
    final u = (t / finishTimes[i]).clamp(0.0, 1.0);
    return _curves[i].at(u);
  }

  double get endTime => finishTimes.reduce(math.max);
}

class _Curve {
  final double gamma; // >1 slow start, fast finish
  final List<double> a; // wobble amplitudes, sum(|a|) < 0.9 keeps it monotonic

  _Curve(this.gamma, this.a);

  factory _Curve.random(math.Random r, {required bool comeback}) {
    final gamma = comeback ? 1.15 + r.nextDouble() * 0.45 : 0.75 + r.nextDouble() * 0.5;
    final a = List.generate(3, (_) => (r.nextDouble() * 2 - 1));
    final sum = a.fold<double>(0, (s, x) => s + x.abs());
    final scale = (0.35 + r.nextDouble() * 0.5) / (sum == 0 ? 1 : sum);
    return _Curve(gamma, [for (final x in a) x * scale]);
  }

  /// w(v) = v + Σ a_k·sin(2πkv)/(2πk) has w(0)=0, w(1)=1 and
  /// w'(v) = 1 + Σ a_k·cos(2πkv) > 0, so the racer never goes backwards.
  double at(double u) {
    final v = math.pow(u, gamma).toDouble();
    var w = v;
    for (var k = 0; k < a.length; k++) {
      final f = 2 * math.pi * (k + 1);
      w += a[k] * math.sin(f * v) / f;
    }
    return w.clamp(0.0, 1.0);
  }
}
