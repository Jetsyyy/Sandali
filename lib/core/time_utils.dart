import 'models.dart';

String two(int n) => n.toString().padLeft(2, '0');

/// 1:02:03 or 02:03
String formatClock(Duration d, {bool ceilSeconds = true}) {
  var totalMs = d.inMilliseconds;
  if (totalMs < 0) totalMs = 0;
  // Round up so a timer shows 00:01 until it really ends, never 00:00 early.
  final total = ceilSeconds ? (totalMs + 999) ~/ 1000 : totalMs ~/ 1000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// "7 hr 25 min", "3 min", "less than a minute"
String humanDuration(Duration d) {
  final mins = (d.inSeconds / 60).ceil();
  if (mins <= 0) return 'less than a minute';
  final days = mins ~/ (60 * 24);
  final h = (mins % (60 * 24)) ~/ 60;
  final m = mins % 60;
  final parts = <String>[
    if (days > 0) '$days day${days == 1 ? '' : 's'}',
    if (h > 0) '$h hr',
    if (m > 0) '$m min',
  ];
  return parts.join(' ');
}

String formatTimeOfDay(int hour, int minute, bool use24h) {
  if (use24h) return '${two(hour)}:${two(minute)}';
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$h:${two(minute)} ${hour < 12 ? 'AM' : 'PM'}';
}

String formatDateTime(DateTime t, bool use24h) =>
    formatTimeOfDay(t.hour, t.minute, use24h);

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String repeatSummary(Set<int> days) {
  if (days.isEmpty) return 'Once';
  if (days.length == 7) return 'Daily';
  if (days.length == 5 && days.containsAll([1, 2, 3, 4, 5])) return 'Weekdays';
  if (days.length == 2 && days.containsAll([6, 7])) return 'Weekends';
  final l = days.toList()..sort();
  return l.map((d) => weekdayShort[d - 1]).join(', ');
}

/// Next wall-clock occurrence of an alarm strictly after [from].
DateTime nextOccurrence(Alarm a, DateTime from) {
  var candidate = DateTime(from.year, from.month, from.day, a.hour, a.minute);
  for (var i = 0; i < 8; i++) {
    final c = DateTime(candidate.year, candidate.month, candidate.day + i, a.hour, a.minute);
    if (!c.isAfter(from)) continue;
    if (a.repeatDays.isEmpty || a.repeatDays.contains(c.weekday)) return c;
  }
  // Unreachable with valid input; fall back to tomorrow.
  return DateTime(from.year, from.month, from.day + 1, a.hour, a.minute);
}

DateTime startOfDay(DateTime t) => DateTime(t.year, t.month, t.day);

DateTime startOfWeek(DateTime t) => startOfDay(t).subtract(Duration(days: t.weekday - 1));
