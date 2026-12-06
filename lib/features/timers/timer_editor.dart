import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/sound_picker.dart';

/// Opens the "new timer" editor (bottom sheet on phones, dialog on wide screens).
Future<void> showTimerEditor(BuildContext context, {int? seconds, String? label, bool pomodoro = false}) {
  final wide = MediaQuery.sizeOf(context).width >= 700;
  final editor = TimerEditor(initialSeconds: seconds, initialLabel: label, pomodoro: pomodoro);
  if (wide) {
    return showDialog(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560, maxHeight: 820), child: editor),
      ),
    );
  }
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.92, child: editor),
  );
}

class TimerEditor extends ConsumerStatefulWidget {
  final int? initialSeconds;
  final String? initialLabel;
  final bool pomodoro;
  const TimerEditor({super.key, this.initialSeconds, this.initialLabel, this.pomodoro = false});

  @override
  ConsumerState<TimerEditor> createState() => _TimerEditorState();
}

class _TimerEditorState extends ConsumerState<TimerEditor> {
  late final _label = TextEditingController(text: widget.initialLabel ?? '');
  late int _h, _m, _s;
  late final FixedExtentScrollController _hc, _mc, _sc;
  String _sound = 'default';
  late bool _pomo = widget.pomodoro;
  PomodoroConfig _cfg = const PomodoroConfig();

  @override
  void initState() {
    super.initState();
    final secs = widget.initialSeconds ?? 25 * 60;
    _h = secs ~/ 3600;
    _m = (secs % 3600) ~/ 60;
    _s = secs % 60;
    _hc = FixedExtentScrollController(initialItem: _h);
    _mc = FixedExtentScrollController(initialItem: _m);
    _sc = FixedExtentScrollController(initialItem: _s);
  }

  @override
  void dispose() {
    _label.dispose();
    _hc.dispose();
    _mc.dispose();
    _sc.dispose();
    super.dispose();
  }

  int get _total => _h * 3600 + _m * 60 + _s;

  void _setSeconds(int secs) {
    setState(() {
      _h = secs ~/ 3600;
      _m = (secs % 3600) ~/ 60;
      _s = secs % 60;
    });
    for (final (c, v) in [(_hc, _h), (_mc, _m), (_sc, _s)]) {
      c.animateToItem(v, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    }
  }

  void _start() {
    if (!_pomo && _total <= 0) {
      toast(context, 'Set a time first');
      return;
    }
    ref.read(timersProvider.notifier).create(
          label: _label.text,
          seconds: _total,
          soundRef: _sound,
          pomodoro: _pomo ? _cfg : null,
        );
    Navigator.pop(context);
  }

  Future<void> _savePreset() async {
    if (_total <= 0) return;
    final name = _label.text.trim().isEmpty ? _fmt(_total) : _label.text.trim();
    ref.read(presetsProvider.notifier).add(name, _total);
    toast(context, 'Saved preset "$name"');
  }

  static String _fmt(int secs) {
    final h = secs ~/ 3600, m = (secs % 3600) ~/ 60, s = secs % 60;
    return [if (h > 0) '${h}h', if (m > 0) '${m}m', if (s > 0) '${s}s'].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final presets = ref.watch(presetsProvider);
    final customs = ref.watch(soundsProvider);
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: [
              Text('New timer', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 14),
              TextField(
                controller: _label,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                decoration: const InputDecoration(
                  labelText: 'Label',
                  hintText: 'e.g. Review Biology Ch. 3',
                  prefixIcon: Icon(Icons.label_rounded),
                ),
              ),
              Builder(builder: (context) {
                // Recent labels (most recent first, unique, breaks excluded).
                final seen = <String>{};
                final recent = <String>[];
                for (final e in ref.read(historyProvider)) {
                  if (e.kind != HistoryKind.timer) continue;
                  final l = e.label.split(' · ').first.trim();
                  if (l.isEmpty || RegExp(r'^[\d:]+$').hasMatch(l) || !seen.add(l.toLowerCase())) continue;
                  recent.add(l);
                  if (recent.length == 6) break;
                }
                if (recent.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final l in recent)
                        ActionChip(
                          avatar: const Icon(Icons.history_rounded, size: 16),
                          label: Text(l),
                          tooltip: 'Use label "$l"',
                          onPressed: () => setState(() => _label.text = l),
                        ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _pomo,
                onChanged: (v) => setState(() => _pomo = v),
                title: const Text('Pomodoro mode', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('Focus / short break / long break cycles'),
                secondary: const Text('🍅', style: TextStyle(fontSize: 28)),
              ),
              if (_pomo) _pomodoroConfig() else ...[
                const SizedBox(height: 8),
                Clay(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                  child: SizedBox(
                    height: 170,
                    child: Row(
                      children: [
                        _Wheel(controller: _hc, count: 24, label: 'hr', onChanged: (v) => setState(() => _h = v)),
                        _colon(),
                        _Wheel(controller: _mc, count: 60, label: 'min', onChanged: (v) => setState(() => _m = v)),
                        _colon(),
                        _Wheel(controller: _sc, count: 60, label: 'sec', onChanged: (v) => setState(() => _s = v)),
                      ],
                    ),
                  ),
                ),
                const SectionTitle('Quick presets'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in builtinPresetMinutes)
                      ActionChip(
                        avatar: const Icon(Icons.bolt_rounded, size: 18),
                        label: Text('$m min'),
                        onPressed: () => _setSeconds(m * 60),
                      ),
                    for (final p in presets)
                      InputChip(
                        avatar: const Icon(Icons.star_rounded, size: 18, color: SandaliColors.amber),
                        label: Text('${p.label} · ${_fmt(p.seconds)}'),
                        onPressed: () {
                          _setSeconds(p.seconds);
                          if (_label.text.isEmpty) _label.text = p.label;
                        },
                        onDeleted: () => ref.read(presetsProvider.notifier).remove(p.id),
                        deleteButtonTooltipMessage: 'Remove preset',
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Save as preset'),
                      onPressed: _total > 0 ? _savePreset : null,
                    ),
                  ],
                ),
              ],
              const SectionTitle('Sound'),
              Clay(
                padding: EdgeInsets.zero,
                onTap: () async {
                  final r = await pickSound(context, current: _sound);
                  if (r != null) setState(() => _sound = r);
                },
                child: ListTile(
                  minTileHeight: 60,
                  leading: const Icon(Icons.music_note_rounded),
                  title: Text(soundTitle(_sound, customs), style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: ClayButton(
              label: _pomo ? 'Start Pomodoro (${_cfg.focusMin} min focus)' : 'Start ${_total > 0 ? _fmt(_total) : ''}',
              icon: Icons.play_arrow_rounded,
              color: SandaliColors.purple,
              expand: true,
              onPressed: _start,
            ),
          ),
        ),
      ],
    );
  }

  Widget _colon() => const Text(':', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900));

  Widget _pomodoroConfig() {
    Widget stepper(String title, int value, int min, int max, ValueChanged<int> f) => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filledTonal(
                  tooltip: 'Less', onPressed: value > min ? () => f(value - 1) : null, icon: const Icon(Icons.remove_rounded)),
              SizedBox(
                width: 56,
                child: Text('$value', textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, fontFeatures: tabular)),
              ),
              IconButton.filledTonal(
                  tooltip: 'More', onPressed: value < max ? () => f(value + 1) : null, icon: const Icon(Icons.add_rounded)),
            ],
          ),
        );
    return Clay(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          stepper('Focus (min)', _cfg.focusMin, 1, 180, (v) => setState(() => _cfg = PomodoroConfig(
              focusMin: v, shortMin: _cfg.shortMin, longMin: _cfg.longMin, cyclesBeforeLong: _cfg.cyclesBeforeLong, autoStart: _cfg.autoStart))),
          stepper('Short break (min)', _cfg.shortMin, 1, 60, (v) => setState(() => _cfg = PomodoroConfig(
              focusMin: _cfg.focusMin, shortMin: v, longMin: _cfg.longMin, cyclesBeforeLong: _cfg.cyclesBeforeLong, autoStart: _cfg.autoStart))),
          stepper('Long break (min)', _cfg.longMin, 1, 90, (v) => setState(() => _cfg = PomodoroConfig(
              focusMin: _cfg.focusMin, shortMin: _cfg.shortMin, longMin: v, cyclesBeforeLong: _cfg.cyclesBeforeLong, autoStart: _cfg.autoStart))),
          stepper('Focus sessions before long break', _cfg.cyclesBeforeLong, 2, 8, (v) => setState(() => _cfg = PomodoroConfig(
              focusMin: _cfg.focusMin, shortMin: _cfg.shortMin, longMin: _cfg.longMin, cyclesBeforeLong: v, autoStart: _cfg.autoStart))),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Auto-start next phase', style: TextStyle(fontWeight: FontWeight.w700)),
            value: _cfg.autoStart,
            onChanged: (v) => setState(() => _cfg = PomodoroConfig(
                focusMin: _cfg.focusMin, shortMin: _cfg.shortMin, longMin: _cfg.longMin, cyclesBeforeLong: _cfg.cyclesBeforeLong, autoStart: v)),
          ),
        ],
      ),
    );
  }
}

class _Wheel extends StatelessWidget {
  final FixedExtentScrollController controller;
  final int count;
  final String label;
  final ValueChanged<int> onChanged;
  const _Wheel({required this.controller, required this.count, required this.label, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return Expanded(
      child: Semantics(
        label: '$label picker',
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 54,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: SandaliColors.purple.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            ListWheelScrollView.useDelegate(
              controller: controller,
              itemExtent: 54,
              perspective: 0.004,
              diameterRatio: 1.4,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (i) => onChanged(i % count),
              childDelegate: ListWheelChildLoopingListDelegate(
                children: [
                  for (var i = 0; i < count; i++)
                    Center(
                      child: Text(i.toString().padLeft(2, '0'),
                          style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: color, fontFeatures: tabular)),
                    ),
                ],
              ),
            ),
            Positioned(
              right: 8,
              bottom: 4,
              child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: color.withValues(alpha: 0.6))),
            ),
          ],
        ),
      ),
    );
  }
}
