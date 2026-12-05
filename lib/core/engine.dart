import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../platform/platform_services.dart';
import 'audio.dart';
import 'models.dart';
import 'providers.dart';
import 'time_utils.dart';

/// Something that is ringing right now.
class RingEvent {
  final String kind; // timer | alarm
  final String refId;
  final int notifId;
  final String title;
  final String subtitle;
  final String soundRef; // resolved (never 'default')
  final int startOffsetSec;
  final int fadeSec;
  final bool vibrate;
  final double? volumeOverride;
  final int snoozeMin;
  final bool canSnooze;
  final bool mathCheck;
  final int autoStopMin;
  final DateTime startedAt;

  const RingEvent({
    required this.kind,
    required this.refId,
    required this.notifId,
    required this.title,
    required this.subtitle,
    required this.soundRef,
    required this.startedAt,
    this.startOffsetSec = 0,
    this.fadeSec = 0,
    this.vibrate = true,
    this.volumeOverride,
    this.snoozeMin = 5,
    this.canSnooze = true,
    this.mathCheck = false,
    this.autoStopMin = 10,
  });

  String get key => '$kind:$refId';
}

class RingNotifier extends Notifier<List<RingEvent>> {
  @override
  List<RingEvent> build() => const [];
  void add(RingEvent e) {
    if (state.any((x) => x.key == e.key)) return;
    state = [...state, e];
  }

  void remove(String key) => state = state.where((x) => x.key != key).toList();
}

final ringProvider = NotifierProvider<RingNotifier, List<RingEvent>>(RingNotifier.new);

/// The reliability core shared by Android and web:
///  * checks every stored end/ring time against the system clock on each
///    tick, on platform wake-ups (Web Worker, visibility, focus, resume)
///  * restores state after the app/page was closed
///  * drives sound, vibration, notifications, tab title and leave guard
class Engine {
  final Ref ref;
  Engine(this.ref);

  PlatformServices get _p => ref.read(platformProvider);
  final _forceRing = <String>{};
  String? _playingKey;
  bool _vibrating = false;
  bool _wakelock = false;
  final _subs = <StreamSubscription>[];
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    final audio = SandaliAudio.instance;
    audio.resolver = (id) async {
      final s = ref.read(soundsProvider.notifier).byId(id);
      return s == null ? null : _p.sounds.sourceFor(s);
    };

    // Re-arm everything (covers reboot, app update, timezone change, import).
    await ref.read(alarmsProvider.notifier).rescheduleAll();
    await ref.read(timersProvider.notifier).rescheduleAll();

    _subs.add(_p.notifications.intents.listen(handleIntent));
    final launch = await _p.notifications.launchIntent();
    if (launch != null) await handleIntent(launch);

    _subs.add(_p.host.wakeups.listen((_) {
      ref.read(nowProvider.notifier).refresh();
      check();
    }));
    _syncRunning();
    await check(restoring: true);
  }

  bool get _foreground {
    if (kIsWeb) return true; // the tab handles it; background tabs still ring
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  bool _checking = false;

  Future<void> check({bool restoring = false}) async {
    if (_checking || !_started) return;
    // On Android, while in the background the native exact alarm rings; we
    // take over only once the user brings the app to the front.
    if (!_foreground) {
      _updateTitle();
      return;
    }
    _checking = true;
    try {
      final now = DateTime.now();
      for (final t in [...ref.read(timersProvider)]) {
        if (t.isRunning && t.endAt != null && !t.endAt!.isAfter(now)) {
          await _timerDue(t, now, restoring);
        }
      }
      for (final a in [...ref.read(alarmsProvider)]) {
        final due = a.dueAt;
        if (a.enabled && due != null && !due.isAfter(now)) {
          await _alarmDue(a, due, now);
        }
      }
      for (final r in [...ref.read(ringProvider)]) {
        if (now.difference(r.startedAt).inMinutes >= r.autoStopMin) await autoStop(r);
      }
      _updateTitle();
    } finally {
      _checking = false;
    }
  }

  Future<bool> _shouldRing(String key, int notifId, Duration late, int windowMin) async {
    if (_forceRing.remove(key)) return true;
    if (late.inMinutes >= windowMin) return false;
    if (late.inSeconds <= 5) return true;
    // Android: if the user already dismissed the native alert, don't re-ring.
    return _p.notifications.isStillAlerting(notifId);
  }

  Future<void> _timerDue(TimerItem t, DateTime now, bool restoring) async {
    final late = now.difference(t.endAt!);
    final key = 'timer:${t.id}';
    final ring = await _shouldRing(key, t.notifId, late, 10);
    final done = ref.read(timersProvider.notifier).markDone(t.id, ringing: ring);
    if (done == null) return;
    ref.read(historyProvider.notifier)
        .add(HistoryKind.timer, done.displayLabel, done.durationSec, HistoryStatus.completed, at: t.endAt);
    final use24 = ref.read(settingsProvider).clock == ClockPref.h24;
    if (!ring) {
      if (late.inSeconds > 5) {
        ref.read(noticesProvider.notifier).add(
            '"${done.displayLabel}" finished at ${formatDateTime(t.endAt!, use24)} while Sandali was closed.');
      }
      return;
    }
    final settings = ref.read(settingsProvider);
    var subtitle = 'Time is up!';
    if (done.isPomodoro) {
      final next = ref.read(timersProvider.notifier).byId(t.id);
      subtitle = next == null
          ? 'Session done'
          : '${done.phaseLabel} done · next: ${next.phaseLabel}${next.isRunning ? ' (started)' : ''}';
    }
    await _p.notifications.dismiss(t.notifId * 10); // in-app ringing takes over
    ref.read(ringProvider.notifier).add(RingEvent(
          kind: 'timer',
          refId: t.id,
          notifId: t.notifId,
          title: done.displayLabel,
          subtitle: subtitle,
          soundRef: ref.read(settingsProvider.notifier).resolve(t.soundRef, alarm: false),
          vibrate: settings.vibrate,
          snoozeMin: 5,
          startedAt: now,
        ));
    unawaited(_p.notifications.showNow(id: t.notifId * 10 + 9, title: '⏰ ${done.displayLabel}', body: subtitle));
  }

  Future<void> _alarmDue(Alarm a, DateTime due, DateTime now) async {
    final late = now.difference(due);
    final key = 'alarm:${a.id}';
    final ring = await _shouldRing(key, a.notifId, late, a.autoStopMin);
    final label = a.label.isEmpty ? 'Alarm' : a.label;
    final use24 = ref.read(settingsProvider).clock == ClockPref.h24;
    await ref.read(alarmsProvider.notifier).advance(a.id);
    if (!ring) {
      final missed = late.inMinutes >= a.autoStopMin;
      ref.read(historyProvider.notifier).add(HistoryKind.alarm, label, 0,
          missed ? HistoryStatus.missed : HistoryStatus.dismissed, at: due);
      if (missed) {
        ref.read(noticesProvider.notifier).add(_p.host.isWeb
            ? 'Missed alarm "$label" at ${formatDateTime(due, use24)}: the tab was closed or asleep.'
            : 'Alarm "$label" rang at ${formatDateTime(due, use24)} while Sandali was closed.');
      }
      return;
    }
    for (var i = 0; i <= 8; i++) {
      await _p.notifications.dismiss(a.notifId * 10 + i);
    }
    ref.read(ringProvider.notifier).add(RingEvent(
          kind: 'alarm',
          refId: a.id,
          notifId: a.notifId,
          title: label,
          subtitle: a.snoozeCount > 0 ? 'Snoozed ${a.snoozeCount}×' : repeatSummary(a.repeatDays),
          soundRef: ref.read(settingsProvider.notifier).resolve(a.soundRef, alarm: true),
          startOffsetSec: a.startOffsetSec,
          fadeSec: a.fadeSec,
          vibrate: a.vibrate,
          volumeOverride: a.volumeOverride,
          snoozeMin: a.snoozeMin,
          canSnooze: a.snoozeCount < a.maxSnooze,
          mathCheck: a.mathCheck,
          autoStopMin: a.autoStopMin,
          startedAt: now,
        ));
    unawaited(_p.notifications.showNow(id: a.notifId * 10 + 9, title: '⏰ $label', body: 'Alarm ringing'));
  }

  // ------------------------------------------------------------ actions ---

  Future<void> stop(RingEvent r) async {
    ref.read(ringProvider.notifier).remove(r.key);
    await _p.notifications.dismiss(r.notifId * 10 + 9);
    if (r.kind == 'timer') {
      ref.read(timersProvider.notifier).ackRing(r.refId);
    } else {
      ref.read(historyProvider.notifier).add(HistoryKind.alarm, r.title, 0, HistoryStatus.dismissed);
    }
  }

  Future<void> snooze(RingEvent r) async {
    ref.read(ringProvider.notifier).remove(r.key);
    await _p.notifications.dismiss(r.notifId * 10 + 9);
    if (r.kind == 'timer') {
      ref.read(timersProvider.notifier).snooze(r.refId, r.snoozeMin);
    } else {
      ref.read(historyProvider.notifier).add(HistoryKind.alarm, r.title, 0, HistoryStatus.snoozed);
      await ref.read(alarmsProvider.notifier).snooze(r.refId, r.snoozeMin);
    }
  }

  Future<void> autoStop(RingEvent r) async {
    ref.read(ringProvider.notifier).remove(r.key);
    if (r.kind == 'timer') {
      ref.read(timersProvider.notifier).ackRing(r.refId);
    } else {
      ref.read(historyProvider.notifier).add(HistoryKind.alarm, r.title, 0, HistoryStatus.missed);
    }
    ref.read(noticesProvider.notifier).add('"${r.title}" rang for ${r.autoStopMin} min with no answer and was stopped.');
  }

  Future<void> handleIntent(NotificationIntent i) async {
    final key = '${i.kind}:${i.id}';
    final ringing = ref.read(ringProvider).where((r) => r.key == key).toList();
    if (i.action == 'dismiss') {
      if (ringing.isNotEmpty) await stop(ringing.first);
      return;
    }
    if (i.action == 'snooze') {
      if (ringing.isNotEmpty) {
        await snooze(ringing.first);
      } else if (i.kind == 'timer') {
        final t = ref.read(timersProvider.notifier).byId(i.id);
        if (t != null && t.isRunning && t.endAt!.isBefore(DateTime.now())) {
          ref.read(timersProvider.notifier).markDone(i.id, ringing: false);
        }
        ref.read(timersProvider.notifier).snooze(i.id, 5);
      } else {
        final a = ref.read(alarmsProvider.notifier).byId(i.id);
        if (a != null) await ref.read(alarmsProvider.notifier).snooze(i.id, a.snoozeMin);
      }
      return;
    }
    // Tapped (or full-screen intent): show the ringing screen if it's due.
    _forceRing.add(key);
    await check();
    _forceRing.remove(key);
  }

  /// "Test alarm in 1 minute".
  Future<DateTime?> testAlarm() async {
    final n = DateTime.now().add(const Duration(minutes: 1));
    final notifier = ref.read(alarmsProvider.notifier);
    final a = notifier.newAlarm(hour: n.hour, minute: n.minute).copyWith(label: 'Sandali test alarm');
    // Rings exactly 60 s from now (not at the next minute boundary).
    await notifier.armAt(a, n);
    return n;
  }

  // ------------------------------------------------------------- syncing ---

  Future<void> _syncRing(List<RingEvent> rings) async {
    final audio = SandaliAudio.instance;
    if (rings.isEmpty) {
      _playingKey = null;
      await audio.stopRinging();
      if (_vibrating) await _p.host.vibrate(false);
      _vibrating = false;
      await _p.host.setAlarmVolume(null);
      return;
    }
    final top = rings.first;
    if (_playingKey == top.key) return;
    _playingKey = top.key;
    await audio.stopPreview();
    if (top.volumeOverride != null) await _p.host.setAlarmVolume(top.volumeOverride);
    await audio.startRinging(top.soundRef, startOffsetSec: top.startOffsetSec, fadeSec: top.fadeSec);
    if (top.vibrate != _vibrating) {
      _vibrating = top.vibrate;
      await _p.host.vibrate(top.vibrate);
    }
  }

  void _syncRunning() {
    final running = ref.read(timersProvider).where((t) => t.isRunning).toList();
    _p.scheduler.updateRunning([...running]);
    final alarmsOn = ref.read(alarmsProvider).any((a) => a.enabled);
    _p.host.setLeaveGuard(running.isNotEmpty || alarmsOn || ref.read(ringProvider).isNotEmpty);
    final wantLock = ref.read(settingsProvider).keepScreenOn && running.isNotEmpty;
    if (wantLock != _wakelock) {
      _wakelock = wantLock;
      WakelockPlus.toggle(enable: wantLock).catchError((_) {});
    }
    _updateTitle();
  }

  String _lastTitle = '';
  void _updateTitle() {
    if (!_p.host.isWeb) return;
    final now = DateTime.now();
    final rings = ref.read(ringProvider);
    String title;
    if (rings.isNotEmpty) {
      title = '⏰ ${rings.first.title} - Sandali';
    } else {
      final running = ref.read(timersProvider).where((t) => t.isRunning).toList()
        ..sort((a, b) => a.endAt!.compareTo(b.endAt!));
      title = running.isEmpty
          ? 'Sandali · Isang sandali, isang hakbang.'
          : '${formatClock(running.first.remaining(now))} · ${running.first.displayLabel} - Sandali';
    }
    if (title != _lastTitle) {
      _lastTitle = title;
      _p.host.setTitle(title);
    }
  }

  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
  }
}

final engineProvider = Provider<Engine>((ref) {
  final e = Engine(ref);
  ref.listen<DateTime>(nowProvider, (_, _) => e.check());
  ref.listen<List<RingEvent>>(ringProvider, (_, next) => e._syncRing(next));
  ref.listen<List<TimerItem>>(timersProvider, (_, _) => e._syncRunning());
  ref.listen<List<Alarm>>(alarmsProvider, (_, _) => e._syncRunning());
  ref.listen<AppSettings>(settingsProvider, (_, _) => e._syncRunning());
  ref.onDispose(e.dispose);
  return e;
});
