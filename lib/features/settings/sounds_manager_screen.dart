import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio.dart';
import '../../core/providers.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/sound_picker.dart';
import '../../widgets/space_background.dart';

class SoundsManagerScreen extends ConsumerWidget {
  const SoundsManagerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sounds = ref.watch(soundsProvider);
    final total = ref.read(soundsProvider.notifier).totalBytes;
    final max = ref.read(platformProvider).sounds.maxBytes;
    return SpaceBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Custom sounds')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => importCustomSound(context, ref),
          icon: const Icon(Icons.library_add_rounded),
          label: const Text('Import'),
        ),
        body: PageBody(
          maxWidth: 680,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            children: [
              Clay(
                child: Text(
                  'Storage used: ${(total / 1048576).toStringAsFixed(1)} MB · up to ${max ~/ 1048576} MB per file.\n'
                  'Files are copied into Sandali, so alarms keep working if you move or delete the original.',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 12),
              if (sounds.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('No custom sounds yet.', textAlign: TextAlign.center)),
              for (final s in sounds)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Clay(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: ListTile(
                      leading: ValueListenableBuilder<String?>(
                        valueListenable: SandaliAudio.instance.previewing,
                        builder: (_, p, _) => IconButton.filledTonal(
                          tooltip: p == s.ref ? 'Stop' : 'Preview',
                          icon: Icon(p == s.ref ? Icons.stop_rounded : Icons.play_arrow_rounded),
                          onPressed: () => SandaliAudio.instance.togglePreview(s.ref),
                        ),
                      ),
                      title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('${s.ext.toUpperCase()} · ${(s.sizeBytes / 1048576).toStringAsFixed(1)} MB'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'rename') {
                            final c = TextEditingController(text: s.name);
                            final name = await showDialog<String>(
                              context: context,
                              builder: (d) => AlertDialog(
                                title: const Text('Rename sound'),
                                content: TextField(controller: c, autofocus: true),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
                                  FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Save')),
                                ],
                              ),
                            );
                            if (name != null && name.isNotEmpty) await ref.read(soundsProvider.notifier).rename(s, name);
                          } else if (v == 'delete') {
                            await SandaliAudio.instance.stopPreview();
                            await ref.read(soundsProvider.notifier).remove(s);
                            if (context.mounted) toast(context, 'Deleted. Alarms using it will ring the default sound.');
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'rename', child: Text('Rename')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
