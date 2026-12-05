import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/audio.dart';
import '../core/models.dart';
import '../core/providers.dart';
import '../core/theme.dart';
import 'common.dart';

const audioExtensions = ['mp3', 'm4a', 'wav', 'ogg', 'flac'];

/// Lets the user pick an audio file with the system picker (no storage
/// permission needed) and copies it into app storage / IndexedDB.
Future<CustomSound?> importCustomSound(BuildContext context, WidgetRef ref) async {
  final p = ref.read(platformProvider);
  try {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: audioExtensions);
    if (file == null) return null;
    final ext = (file.extension ?? 'mp3').toLowerCase();
    if (!audioExtensions.contains(ext)) {
      if (context.mounted) toast(context, 'Please choose an MP3, M4A, WAV, OGG or FLAC file.');
      return null;
    }
    final len = await file.length() ?? 0;
    final max = p.sounds.maxBytes;
    if (len > max) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('File too big'),
            content: Text('"${file.name}" is ${(len / 1048576).toStringAsFixed(1)} MB. '
                '${p.host.isWeb ? 'The web version' : 'Sandali'} can store files up to ${max ~/ 1048576} MB. '
                'Try a shorter clip or a lower-bitrate MP3.'),
            actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
          ),
        );
      }
      return null;
    }
    final bytes = await file.readAsBytes();
    final name = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    final saved = await p.sounds.save(name: name, ext: ext, bytes: bytes);
    await ref.read(soundsProvider.notifier).add(saved);
    if (context.mounted) toast(context, 'Added "${saved.name}"');
    return saved;
  } catch (e) {
    if (context.mounted) toast(context, 'Could not import: $e');
    return null;
  }
}

/// Bottom sheet that returns a sound ref.
Future<String?> pickSound(BuildContext context, {required String current, bool allowDefault = true}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _SoundSheet(current: current, allowDefault: allowDefault),
  ).whenComplete(SandaliAudio.instance.stopPreview);
}

class _SoundSheet extends ConsumerWidget {
  final String current;
  final bool allowDefault;
  const _SoundSheet({required this.current, required this.allowDefault});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customs = ref.watch(soundsProvider);
    final audio = SandaliAudio.instance;
    Widget row(String soundRef, String title, {String? subtitle}) => ValueListenableBuilder<String?>(
          valueListenable: audio.previewing,
          builder: (_, playing, _) => ListTile(
            minTileHeight: 60,
            leading: Icon(soundRef == current ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: soundRef == current ? SandaliColors.purple : null),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: subtitle == null ? null : Text(subtitle),
            trailing: soundRef == 'default'
                ? null
                : IconButton.filledTonal(
                    tooltip: playing == soundRef ? 'Stop preview' : 'Preview',
                    icon: Icon(playing == soundRef ? Icons.stop_rounded : Icons.play_arrow_rounded),
                    onPressed: () => audio.togglePreview(soundRef),
                  ),
            onTap: () => Navigator.pop(context, soundRef),
          ),
        );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Choose a sound', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ),
          if (allowDefault) row('default', 'Use default sound', subtitle: 'Set in Settings'),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('SANDALI SOUNDS', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2, fontSize: 12)),
          ),
          for (final b in BuiltinSound.all) row(b.ref, '${b.emoji}  ${b.title}'),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('YOUR MUSIC', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2, fontSize: 12)),
          ),
          for (final c in customs)
            row(c.ref, '🎵  ${c.name}', subtitle: '${c.ext.toUpperCase()} · ${(c.sizeBytes / 1048576).toStringAsFixed(1)} MB'),
          Padding(
            padding: const EdgeInsets.all(12),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              icon: const Icon(Icons.library_music_rounded),
              label: const Text('Import music file (MP3, M4A, WAV, OGG, FLAC)'),
              onPressed: () async {
                final s = await importCustomSound(context, ref);
                if (s != null && context.mounted) Navigator.pop(context, s.ref);
              },
            ),
          ),
        ],
      ),
    );
  }
}
