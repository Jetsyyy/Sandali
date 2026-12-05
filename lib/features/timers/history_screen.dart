import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/space_background.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(historyProvider);
    final now = DateTime.now();
    final today = startOfDay(now);
    final week = startOfWeek(now);
    final timers = all.where((e) => e.kind == HistoryKind.timer && e.status == HistoryStatus.completed);
    int sum(Iterable<HistoryEntry> l) => l.fold(0, (a, e) => a + e.seconds);
    final todaySec = sum(timers.where((e) => !e.at.isBefore(today)));
    final weekSec = sum(timers.where((e) => !e.at.isBefore(week)));

    // Per-day totals for this week (Mon..Sun) for the bar chart.
    final perDay = List<int>.filled(7, 0);
    for (final e in timers.where((e) => !e.at.isBefore(week))) {
      perDay[e.at.weekday - 1] += e.seconds;
    }
    final maxDay = perDay.fold<int>(1, (a, b) => b > a ? b : a);

    // By label this week.
    final byLabel = <String, int>{};
    for (final e in timers.where((e) => !e.at.isBefore(week))) {
      byLabel[e.label] = (byLabel[e.label] ?? 0) + e.seconds;
    }
    final labels = byLabel.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final grouped = <DateTime, List<HistoryEntry>>{};
    for (final e in all) {
      grouped.putIfAbsent(startOfDay(e.at), () => []).add(e);
    }
    final use24 = ref.watch(settingsProvider).clock == ClockPref.h24;

    return SpaceBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('History'),
          actions: [
            if (all.isNotEmpty)
              IconButton(
                tooltip: 'Clear history',
                icon: const Icon(Icons.delete_sweep_rounded),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: const Text('Clear history?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Clear')),
                      ],
                    ),
                  );
                  if (ok == true) ref.read(historyProvider.notifier).clear();
                },
              ),
          ],
        ),
        body: PageBody(
          maxWidth: 760,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              Row(
                children: [
                  Expanded(child: _Stat(title: 'Today', value: _h(todaySec), color: SandaliColors.mint)),
                  const SizedBox(width: 12),
                  Expanded(child: _Stat(title: 'This week', value: _h(weekSec), color: SandaliColors.amber)),
                ],
              ),
              const SectionTitle('This week'),
              Clay(
                child: SizedBox(
                  height: 150,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(perDay[i] == 0 ? '' : '${(perDay[i] / 60).round()}m',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 500),
                                height: 4 + 96 * perDay[i] / maxDay,
                                margin: const EdgeInsets.symmetric(horizontal: 6),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: i == now.weekday - 1
                                        ? [SandaliColors.amber, SandaliColors.coral]
                                        : [SandaliColors.lavender, SandaliColors.purple],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(weekdayShort[i], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (labels.isNotEmpty) ...[
                const SectionTitle('By label (this week)'),
                Clay(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      for (final l in labels.take(10))
                        ListTile(
                          title: Text(l.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                          trailing: Text(_h(l.value), style: const TextStyle(fontWeight: FontWeight.w900)),
                        ),
                    ],
                  ),
                ),
              ],
              const SectionTitle('Log'),
              if (all.isEmpty) const Text('Finished timers and alarms will show up here.'),
              for (final day in grouped.keys) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                  child: Text(
                    day == today ? 'Today' : DateFormat('EEEE, MMM d').format(day),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
                Clay(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final e in grouped[day]!)
                        ListTile(
                          leading: Text(_icon(e), style: const TextStyle(fontSize: 22)),
                          title: Text(e.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('${formatDateTime(e.at, use24)} · ${e.status.name}'),
                          trailing: e.kind == HistoryKind.timer ? Text(formatClock(Duration(seconds: e.seconds))) : null,
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _h(int s) => s < 60 ? '${s}s' : humanDuration(Duration(seconds: s));

  static String _icon(HistoryEntry e) => switch ((e.kind, e.status)) {
        (HistoryKind.timer, _) => '⏳',
        (HistoryKind.alarm, HistoryStatus.missed) => '😴',
        (HistoryKind.alarm, HistoryStatus.snoozed) => '💤',
        _ => '⏰',
      };
}

class _Stat extends StatelessWidget {
  final String title;
  final String value;
  final Color color;
  const _Stat({required this.title, required this.value, required this.color});
  @override
  Widget build(BuildContext context) => Clay(
        color: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: SandaliColors.navy)),
            const SizedBox(height: 4),
            Text(value,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: SandaliColors.navy)),
          ],
        ),
      );
}
