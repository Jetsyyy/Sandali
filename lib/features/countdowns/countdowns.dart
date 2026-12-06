import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/space_background.dart';

const _emojis = ['📚', '📝', '🧪', '🧮', '🎓', '🎤', '💼', '✈️', '🎂', '🏆', '💻', '🩺', '⚽', '🎨', '🎵', '❤️'];
const _colors = [0xFF7B5CF5, 0xFFFF7A6B, 0xFFFFB547, 0xFF6FDDB0, 0xFF7CC4FF, 0xFFFF8AD8, 0xFF5E6AD2, 0xFF3FBF8F];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String countdownPhrase(int days) => switch (days) {
      0 => 'Today!',
      1 => 'Tomorrow',
      < 0 => '${-days} day${days == -1 ? '' : 's'} ago',
      _ => 'in $days days',
    };

String shortDate(DateTime d) => '${weekdayShort[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';

/// Horizontal strip on the home screen: next alarm + upcoming countdowns.
class UpNextStrip extends ConsumerWidget {
  const UpNextStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider.select((n) => n.millisecondsSinceEpoch ~/ 60000));
    final today = DateTime.fromMillisecondsSinceEpoch(now * 60000);
    final countdowns = ref.watch(countdownsProvider).where((c) => c.daysLeft(today) >= 0).toList();
    final alarms = ref.watch(alarmsProvider).where((a) => a.enabled && a.dueAt != null).toList()
      ..sort((a, b) => a.dueAt!.compareTo(b.dueAt!));
    final use24 = ref.watch(use24hProvider(MediaQuery.alwaysUse24HourFormatOf(context)));
    final nextAlarm = alarms.isEmpty ? null : alarms.first;

    return SizedBox(
      height: 92,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(vertical: 4),
        children: [
          if (nextAlarm != null)
            _Chip(
              emoji: '⏰',
              color: 0xFFFFB547,
              title: nextAlarm.label.isEmpty ? 'Next alarm' : nextAlarm.label,
              subtitle: '${formatDateTime(nextAlarm.dueAt!, use24)} · in ${humanDuration(nextAlarm.dueAt!.difference(today))}',
              semantics: 'Next alarm at ${formatDateTime(nextAlarm.dueAt!, use24)}',
              onTap: null,
            ),
          for (final c in countdowns.take(6))
            _Chip(
              emoji: c.emoji,
              color: c.color,
              title: c.title,
              subtitle: countdownPhrase(c.daysLeft(today)),
              big: c.daysLeft(today) > 1 ? '${c.daysLeft(today)}' : null,
              semantics: '${c.title}, ${countdownPhrase(c.daysLeft(today))}',
              onTap: () => showCountdownEditor(context, ref, existing: c),
            ),
          _Chip(
            emoji: '➕',
            color: 0xFF6C4CF1,
            title: countdowns.isEmpty ? 'Exam countdown' : 'Countdowns',
            subtitle: countdowns.isEmpty ? 'Add an exam or event' : 'See all',
            semantics: countdowns.isEmpty ? 'Add an exam or event countdown' : 'See all countdowns',
            onTap: () => countdowns.isEmpty
                ? showCountdownEditor(context, ref)
                : Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CountdownsScreen())),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String emoji, title, subtitle, semantics;
  final String? big;
  final int color;
  final VoidCallback? onTap;
  const _Chip({
    required this.emoji,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.semantics,
    required this.onTap,
    this.big,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Semantics(
          container: true,
          label: semantics,
          button: onTap != null,
          onTap: onTap,
          excludeSemantics: true,
          child: Clay(
            radius: 20,
            padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
            onTap: onTap,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Color(color).withValues(alpha: 0.25), borderRadius: BorderRadius.circular(14)),
                  alignment: Alignment.center,
                  child: big != null
                      ? Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(big!, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, height: 1)),
                          const Text('days', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800)),
                        ])
                      : Text(emoji, style: const TextStyle(fontSize: 24)),
                ),
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${big != null ? '$emoji ' : ''}$title',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                      Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class CountdownsScreen extends ConsumerWidget {
  const CountdownsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final all = ref.watch(countdownsProvider);
    final upcoming = all.where((c) => c.daysLeft(now) >= 0).toList();
    final past = all.where((c) => c.daysLeft(now) < 0).toList().reversed.toList();
    return SpaceBackground(
      child: Scaffold(
      appBar: AppBar(title: const Text('Countdowns')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'newCountdown',
        backgroundColor: SandaliColors.purple,
        foregroundColor: Colors.white,
        onPressed: () => showCountdownEditor(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: PageBody(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          children: [
            if (all.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Text('📅\n\nAdd your exams, deadlines and events.\nSandali shows how many days are left on the home screen.',
                    textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            for (final (i, c) in upcoming.indexed) _CountdownCard(c: c, now: now).animate().fadeIn(delay: (40 * i).ms).moveY(begin: 8, end: 0),
            if (past.isNotEmpty) ...[
              const SectionTitle('Past'),
              for (final c in past) Opacity(opacity: 0.6, child: _CountdownCard(c: c, now: now)),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _CountdownCard extends ConsumerWidget {
  final Countdown c;
  final DateTime now;
  const _CountdownCard({required this.c, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = c.daysLeft(now);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Clay(
        onTap: () => showCountdownEditor(context, ref, existing: c),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(colors: [Color(c.color), Color(c.color).withValues(alpha: 0.6)]),
                boxShadow: [BoxShadow(color: Color(c.color).withValues(alpha: 0.4), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              alignment: Alignment.center,
              child: d >= 2
                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$d', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white, height: 1)),
                      const Text('days', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                    ])
                  : Text(c.emoji, style: const TextStyle(fontSize: 34)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${c.emoji} ${c.title}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  Text('${shortDate(c.date)} · ${countdownPhrase(d)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (d > 0) ...[
                    const SizedBox(height: 6),
                    Text(_studyHint(d), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Delete ${c.title}',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () {
                ref.read(countdownsProvider.notifier).remove(c.id);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text('Deleted "${c.title}"'),
                    action: SnackBarAction(label: 'Undo', onPressed: () => ref.read(countdownsProvider.notifier).save(c)),
                  ));
              },
            ),
          ],
        ),
      ),
    );
  }

  static String _studyHint(int d) {
    final weeks = d ~/ 7;
    if (d <= 3) return '🔥 Final stretch: short review sessions, sleep well.';
    if (d <= 7) return '📌 One week left: ${d - 1} study days. Two 25-min sessions a day adds up!';
    return '🗓️ About $weeks week${weeks == 1 ? '' : 's'} left. A little every day beats cramming.';
  }
}

Future<void> showCountdownEditor(BuildContext context, WidgetRef ref, {Countdown? existing}) async {
  final result = await showDialog<Countdown>(context: context, builder: (_) => _CountdownDialog(existing: existing));
  if (result == null) return;
  ref.read(countdownsProvider.notifier).save(result);
  if (context.mounted) toast(context, existing == null ? 'Countdown added' : 'Countdown saved');
}

class _CountdownDialog extends StatefulWidget {
  final Countdown? existing;
  const _CountdownDialog({this.existing});
  @override
  State<_CountdownDialog> createState() => _CountdownDialogState();
}

class _CountdownDialogState extends State<_CountdownDialog> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late DateTime _date = widget.existing?.date ?? DateTime.now().add(const Duration(days: 7));
  late String _emoji = widget.existing?.emoji ?? '📚';
  late int _color = widget.existing?.color ?? _colors.first;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(now) ? now : _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      helpText: 'Event date',
    );
    if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day));
  }

  @override
  Widget build(BuildContext context) {
    final days = Countdown(id: '', title: '', date: _date).daysLeft(DateTime.now());
    return AlertDialog(
      title: Text(widget.existing == null ? 'New countdown' : 'Edit countdown'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _title,
                autofocus: widget.existing == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'What is it?', hintText: 'e.g. Biology finals'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_rounded),
                label: Text('${shortDate(_date)} ${_date.year}  ·  ${countdownPhrase(days)}'),
              ),
              const SizedBox(height: 14),
              const Text('Icon', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in _emojis)
                    ChoiceChip(
                      label: Text(e, style: const TextStyle(fontSize: 18)),
                      selected: _emoji == e,
                      onSelected: (_) => setState(() => _emoji = e),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Color', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _colors)
                    Semantics(
                      button: true,
                      selected: _color == c,
                      label: 'Color',
                      child: GestureDetector(
                        onTap: () => setState(() => _color = c),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(color: _color == c ? Theme.of(context).colorScheme.onSurface : Colors.transparent, width: 3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final t = _title.text.trim();
            Navigator.pop(
              context,
              Countdown(id: widget.existing?.id ?? newId(), title: t.isEmpty ? 'Event' : t, date: _date, emoji: _emoji, color: _color),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
