import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import 'planet_painter.dart';
import 'race_screen.dart';

const _faceEmojis = ['', '😀', '😎', '🤓', '😴', '🥳', '🤖', '👽', '🐱', '🐶', '🦉', '⭐', '🔥', '❄️', '📚', '🧹'];

Racer makeRacer(String name, int index) => Racer(
      id: newId(),
      name: name,
      color: planetPalette[index % planetPalette.length],
      style: PlanetStyle.values[index % PlanetStyle.values.length],
    );

class RaceSetupScreen extends ConsumerStatefulWidget {
  const RaceSetupScreen({super.key});
  @override
  ConsumerState<RaceSetupScreen> createState() => _RaceSetupScreenState();
}

class _RaceSetupScreenState extends ConsumerState<RaceSetupScreen> {
  List<Racer> _racers = [makeRacer('Mercury', 0), makeRacer('Venus', 1), makeRacer('Mars', 2)];
  String? _groupId;
  String _groupName = '';
  final _add = TextEditingController();
  final _addFocus = FocusNode();

  @override
  void dispose() {
    _add.dispose();
    _addFocus.dispose();
    super.dispose();
  }

  void _addNames() {
    // Accepts one name or a comma/line separated list (paste a class list!).
    final names = _add.text.split(RegExp(r'[,\n]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (names.isEmpty) {
      toast(context, 'Type a name first');
      _addFocus.requestFocus();
      return;
    }
    final room = 20 - _racers.length;
    if (room <= 0) {
      toast(context, 'Up to 20 racers');
      return;
    }
    final added = names.take(room).toList();
    setState(() {
      for (final n in added) {
        _racers = [..._racers, makeRacer(n, _racers.length)];
      }
      _add.clear();
    });
    final skipped = names.length - added.length;
    toast(context, added.length == 1 ? 'Added ${added.first} (${_racers.length}/20)' : 'Added ${added.length} racers${skipped > 0 ? ' ($skipped over the limit of 20)' : ''}');
    _addFocus.requestFocus();
  }

  void _shuffleLooks() => setState(() {
        final colors = [...planetPalette]..shuffle();
        _racers = [
          for (final (i, r) in _racers.indexed)
            r.copyWith(color: colors[i % colors.length], style: PlanetStyle.values[(i + DateTime.now().millisecond) % PlanetStyle.values.length])
        ];
      });

  Future<void> _saveGroup() async {
    final c = TextEditingController(text: _groupName);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Save racer list'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'e.g. Section A, Chores')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final g = RaceGroup(id: _groupId ?? newId(), name: name, racers: _racers);
    ref.read(groupsProvider.notifier).save(g);
    setState(() {
      _groupId = g.id;
      _groupName = name;
    });
    if (mounted) toast(context, 'Saved "$name"');
  }

  Future<void> _editRacer(int i) async {
    final r = await showDialog<Racer?>(context: context, builder: (_) => _RacerDialog(racer: _racers[i]));
    if (r != null) setState(() => _racers = [for (var k = 0; k < _racers.length; k++) k == i ? r : _racers[k]]);
  }

  void _race() {
    if (_racers.length < 2) {
      toast(context, 'Add at least 2 racers');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => RaceScreen(racers: _racers)));
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsProvider);
    final settings = ref.watch(settingsProvider);
    return SafeArea(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Planet Race')),
        body: PageBody(
          maxWidth: 820,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              Clay(
                color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2B2370) : const Color(0xFFF1ECFF),
                child: const Row(
                  children: [
                    Text('🪐', style: TextStyle(fontSize: 40)),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Fair random picker: every planet has the same chance. The full finishing order is drawn securely before the race starts.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              if (groups.isNotEmpty) ...[
                const SectionTitle('Saved lists'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in groups)
                      InputChip(
                        selected: g.id == _groupId,
                        label: Text('${g.name} (${g.racers.length})'),
                        onPressed: () => setState(() {
                          _racers = [...g.racers];
                          _groupId = g.id;
                          _groupName = g.name;
                        }),
                        onDeleted: () {
                          ref.read(groupsProvider.notifier).remove(g.id);
                          if (_groupId == g.id) setState(() => _groupId = null);
                        },
                        deleteButtonTooltipMessage: 'Delete list',
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New list'),
                      onPressed: () => setState(() {
                        _racers = [];
                        _groupId = null;
                        _groupName = '';
                      }),
                    ),
                  ],
                ),
              ],
              SectionTitle('Racers (${_racers.length}/20)',
                  trailing: TextButton.icon(
                    onPressed: _racers.length >= 2 ? _saveGroup : null,
                    icon: const Icon(Icons.bookmark_add_rounded),
                    label: Text(_groupId == null ? 'Save list' : 'Update list'),
                  )),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _add,
                      focusNode: _addFocus,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) => _addNames(),
                      onEditingComplete: () {}, // keep the keyboard open for the next name
                      decoration: const InputDecoration(
                        hintText: 'Add a name, or paste names separated by commas',
                        prefixIcon: Icon(Icons.person_add_alt_1_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ClayIconButton(tooltip: 'Add', icon: Icons.add_rounded, color: SandaliColors.purple, onPressed: _addNames),
                ],
              ),
              const SizedBox(height: 12),
              for (final (i, r) in _racers.indexed)
                Padding(
                  key: ValueKey(r.id),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Clay(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    onTap: () => _editRacer(i),
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: PlanetAvatar(racer: r, size: 48),
                      title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(r.style.title),
                      trailing: IconButton(
                        tooltip: 'Remove ${r.name}',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() => _racers = [..._racers]..removeAt(i)),
                      ),
                    ),
                  ),
                ).animate().fadeIn(duration: 200.ms),
              if (_racers.length >= 2)
                Row(
                  children: [
                    TextButton.icon(onPressed: _shuffleLooks, icon: const Icon(Icons.palette_rounded), label: const Text('Shuffle looks')),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => setState(() => _racers = []),
                      icon: const Icon(Icons.delete_sweep_rounded),
                      label: const Text('Clear all'),
                    ),
                  ],
                ),
              const SectionTitle('What are we picking?'),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final m in RaceMode.values)
                    _ModeTile(
                      mode: m,
                      selected: settings.raceMode == m,
                      onTap: () => ref.read(settingsProvider.notifier).update((x) => x.copyWith(raceMode: m)),
                    ),
                ],
              ),
              if (settings.raceMode == RaceMode.teams) ...[
                const SizedBox(height: 12),
                Clay(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      const Expanded(child: Text('Number of teams', style: TextStyle(fontWeight: FontWeight.w700))),
                      IconButton(
                        tooltip: 'Fewer teams',
                        onPressed: settings.teamCount > 2
                            ? () => ref.read(settingsProvider.notifier).update((x) => x.copyWith(teamCount: x.teamCount - 1))
                            : null,
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                      ),
                      Text('${settings.teamCount}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                      IconButton(
                        tooltip: 'More teams',
                        onPressed: settings.teamCount < 6
                            ? () => ref.read(settingsProvider.notifier).update((x) => x.copyWith(teamCount: x.teamCount + 1))
                            : null,
                        icon: const Icon(Icons.add_circle_outline_rounded),
                      ),
                    ],
                  ),
                ),
                if (_racers.length < settings.teamCount * 2)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text('Add at least ${settings.teamCount * 2} racers for ${settings.teamCount} teams.',
                        style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600)),
                  ),
              ],
              const SectionTitle('Options'),
              Clay(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Race length', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 0, label: Text('Short')),
                        ButtonSegment(value: 1, label: Text('Normal')),
                        ButtonSegment(value: 2, label: Text('Long')),
                      ],
                      selected: {settings.raceLength},
                      onSelectionChanged: (s) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(raceLength: s.first)),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Sound effects', style: TextStyle(fontWeight: FontWeight.w700)),
                      value: settings.raceSound,
                      onChanged: (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(raceSound: v)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              ClayButton(
                label: 'Start the race!',
                icon: Icons.rocket_launch_rounded,
                color: SandaliColors.amber,
                height: 66,
                expand: true,
                onPressed: _racers.length >= 2 && (settings.raceMode != RaceMode.teams || _racers.length >= settings.teamCount * 2) ? _race : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  final RaceMode mode;
  final bool selected;
  final VoidCallback onTap;
  const _ModeTile({required this.mode, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final icon = switch (mode) {
      RaceMode.winner => '🏆',
      RaceMode.podium => '🥇',
      RaceMode.fullOrder => '🔢',
      RaceMode.teams => '🤝',
    };
    return Semantics(
      selected: selected,
      button: true,
      label: '${mode.title}. ${mode.help}',
      excludeSemantics: true,
      child: SizedBox(
        width: 180,
        child: Clay(
          onTap: onTap,
          color: selected ? SandaliColors.purple : null,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(icon, style: const TextStyle(fontSize: 26)),
              const SizedBox(height: 4),
              Text(mode.title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: selected ? Colors.white : null)),
              Text(mode.help, style: TextStyle(fontSize: 12, color: selected ? Colors.white70 : null)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RacerDialog extends StatefulWidget {
  final Racer racer;
  const _RacerDialog({required this.racer});
  @override
  State<_RacerDialog> createState() => _RacerDialogState();
}

class _RacerDialogState extends State<_RacerDialog> {
  late Racer _r = widget.racer;
  late final _name = TextEditingController(text: widget.racer.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Customize planet'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: PlanetAvatar(racer: _r, size: 110)),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (v) => setState(() => _r = _r.copyWith(name: v)),
              ),
              const SizedBox(height: 14),
              const Text('Color', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in planetPalette)
                    Semantics(
                      button: true,
                      label: 'Color',
                      selected: _r.color == c,
                      child: GestureDetector(
                        onTap: () => setState(() => _r = _r.copyWith(color: c)),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(color: _r.color == c ? Colors.white : Colors.transparent, width: 3),
                            boxShadow: [BoxShadow(color: Color(c).withValues(alpha: 0.6), blurRadius: _r.color == c ? 10 : 0)],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Style', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in PlanetStyle.values)
                    ChoiceChip(
                      avatar: PlanetAvatar(racer: _r.copyWith(style: s, emoji: ''), size: 24),
                      label: Text(s.title),
                      selected: _r.style == s,
                      onSelected: (_) => setState(() => _r = _r.copyWith(style: s)),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Face', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final e in _faceEmojis)
                    ChoiceChip(
                      label: Text(e.isEmpty ? '🙂 cute' : e, style: const TextStyle(fontSize: 18)),
                      selected: _r.emoji == e,
                      onSelected: (_) => setState(() => _r = _r.copyWith(emoji: e)),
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
          onPressed: () => Navigator.pop(context, _r.copyWith(name: _name.text.trim().isEmpty ? widget.racer.name : _name.text.trim())),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
