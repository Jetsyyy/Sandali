import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/audio.dart';
import 'core/engine.dart';
import 'core/models.dart';
import 'core/providers.dart';
import 'core/theme.dart';
import 'features/alarms/alarms_screen.dart';
import 'features/alarms/ringing_screen.dart';
import 'features/planet_race/race_setup_screen.dart';
import 'features/progress/progress.dart';
import 'features/settings/permission_intro_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/timers/timer_editor.dart';
import 'features/timers/timers_screen.dart';
import 'widgets/owl.dart';
import 'features/owl/talking_owl.dart';
import 'widgets/space_background.dart';

final navKey = GlobalKey<NavigatorState>();

class SandaliApp extends ConsumerWidget {
  const SandaliApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(settingsProvider.select((s) => s.theme));
    return MaterialApp(
      title: 'Sandali',
      navigatorKey: navKey,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: switch (theme) {
        ThemePref.light => ThemeMode.light,
        ThemePref.dark => ThemeMode.dark,
        ThemePref.system => ThemeMode.system,
      },
      // Web: the first tap anywhere also unlocks audio (browsers require a gesture).
      builder: (context, child) => Listener(
        onPointerDown: (_) {
          if (!SandaliAudio.instance.unlocked) SandaliAudio.instance.unlock();
        },
        child: _RingOverlay(child: child!),
      ),
      home: const _Splash(),
    );
  }
}

/// Short branded splash while the engine restores timers and alarms.
class _Splash extends ConsumerStatefulWidget {
  const _Splash();
  @override
  ConsumerState<_Splash> createState() => _SplashState();
}

class _SplashState extends ConsumerState<_Splash> {
  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    final started = DateTime.now();
    try {
      await ref.read(engineProvider).start();
    } catch (e) {
      debugPrint('engine start failed: $e');
    }
    final wait = const Duration(milliseconds: 1100) - DateTime.now().difference(started);
    if (wait > Duration.zero) await Future.delayed(wait);
    if (!mounted) return;
    final p = ref.read(platformProvider);
    final needIntro = !p.host.isWeb && !ref.read(settingsProvider).permissionsIntroSeen;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => needIntro ? const PermissionIntroScreen(firstRun: true) : const HomeShell(),
        transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SpaceBackground(
        forceDark: true,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const OwlMascot(size: 180)
                  .animate()
                  .scale(begin: const Offset(0.7, 0.7), curve: Curves.elasticOut, duration: 900.ms),
              const SizedBox(height: 18),
              const Text(
                'Sandali',
                style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 1),
              ).animate().fadeIn(delay: 200.ms).moveY(begin: 12, end: 0),
              const SizedBox(height: 6),
              Text(
                'Isang sandali, isang hakbang.',
                style: TextStyle(fontSize: 16, color: Colors.white.withValues(alpha: 0.8), fontStyle: FontStyle.italic),
              ).animate().fadeIn(delay: 450.ms),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the full-screen ringing UI above everything when something rings.
class _RingOverlay extends ConsumerWidget {
  final Widget child;
  const _RingOverlay({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rings = ref.watch(ringProvider);
    return Stack(
      children: [
        child,
        if (rings.isNotEmpty)
          Positioned.fill(
            child: RingingScreen(
              event: rings.first,
              more: rings.length - 1,
            ).animate(key: ValueKey(rings.first.key)).fadeIn(duration: 250.ms).scale(begin: const Offset(1.04, 1.04)),
          ),
      ],
    );
  }
}

class _Dest {
  final String label;
  final IconData icon;
  final IconData selected;
  const _Dest(this.label, this.icon, this.selected);
}

const _dests = [
  _Dest('Timers', Icons.timer_outlined, Icons.timer_rounded),
  _Dest('Alarms', Icons.alarm_outlined, Icons.alarm_rounded),
  _Dest('Planet Race', Icons.public_outlined, Icons.public_rounded),
  _Dest('Settings', Icons.settings_outlined, Icons.settings_rounded),
];

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});
  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  static const _pages = [TimersScreen(), AlarmsScreen(), RaceSetupScreen(), SettingsScreen()];

  /// Shortcuts must not fire while the user is typing in a text field.
  bool get _typing {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText || ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// Only act when the shell itself is on top (no dialog, sheet or page above).
  bool get _shellOnTop => ModalRoute.of(context)?.isCurrent ?? true;

  TimerItem? _shortcutTarget() {
    final timers = ref.read(timersProvider);
    if (timers.isEmpty) return null;
    final focused = ref.read(focusedTimerProvider);
    for (final t in timers) {
      if (t.id == focused) return t;
    }
    return timers.firstWhere((t) => t.isRunning, orElse: () => timers.last);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final body = IndexedStack(index: _index, children: _pages);

    final content = wide
        ? Row(
            children: [
              SafeArea(
                child: NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  labelType: NavigationRailLabelType.all,
                  minWidth: 96,
                  leading: const Padding(
                    padding: EdgeInsets.only(top: 12, bottom: 20),
                    child: Column(
                      children: [
                        TalkingOwl(size: 64),
                        Text('Sandali', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      ],
                    ),
                  ),
                  destinations: [
                    for (final d in _dests)
                      NavigationRailDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selected),
                        label: Text(d.label),
                      ),
                  ],
                ),
              ),
              Expanded(child: body),
            ],
          )
        : body;

    // Web/desktop shortcuts: Space = start/pause, R = reset, N = new timer.
    // Keys are passed through untouched while the user is typing.
    return Focus(
      autofocus: true,
      onKeyEvent: (node, e) {
        if (e is! KeyDownEvent || _typing) return KeyEventResult.ignored;
        final kb = HardwareKeyboard.instance;
        if (kb.isControlPressed || kb.isMetaPressed || kb.isAltPressed) return KeyEventResult.ignored;
        final key = e.logicalKey;
        if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyR) {
          final t = _shortcutTarget();
          if (t == null) return KeyEventResult.ignored;
          final n = ref.read(timersProvider.notifier);
          key == LogicalKeyboardKey.space ? n.toggle(t.id) : n.reset(t.id);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyN && _shellOnTop) {
          setState(() => _index = 0);
          showTimerEditor(context);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: SpaceBackground(
        child: ProgressCelebrations(
          child: Scaffold(
          body: Column(
            children: [
              const _SoundUnlockBanner(),
              Expanded(child: content),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: [
                    for (final d in _dests)
                      NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selected), label: d.label),
                  ],
                ),
          ),
        ),
      ),
    );
  }
}

/// Web only: browsers block sound until the first tap.
class _SoundUnlockBanner extends StatelessWidget {
  const _SoundUnlockBanner();
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SandaliAudio.instance.unlockedNotifier,
      builder: (context, unlocked, _) {
        if (unlocked) return const SizedBox.shrink();
        return SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Material(
              color: SandaliColors.amber,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: SandaliAudio.instance.unlock,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    children: [
                      Icon(Icons.volume_up_rounded, color: SandaliColors.navy),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Tap to enable sound so timers and alarms can ring',
                          style: TextStyle(fontWeight: FontWeight.w800, color: SandaliColors.navy),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
