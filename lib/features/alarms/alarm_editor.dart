import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/sound_picker.dart';
import '../../widgets/space_background.dart';

Future<void> openAlarmEditor(BuildContext context, WidgetRef ref, Alarm? existing) async {
  final now = DateTime.now().add(const Duration(minutes: 1));
  final alarm = existing ?? ref.read(alarmsProvider.notifier).newAlarm(hour: now.hour, minute: now.minute);
  final next = await Navigator.of(context).push<DateTime?>(
    MaterialPageRoute(builder: (_) => AlarmEditorScreen(alarm: alarm, isNew: existing == null)),
  );
  if (next != null && context.mounted) {
    toast(context, 'Rings in ${humanDuration(next.difference(DateTime.now()))}');
  }
}

enum _Repeat { once, daily, weekdays, weekends, custom }

class AlarmEditorScreen extends ConsumerStatefulWidget {
  final Alarm alarm;
  final bool isNew;
  const AlarmEditorScreen({super.key, required this.alarm, required this.isNew});

  @override
  ConsumerState<AlarmEditorScreen> createState() => _AlarmEditorScreenState();
}

class _AlarmEditorScreenState extends ConsumerState<AlarmEditorScreen> {
  late Alarm _a = widget.alarm;
  late final _label = TextEditingController(text: widget.alarm.label);
  Duration? _soundLength;

  @override
  void initState() {
    super.initState();
    _loadLength();
  }

  @override
  void dispose() {
    _label.dispose();
    SandaliAudio.instance.stopPreview();
    super.dispose();
  }

  String get _resolvedSound => ref.read(settingsProvider.notifier).resolve(_a.soundRef, alarm: true);

  Future<void> _loadLength() async {
    final r = _resolvedSound;
    if (!r.startsWith('custom:')) {
      setState(() => _soundLength = null);
      return;
    }
    final d = await SandaliAudio.instance.durationOf(r);
    if (mounted) setState(() => _soundLength = d);
  }

  _Repeat get _repeat {
    final d = _a.repeatDays;
    if (d.isEmpty) return _Repeat.once;
    if (d.length == 7) return _Repeat.daily;
    if (d.length == 5 && d.containsAll([1, 2, 3, 4, 5])) return _Repeat.weekdays;
    if (d.length == 2 && d.containsAll([6, 7])) return _Repeat.weekends;
    return _Repeat.custom;
  }

  void _setRepeat(_Repeat r) => setState(() => _a = _a.copyWith(
        repeatDays: switch (r) {
          _Repeat.once => <int>{},
          _Repeat.daily => {1, 2, 3, 4, 5, 6, 7},
          _Repeat.weekdays => {1, 2, 3, 4, 5},
          _Repeat.weekends => {6, 7},
          _Repeat.custom => _a.repeatDays.isEmpty ? {DateTime.now().weekday} : _a.repeatDays,
        },
      ));

  Future<void> _pickTime(bool use24) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _a.hour, minute: _a.minute),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: use24),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _a = _a.copyWith(hour: picked.hour, minute: picked.minute));
  }

  Future<void> _save() async {
    final next = await ref
        .read(alarmsProvider.notifier)
        .save(_a.copyWith(label: _label.text.trim(), enabled: true));
    if (mounted) Navigator.pop(context, next);
  }

  @override
  Widget build(BuildContext context) {
    final use24 = ref.watch(use24hProvider(MediaQuery.alwaysUse24HourFormatOf(context)));
    final customs = ref.watch(soundsProvider);
    final isWeb = ref.watch(platformProvider).host.isWeb;
    final t = formatTimeOfDay(_a.hour, _a.minute, use24);
    final preview = nextOccurrence(_a, DateTime.now());
    final resolved = ref.read(settingsProvider.notifier).resolve(_a.soundRef, alarm: true);
    final isCustom = resolved.startsWith('custom:');

    Widget segmented<T>(List<(T, String)> items, T value, ValueChanged<T> onChanged) => SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [for (final (v, l) in items) ButtonSegment(value: v, label: Text(l))],
          selected: {value},
          onSelectionChanged: (s) => onChanged(s.first),
        );

    return SpaceBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(widget.isNew ? 'New alarm' : 'Edit alarm'),
          actions: [
            if (!widget.isNew)
              IconButton(
                tooltip: 'Delete alarm',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  await ref.read(alarmsProvider.notifier).delete(_a.id);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ClayButton(label: 'Save alarm', icon: Icons.check_rounded, expand: true, onPressed: _save),
              ),
            ),
          ),
        ),
        body: PageBody(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Clay(
                onTap: () => _pickTime(use24),
                child: Column(
                  children: [
                    Text(t, style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w900, fontFeatures: tabular)),
                    Text('Rings in ${humanDuration(preview.difference(DateTime.now()))} · tap to change',
                        style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _label,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Label', hintText: 'e.g. Morning class', prefixIcon: Icon(Icons.label_rounded)),
              ),
              const SectionTitle('Repeat'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in _Repeat.values)
                    ChoiceChip(
                      label: Text(switch (r) {
                        _Repeat.once => 'Once',
                        _Repeat.daily => 'Daily',
                        _Repeat.weekdays => 'Weekdays',
                        _Repeat.weekends => 'Weekends',
                        _Repeat.custom => 'Custom',
                      }),
                      selected: _repeat == r,
                      onSelected: (_) => _setRepeat(r),
                    ),
                ],
              ),
              if (_repeat == _Repeat.custom || _a.repeatDays.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      FilterChip(
                        label: Text(weekdayShort[d - 1]),
                        selected: _a.repeatDays.contains(d),
                        onSelected: (on) => setState(() {
                          final s = {..._a.repeatDays};
                          on ? s.add(d) : s.remove(d);
                          _a = _a.copyWith(repeatDays: s);
                        }),
                      ),
                  ],
                ),
              ],
              const SectionTitle('Sound'),
              Clay(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      minTileHeight: 64,
                      leading: const Icon(Icons.music_note_rounded),
                      title: Text(soundTitle(_a.soundRef, customs), style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: _a.soundRef == 'default' ? Text(soundTitle(resolved, customs)) : null,
                      trailing: ValueListenableBuilder<String?>(
                        valueListenable: SandaliAudio.instance.previewing,
                        builder: (_, p, _) => IconButton.filledTonal(
                          tooltip: p == resolved ? 'Stop preview' : 'Preview',
                          icon: Icon(p == resolved ? Icons.stop_rounded : Icons.play_arrow_rounded),
                          onPressed: () => SandaliAudio.instance.togglePreview(resolved, startOffsetSec: _a.startOffsetSec),
                        ),
                      ),
                      onTap: () async {
                        final r = await pickSound(context, current: _a.soundRef);
                        if (r != null) {
                          setState(() => _a = _a.copyWith(soundRef: r, startOffsetSec: 0));
                          _loadLength();
                        }
                      },
                    ),
                    if (isCustom && _soundLength != null && _soundLength!.inSeconds > 2)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Row(
                          children: [
                            Text('Start at ${formatClock(Duration(seconds: _a.startOffsetSec))}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular)),
                            Expanded(
                              child: Slider(
                                value: _a.startOffsetSec.toDouble().clamp(0, _soundLength!.inSeconds - 1.0),
                                min: 0,
                                max: _soundLength!.inSeconds - 1.0,
                                divisions: (_soundLength!.inSeconds - 1).clamp(1, 600),
                                label: formatClock(Duration(seconds: _a.startOffsetSec)),
                                onChanged: (v) => setState(() => _a = _a.copyWith(startOffsetSec: v.round())),
                                onChangeEnd: (_) => SandaliAudio.instance.stopPreview(),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text('If a custom file can\'t play, Sandali falls back to the default sound. It never rings silently.',
                  style: TextStyle(fontSize: 13)),
              const SectionTitle('Gradual volume'),
              segmented<int>([(0, 'Off'), (30, '30 sec'), (60, '60 sec')], _a.fadeSec,
                  (v) => setState(() => _a = _a.copyWith(fadeSec: v))),
              if (!isWeb) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vibrate', style: TextStyle(fontWeight: FontWeight.w700)),
                  value: _a.vibrate,
                  onChanged: (v) => setState(() => _a = _a.copyWith(vibrate: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Override alarm volume', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Rings at this volume, then restores yours'),
                  value: _a.volumeOverride != null,
                  onChanged: (v) => setState(() => _a = v ? _a.copyWith(volumeOverride: 0.8) : _a.copyWith(clearVolume: true)),
                ),
                if (_a.volumeOverride != null)
                  Slider(
                    value: _a.volumeOverride!,
                    min: 0.1,
                    divisions: 9,
                    label: '${(_a.volumeOverride! * 100).round()}%',
                    onChanged: (v) => setState(() => _a = _a.copyWith(volumeOverride: v)),
                  ),
              ],
              const SectionTitle('Snooze'),
              segmented<int>([(5, '5 min'), (10, '10 min'), (15, '15 min')], _a.snoozeMin,
                  (v) => setState(() => _a = _a.copyWith(snoozeMin: v))),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Expanded(child: Text('Max snoozes', style: TextStyle(fontWeight: FontWeight.w700))),
                  segmented<int>([(1, '1'), (3, '3'), (5, '5'), (10, '10')], _a.maxSnooze,
                      (v) => setState(() => _a = _a.copyWith(maxSnooze: v))),
                ],
              ),
              const SectionTitle('Wake-up'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Text('🧮', style: TextStyle(fontSize: 26)),
                title: const Text('Wake-up check', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Solve a simple math problem to stop the alarm'),
                value: _a.mathCheck,
                onChanged: (v) => setState(() => _a = _a.copyWith(mathCheck: v)),
              ),
              Row(
                children: [
                  const Expanded(child: Text('Auto-stop after', style: TextStyle(fontWeight: FontWeight.w700))),
                  segmented<int>([(5, '5m'), (10, '10m'), (15, '15m'), (30, '30m')], _a.autoStopMin,
                      (v) => setState(() => _a = _a.copyWith(autoStopMin: v))),
                ],
              ),
              const SizedBox(height: 6),
              const Text('If nobody answers, the alarm stops and is logged as missed.', style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}
