import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../platform/platform_services.dart';
import '../../widgets/clay.dart';
import '../../widgets/owl.dart';
import '../../widgets/space_background.dart';

/// First-run explanation screen: why each permission matters, with a button
/// for each one. Nothing is requested without the user tapping first.
class PermissionIntroScreen extends ConsumerStatefulWidget {
  final bool firstRun;
  const PermissionIntroScreen({super.key, this.firstRun = false});
  @override
  ConsumerState<PermissionIntroScreen> createState() => _PermissionIntroScreenState();
}

class _PermissionIntroScreenState extends ConsumerState<PermissionIntroScreen> with WidgetsBindingObserver {
  List<ReliabilityCheck> _checks = const [];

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
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final c = await ref.read(platformProvider).host.reliabilityChecks();
    if (mounted) setState(() => _checks = c);
  }

  void _done() {
    ref.read(settingsProvider.notifier).update((s) => s.copyWith(permissionsIntroSeen: true));
    if (widget.firstRun) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeShell()));
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SpaceBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Center(child: OwlMascot(size: 150)),
                  const SizedBox(height: 8),
                  Text('Let\'s make sure Sandali can ring',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  const Text(
                    'Timers and alarms must ring even when the app is closed or your phone is locked. '
                    'Android needs your OK for that. Sandali never reads your files or contacts.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  for (final c in _checks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Clay(
                        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                        child: Row(
                          children: [
                            Icon(c.ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                color: c.ok ? SandaliColors.mint : SandaliColors.lavender, size: 32),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(c.title, style: const TextStyle(fontWeight: FontWeight.w900)),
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
                                child: Text(c.fixLabel ?? 'Allow'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  ClayButton(label: 'Continue', icon: Icons.arrow_forward_rounded, expand: true, onPressed: _done),
                  TextButton(onPressed: _done, child: const Text('I\'ll do this later (Settings → Reliability check)')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
