import 'dart:math' as math;

/// Fair race planning.
///
/// The whole finishing order is drawn BEFORE the race with a Fisher–Yates
/// shuffle driven by [math.Random.secure], so every possible order (and so
/// every winner, podium and team split) is equally likely. The animation is
/// then generated to match: each racer gets a monotonic position curve that
/// speeds up and slows down for suspense but reaches the finish line exactly at
/// its planned finish time, and planned finish times follow the drawn order.
class RacePlan {
  /// Racer indexes in finishing order: order[0] is the winner.
  final List<int> order;
  final List<double> finishTimes; // seconds, by racer index
  final List<_Curve> _curves;
  final double winnerTime;

  RacePlan._(this.order, this.finishTimes, this._curves, this.winnerTime);

  int get winner => order.first;

  /// 0-based place of racer [i].
  int placeOf(int i) => order.indexOf(i);

  /// Uniform random permutation of 0..n-1.
  static List<int> fairOrder(int n, math.Random r) {
    final a = List<int>.generate(n, (i) => i);
    for (var i = n - 1; i > 0; i--) {
      final j = r.nextInt(i + 1);
      final t = a[i];
      a[i] = a[j];
      a[j] = t;
    }
    return a;
  }

  /// Snake draft in finishing order: 1st→team A, 2nd→B, … then back.
  /// Team sizes differ by at most one.
  static List<List<int>> teams(List<int> order, int teamCount) {
    final k = teamCount.clamp(2, order.length);
    final out = List.generate(k, (_) => <int>[]);
    for (var p = 0; p < order.length; p++) {
      final round = p ~/ k;
      final pos = p % k;
      out[round.isEven ? pos : k - 1 - pos].add(order[p]);
    }
    return out;
  }

  /// [length]: 0 short, 1 normal, 2 long.
  factory RacePlan.create(int racers, {int length = 1, math.Random? random}) {
    assert(racers >= 2);
    final secure = random ?? math.Random.secure();
    final order = fairOrder(racers, secure);
    // Visual variation only (the result is already decided).
    final rnd = math.Random(secure.nextInt(1 << 31));
    final base = const [6.0, 10.0, 16.0][length.clamp(0, 2)];
    final gap = math.max(0.16, base * 0.4 / (racers - 1));
    final times = List<double>.filled(racers, base);
    final curves = List<_Curve?>.filled(racers, null);
    for (var place = 0; place < racers; place++) {
      final i = order[place];
      times[i] = place == 0 ? base : base + 0.25 + gap * (place - 1) + rnd.nextDouble() * gap * 0.6;
      curves[i] = _Curve.random(rnd, comeback: place == 0);
    }
    return RacePlan._(order, times, curves.cast<_Curve>(), base);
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
