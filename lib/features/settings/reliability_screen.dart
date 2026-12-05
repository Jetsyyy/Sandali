import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../platform/platform_services.dart';
import '../../widgets/clay.dart';
import '../../widgets/common.dart';
import '../../widgets/space_background.dart';
import 'battery_help_screen.dart';

/// Shows each permission/status with a green check or a "Fix" button.
class ReliabilityScreen extends ConsumerStatefulWidget {
  const ReliabilityScreen({super.key});
  @override
  ConsumerState<ReliabilityScreen> createState() => _ReliabilityScreenState();
}

class _ReliabilityScreenState extends ConsumerState<ReliabilityScreen> with WidgetsBindingObserver {
  List<ReliabilityCheck>? _checks;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check after returning from a system settings page.
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final c = await ref.read(platformProvider).host.reliabilityChecks();
    if (mounted) setState(() => _checks = c);
  }

  @override
  Widget build(BuildContext context) {
    final checks = _checks;
    final isWeb = ref.read(platformProvider).host.isWeb;
    return SpaceBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Reliability check')),
        body: PageBody(
          maxWidth: 680,
          child: checks == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                    children: [
                      Text(
                        isWeb
                            ? 'In the browser, Sandali can only ring while this tab is open.'
                            : 'Give Sandali these permissions so timers and alarms ring even when the app is closed, '
                                'the phone is locked, or in Doze mode.',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 14),
                      for (final c in checks)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Clay(
                            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                            child: Row(
                              children: [
                                Icon(c.ok ? Icons.check_circle_rounded : Icons.error_rounded,
                                    color: c.ok ? SandaliColors.mint : SandaliColors.coral, size: 34),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(c.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                                      Text(c.detail),
                                    ],
                                  ),
                                ),
                                if (!c.ok && c.fix != null)
                                  FilledButton(
                                    onPressed: () async {
                                      await c.fix!();
                                      await _load();
                                    },
                                    child: Text(c.fixLabel ?? 'Fix'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (!isWeb)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BatteryHelpScreen())),
                          icon: const Icon(Icons.battery_saver_rounded),
                          label: const Text('Battery help for your phone brand'),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
