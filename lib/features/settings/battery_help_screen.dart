import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/space_background.dart';

class _Brand {
  final String name;
  final List<String> match;
  final List<String> steps;
  const _Brand(this.name, this.match, this.steps);
}

const _brands = [
  _Brand('Xiaomi / Redmi / POCO', ['xiaomi', 'redmi', 'poco'], [
    'Settings → Apps → Manage apps → Sandali → Autostart: ON',
    'Same page → Battery saver → No restrictions',
    'Open Recent apps, long-press Sandali → tap the lock icon',
    'Settings → Notifications → Sandali → allow "Lock screen" and "Floating" notifications',
  ]),
  _Brand('Oppo', ['oppo'], [
    'Settings → Battery → More settings → Optimize battery use → Sandali → Don\'t optimize',
    'Settings → App management → Sandali → Battery usage → Allow background activity & Allow auto launch',
    'Recent apps → pull Sandali down (or tap ⋮) → Lock',
  ]),
  _Brand('Realme', ['realme'], [
    'Settings → Battery → App battery management → Sandali → Allow background activity',
    'Settings → App management → Auto launch → Sandali: ON',
    'Recent apps → tap ⋮ on Sandali → Lock',
  ]),
  _Brand('Vivo / iQOO', ['vivo', 'iqoo'], [
    'Settings → Battery → Background power consumption management → Sandali → Allow',
    'i Manager → App manager → Autostart manager → Sandali: ON',
    'Recent apps → pull Sandali down → Lock',
  ]),
  _Brand('Samsung', ['samsung'], [
    'Settings → Apps → Sandali → Battery → Unrestricted',
    'Settings → Battery → Background usage limits → make sure Sandali is not in "Sleeping" or "Deep sleeping" apps',
    'Settings → Apps → Sandali → Alarms & reminders: allowed',
  ]),
  _Brand('Other Android phones', ['*'], [
    'Settings → Apps → Sandali → Battery → Unrestricted / Not optimized',
    'Allow notifications, alarms & reminders, and full-screen notifications',
    'If your phone has an "Autostart" or "App launch" list, turn Sandali ON',
  ]),
];

class BatteryHelpScreen extends ConsumerStatefulWidget {
  const BatteryHelpScreen({super.key});
  @override
  ConsumerState<BatteryHelpScreen> createState() => _BatteryHelpScreenState();
}

class _BatteryHelpScreenState extends ConsumerState<BatteryHelpScreen> {
  String _brand = '';

  @override
  void initState() {
    super.initState();
    ref.read(platformProvider).host.deviceBrand().then((b) {
      if (mounted) setState(() => _brand = b.toLowerCase());
    });
  }

  @override
  Widget build(BuildContext context) {
    final mine = _brands.firstWhere((b) => b.match.any(_brand.contains), orElse: () => _brands.last);
    final ordered = [mine, ..._brands.where((b) => b != mine)];
    final host = ref.read(platformProvider).host;
    return SpaceBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Battery help')),
        body: PageBody(
          maxWidth: 680,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              const Text(
                'Some phones close apps in the background to save battery, which can stop alarms. '
                'These steps keep Sandali awake. Menu names vary a little by version.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                  onPressed: () => Permission.ignoreBatteryOptimizations.request(),
                  icon: const Icon(Icons.battery_charging_full_rounded),
                  label: const Text('Turn off battery optimization'),
                ),
                OutlinedButton.icon(
                  onPressed: host.openAutostartSettings,
                  icon: const Icon(Icons.rocket_launch_rounded),
                  label: const Text('Open autostart settings'),
                ),
              ]),
              const SizedBox(height: 14),
              for (final (i, b) in ordered.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Clay(
                    color: i == 0 ? (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF3A2F7A) : const Color(0xFFFFF1D9)) : null,
                    padding: EdgeInsets.zero,
                    child: ExpansionTile(
                      initiallyExpanded: i == 0,
                      shape: const Border(),
                      title: Text(i == 0 && _brand.isNotEmpty ? '${b.name} (your phone)' : b.name,
                          style: const TextStyle(fontWeight: FontWeight.w900)),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      children: [
                        for (final (k, s) in b.steps.indexed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 13,
                                  backgroundColor: SandaliColors.amber,
                                  child: Text('${k + 1}',
                                      style: const TextStyle(fontWeight: FontWeight.w900, color: SandaliColors.navy, fontSize: 13)),
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(s)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              const Text('Tip: use "Test alarm in 1 minute" in Settings, lock the phone, and wait.',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}
