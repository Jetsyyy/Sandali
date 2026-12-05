import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import 'alarm_editor.dart';

/// Where the website's "download the APK" link points. Change this to your
/// own release URL (e.g. the GitHub release asset).
const apkDownloadUrl = String.fromEnvironment(
  'SANDALI_APK_URL',
  defaultValue: 'https://github.com/jetsyyy/sandali/releases/latest/download/sandali.apk',
);

class AlarmsScreen extends ConsumerWidget {
  const AlarmsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alarms = ref.watch(alarmsProvider);
    final isWeb = ref.watch(platformProvider).host.isWeb;
    final systemIs24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final use24 = ref.watch(use24hProvider(systemIs24));
    final now = ref.watch(nowProvider.select((n) => n.minute));

    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Alarms')),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'newAlarm',
          backgroundColor: SandaliColors.purple,
          foregroundColor: Colors.white,
          onPressed: () => openAlarmEditor(context, ref, null),
          icon: const Icon(Icons.add_alarm_rounded),
          label: const Text('New alarm', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: PageBody(
          maxWidth: 980,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
            children: [
              const NoticesBanner(),
              if (isWeb) const _WebNotice(),
              if (alarms.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Column(children: [
                    Text('⏰', style: TextStyle(fontSize: 64)),
                    SizedBox(height: 8),
                    Text('No alarms yet', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    Text('Tap "New alarm" to wake up with your own music.'),
                  ]),
                ),
              LayoutBuilder(builder: (context, c) {
                final cols = c.maxWidth > 700 ? 2 : 1;
                return Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final (i, a) in alarms.indexed)
                      SizedBox(
                        width: (c.maxWidth - (cols - 1) * 16) / cols,
                        child: _AlarmCard(alarm: a, use24: use24, minuteTick: now)
                            .animate()
                            .fadeIn(delay: (40 * i).ms)
                            .moveY(begin: 10, end: 0),
                      ),
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _WebNotice extends StatelessWidget {
  const _WebNotice();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Clay(
          color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF3A2F7A) : const Color(0xFFFFF1D9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(children: [
                Text('🦉', style: TextStyle(fontSize: 26)),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Keep this tab open for alarms to ring.',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                ),
              ]),
              const SizedBox(height: 6),
              const Text('Closing the browser stops alarms. Install the Android app for alarms that ring even when closed.'),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => launchUrl(Uri.parse(apkDownloadUrl), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.android_rounded),
                label: const Text('Download the Android app (APK)'),
              ),
            ],
          ),
        ),
      );
}

class _AlarmCard extends ConsumerWidget {
  final Alarm alarm;
  final bool use24;
  final int minuteTick;
  const _AlarmCard({required this.alarm, required this.use24, required this.minuteTick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = alarm;
    final t = formatTimeOfDay(a.hour, a.minute, use24);
    final parts = t.split(' ');
    final due = a.dueAt;
    final onColor = Theme.of(context).colorScheme.onSurface.withValues(alpha: a.enabled ? 1 : 0.45);
    return Clay(
      onTap: () => openAlarmEditor(context, ref, a),
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(parts.first,
                        style: TextStyle(fontSize: 46, fontWeight: FontWeight.w900, fontFeatures: tabular, color: onColor, height: 1.1)),
                    if (parts.length > 1) ...[
                      const SizedBox(width: 6),
                      Text(parts[1], style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: onColor)),
                    ],
                  ],
                ),
                Text(
                  [if (a.label.isNotEmpty) a.label, repeatSummary(a.repeatDays)].join(' · '),
                  style: TextStyle(fontWeight: FontWeight.w700, color: onColor),
                ),
                if (a.enabled && due != null)
                  Text(
                    a.snoozeUntil != null
                        ? '💤 Snoozed · rings in ${humanDuration(due.difference(DateTime.now()))}'
                        : 'Rings in ${humanDuration(due.difference(DateTime.now()))}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary),
                  ),
              ],
            ),
          ),
          Transform.scale(
            scale: 1.15,
            child: Switch(
              value: a.enabled,
              onChanged: (v) async {
                final next = await ref.read(alarmsProvider.notifier).setEnabled(a.id, v);
                if (v && next != null && context.mounted) {
                  toast(context, 'Rings in ${humanDuration(next.difference(DateTime.now()))}');
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
