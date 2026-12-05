import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/backup.dart';
import '../../core/engine.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/owl.dart';
import '../../widgets/sound_picker.dart';
import '../timers/history_screen.dart';
import 'battery_help_screen.dart';
import 'reliability_screen.dart';
import 'sounds_manager_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final customs = ref.watch(soundsProvider);
    final isWeb = ref.watch(platformProvider).host.isWeb;

    Widget group(List<Widget> children) => Clay(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: children));
    Widget nav(IconData icon, String title, String? sub, VoidCallback onTap) => ListTile(
          minTileHeight: 60,
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: sub == null ? null : Text(sub),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Settings')),
        body: PageBody(
          maxWidth: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            children: [
              const SectionTitle('Reliability'),
              group([
                nav(Icons.verified_rounded, 'Reliability check', 'Permissions and status at a glance', () => push(const ReliabilityScreen())),
                if (!isWeb)
                  nav(Icons.battery_saver_rounded, 'Battery optimization help', 'Steps for Xiaomi, Oppo, Vivo, Realme, Samsung',
                      () => push(const BatteryHelpScreen())),
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.alarm_on_rounded),
                  title: const Text('Test alarm in 1 minute', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(isWeb ? 'Keep this tab open' : 'Lock your phone to test the full-screen alert'),
                  trailing: FilledButton.tonal(
                    onPressed: () async {
                      final at = await ref.read(engineProvider).testAlarm();
                      if (at != null && context.mounted) toast(context, 'Test alarm set for ${formatDateTime(at, s.clock == ClockPref.h24)}');
                    },
                    child: const Text('Test'),
                  ),
                ),
              ]),
              const SectionTitle('Sounds'),
              group([
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.timer_rounded),
                  title: const Text('Default timer sound', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(soundTitle(s.defaultTimerSound, customs)),
                  onTap: () async {
                    final r = await pickSound(context, current: s.defaultTimerSound, allowDefault: false);
                    if (r != null) n.update((x) => x.copyWith(defaultTimerSound: r));
                  },
                ),
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.alarm_rounded),
                  title: const Text('Default alarm sound', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(soundTitle(s.defaultAlarmSound, customs)),
                  onTap: () async {
                    final r = await pickSound(context, current: s.defaultAlarmSound, allowDefault: false);
                    if (r != null) n.update((x) => x.copyWith(defaultAlarmSound: r));
                  },
                ),
                nav(Icons.library_music_rounded, 'Manage custom sounds', '${customs.length} file${customs.length == 1 ? '' : 's'}',
                    () => push(const SoundsManagerScreen())),
              ]),
              const SectionTitle('Alarm & timer defaults'),
              group([
                if (!isWeb)
                  SwitchListTile(
                    title: const Text('Vibration', style: TextStyle(fontWeight: FontWeight.w700)),
                    value: s.vibrate,
                    onChanged: (v) => n.update((x) => x.copyWith(vibrate: v)),
                  ),
                _Choice<int>(
                  title: 'Snooze length',
                  value: s.snoozeMin,
                  options: const [(5, '5 min'), (10, '10 min'), (15, '15 min')],
                  onChanged: (v) => n.update((x) => x.copyWith(snoozeMin: v)),
                ),
                _Choice<int>(
                  title: 'Gradual volume',
                  value: s.fadeSec,
                  options: const [(0, 'Off'), (30, '30 s'), (60, '60 s')],
                  onChanged: (v) => n.update((x) => x.copyWith(fadeSec: v)),
                ),
                SwitchListTile(
                  title: const Text('Keep screen on while a timer runs', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(isWeb ? 'Uses the Screen Wake Lock API' : 'Handy for focus sessions'),
                  value: s.keepScreenOn,
                  onChanged: (v) => n.update((x) => x.copyWith(keepScreenOn: v)),
                ),
              ]),
              const SectionTitle('Display'),
              group([
                _Choice<ThemePref>(
                  title: 'Theme',
                  value: s.theme,
                  options: const [(ThemePref.system, 'System'), (ThemePref.light, 'Light'), (ThemePref.dark, 'Dark')],
                  onChanged: (v) => n.update((x) => x.copyWith(theme: v)),
                ),
                _Choice<ClockPref>(
                  title: 'Clock format',
                  value: s.clock,
                  options: const [(ClockPref.system, 'System'), (ClockPref.h12, '12h'), (ClockPref.h24, '24h')],
                  onChanged: (v) => n.update((x) => x.copyWith(clock: v)),
                ),
              ]),
              const SectionTitle('Your data'),
              group([
                nav(Icons.insights_rounded, 'History', 'Daily and weekly focus totals', () => push(const HistoryScreen())),
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.upload_file_rounded),
                  title: const Text('Export backup (JSON)', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Timers, alarms, presets, race lists, history'),
                  onTap: () async {
                    final bytes = Backup.export(ref);
                    final d = DateTime.now();
                    final ok = await ref.read(platformProvider).host.saveFile(
                        'sandali-backup-${d.year}${two(d.month)}${two(d.day)}.json', bytes, 'application/json');
                    if (ok && context.mounted) toast(context, 'Backup saved');
                  },
                ),
                ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.download_rounded),
                  title: const Text('Import backup', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Replaces current timers, alarms, presets and lists'),
                  onTap: () async {
                    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
                    if (f == null) return;
                    try {
                      final summary = Backup.import(ref, await f.readAsBytes());
                      if (context.mounted) toast(context, 'Imported $summary');
                    } on FormatException catch (e) {
                      if (context.mounted) toast(context, e.message);
                    }
                  },
                ),
              ]),
              const SizedBox(height: 8),
              const Text('Custom music files are not inside the backup; re-import them on the other device.',
                  style: TextStyle(fontSize: 13)),
              const SectionTitle('About'),
              Clay(
                child: Row(
                  children: [
                    const OwlMascot(size: 84),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Sandali', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                          const Text('Isang sandali, isang hakbang.', style: TextStyle(fontStyle: FontStyle.italic)),
                          const Text('One moment, one step.'),
                          const SizedBox(height: 4),
                          Text('Works offline · no account · ${isWeb ? 'web' : 'Android'}',
                              style: const TextStyle(fontSize: 12, color: SandaliColors.lavender)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Choice<T> extends StatelessWidget {
  final String title;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  const _Choice({required this.title, required this.value, required this.options, required this.onChanged});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 8,
          spacing: 12,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            SegmentedButton<T>(
              showSelectedIcon: false,
              segments: [for (final (v, l) in options) ButtonSegment(value: v, label: Text(l))],
              selected: {value},
              onSelectionChanged: (s) => onChanged(s.first),
            ),
          ],
        ),
      );
}
