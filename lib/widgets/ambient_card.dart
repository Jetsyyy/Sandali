import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/audio.dart';
import '../core/providers.dart';
import '../core/theme.dart';
import 'clay.dart';

/// Rain, ocean, brown noise… one tap to start/stop, a slider for volume.
class AmbientCard extends ConsumerWidget {
  final bool compact;
  const AmbientCard({super.key, this.compact = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = AmbientPlayer.instance;
    final volume = ref.watch(settingsProvider.select((s) => s.ambientVolume));
    return ValueListenableBuilder<AmbientSound?>(
      valueListenable: player.current,
      builder: (context, current, _) => Clay(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('🎧', style: TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(current == null ? 'Focus sounds' : 'Playing: ${current.title}',
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
                if (current != null)
                  IconButton(
                    tooltip: 'Stop focus sound',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.stop_circle_rounded, color: SandaliColors.coral),
                    onPressed: player.stop,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in AmbientSound.values)
                  ChoiceChip(
                    avatar: Text(s.emoji),
                    label: Text(s.title),
                    selected: current == s,
                    tooltip: current == s ? 'Stop ${s.title}' : 'Play ${s.title}',
                    onSelected: (_) => player.toggle(s, volume: volume),
                  ),
              ],
            ),
            if (current != null)
              Row(
                children: [
                  const Icon(Icons.volume_down_rounded, size: 20),
                  Expanded(
                    child: Slider(
                      value: volume,
                      semanticFormatterCallback: (v) => 'Focus sound volume ${(v * 100).round()}%',
                      onChanged: (v) {
                        player.setVolume(v);
                        ref.read(settingsProvider.notifier).update((x) => x.copyWith(ambientVolume: v));
                      },
                    ),
                  ),
                  const Icon(Icons.volume_up_rounded, size: 20),
                ],
              )
            else if (!compact)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text('Loops quietly while you work. Pauses by itself when a timer or alarm rings.',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).textTheme.bodySmall?.color)),
              ),
          ],
        ),
      ),
    );
  }
}
