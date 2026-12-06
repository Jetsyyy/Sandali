import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../platform/platform_services.dart';
import 'models.dart';
import 'stats.dart';
import 'storage.dart';
import 'time_utils.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

final storeProvider = Provider<Store>((ref) => throw UnimplementedError('override in main'));
final platformProvider =
    Provider<PlatformServices>((ref) => throw UnimplementedError('override in main'));

// ---------------------------------------------------------------- clock ---

/// The current time, refreshed 4× per second for smooth rings. Countdown
/// values are always derived from stored end times, never from tick counts.
class NowNotifier extends Notifier<DateTime> {
  Timer? _t;
  @override
  DateTime build() {
    _t = Timer.periodic(const Duration(milliseconds: 250), (_) => state = DateTime.now());
    ref.onDispose(() => _t?.cancel());
    return DateTime.now();
  }

  void refresh() => state = DateTime.now();
}

final nowProvider = NotifierProvider<NowNotifier, DateTime>(NowNotifier.new);

// ------------------------------------------------------------- settings ---

class SettingsNotifier extends Notifier<AppSettings> {
  Store get _s => ref.read(storeProvider);
  @override
  AppSettings build() => _s.readSettings();

  void update(AppSettings Function(AppSettings) f) {
    state = f(state);
    _s.writeSettings(state);
  }

  /// Hands out stable, unique notification ids.
  int allocNotifId() {
    final id = state.nextNotifId;
    update((s) => s.copyWith(nextNotifId: id + 1));
    return id;
  }

  String resolve(String ref, {required bool alarm}) =>
      ref == 'default' ? (alarm ? state.defaultAlarmSound : state.defaultTimerSound) : ref;
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// Effective 24h flag (system setting unless overridden).
final use24hProvider = Provider.family<bool, bool>((ref, systemIs24h) {
  final c = ref.watch(settingsProvider).clock;
  return c == ClockPref.system ? systemIs24h : c == ClockPref.h24;
});

// --------------------------------------------------------------- sounds ---

class SoundsNotifier extends Notifier<List<CustomSound>> {
  Store get _s => ref.read(storeProvider);
  @override
  List<CustomSound> build() => _s.readAll(_s.sounds, CustomSound.fromJson)
    ..sort((a, b) => b.addedAt.compareTo(a.addedAt));

  CustomSound? byId(String id) {
    for (final s in state) {
      if (s.id == id) return s;
    }
    return null;
  }

  Future<void> add(CustomSound s) async {
    await _s.put(_s.sounds, s.id, s.toJson());
    state = [s, ...state];
  }

  Future<void> rename(CustomSound s, String name) async {
    final n = s.rename(name);
    await _s.put(_s.sounds, s.id, n.toJson());
    state = [for (final x in state) x.id == s.id ? n : x];
  }

  Future<void> remove(CustomSound s) async {
    await ref.read(platformProvider).sounds.delete(s);
    await _s.sounds.delete(s.id);
    state = state.where((x) => x.id != s.id).toList();
    // Anything that used it falls back to the default sound.
    final settings = ref.read(settingsProvider.notifier);
    settings.update((st) => st.copyWith(
          defaultAlarmSound: st.defaultAlarmSound == s.ref ? 'builtin:hoot' : null,
          defaultTimerSound: st.defaultTimerSound == s.ref ? 'builtin:chime' : null,
        ));
  }

  int get totalBytes => state.fold(0, (a, s) => a + s.sizeBytes);
}

final soundsProvider = NotifierProvider<SoundsNotifier, List<CustomSound>>(SoundsNotifier.new);

String soundTitle(String ref, List<CustomSound> customs) {
  if (ref == 'default') return 'Default';
  final b = BuiltinSound.fromRef(ref);
  if (b != null) return '${b.emoji} ${b.title}';
  if (ref.startsWith('custom:')) {
    final id = ref.substring(7);
    for (final c in customs) {
      if (c.id == id) return '🎵 ${c.name}';
    }
    return '🎵 Missing file (uses default)';
  }
  return ref;
}

// --------------------------------------------------------------- timers ---

class TimersNotifier extends Notifier<List<TimerItem>> {
  Store get _s => ref.read(storeProvider);
  PlatformServices get _p => ref.read(platformProvider);

  @override
  List<TimerItem> build() => _s.readAll(_s.timers, TimerItem.fromJson)
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  TimerItem? byId(String id) {
    for (final t in state) {
      if (t.id == id) return t;
    }
    return null;
  }

  void _put(TimerItem t) {
    _s.put(_s.timers, t.id, t.toJson());
    final exists = state.any((x) => x.id == t.id);
    state = exists ? [for (final x in state) x.id == t.id ? t : x] : [...state, t];
  }

  Future<void> _schedule(TimerItem t) async {
    final s = ref.read(settingsProvider.notifier);
    await _p.scheduler.scheduleTimer(t,
        soundRef: s.resolve(t.soundRef, alarm: false), vibrate: ref.read(settingsProvider).vibrate);
  }

  TimerItem create({
    required String label,
    required int seconds,
    String soundRef = 'default',
    PomodoroConfig? pomodoro,
    bool start = true,
  }) {
    final now = DateTime.now();
    final secs = pomodoro != null ? pomodoro.focusMin * 60 : seconds;
    var t = TimerItem(
      id: newId(),
      notifId: ref.read(settingsProvider.notifier).allocNotifId(),
      label: label.trim().isEmpty ? (pomodoro != null ? 'Pomodoro' : 'Timer') : label.trim(),
      durationSec: secs,
      remainingSec: secs,
      status: TimerStatus.idle,
      soundRef: soundRef,
      createdAt: now,
      pomodoro: pomodoro,
    );
    _put(t);
    if (start) t = this.start(t.id)!;
    return t;
  }

  TimerItem? start(String id) {
    final t = byId(id);
    if (t == null || t.remainingSec <= 0) return t;
    final n = t.copyWith(
      status: TimerStatus.running,
      endAt: DateTime.now().add(Duration(seconds: t.remainingSec)),
    );
    _put(n);
    _schedule(n);
    return n;
  }

  void pause(String id) {
    final t = byId(id);
    if (t == null || !t.isRunning) return;
    final rem = t.remaining(DateTime.now());
    _put(t.copyWith(status: TimerStatus.paused, remainingSec: (rem.inMilliseconds / 1000).ceil(), clearEnd: true));
    _p.scheduler.cancelTimer(t);
  }

  void toggle(String id) {
    final t = byId(id);
    if (t == null) return;
    if (t.isRunning) {
      pause(id);
    } else if (t.status == TimerStatus.finished || t.status == TimerStatus.ringing) {
      reset(id);
      start(id);
    } else {
      start(id);
    }
  }

  void reset(String id) {
    final t = byId(id);
    if (t == null) return;
    final secs = t.isPomodoro ? t.pomodoro!.minutesFor(t.phase) * 60 : t.durationSec;
    _put(t.copyWith(status: TimerStatus.idle, remainingSec: secs, durationSec: secs, clearEnd: true));
    _p.scheduler.cancelTimer(t);
  }

  void addMinute(String id) {
    final t = byId(id);
    if (t == null) return;
    if (t.isRunning) {
      final n = t.copyWith(endAt: t.endAt!.add(const Duration(minutes: 1)), durationSec: t.durationSec + 60);
      _put(n);
      _schedule(n);
    } else if (t.status == TimerStatus.finished || t.status == TimerStatus.ringing) {
      final n = t.copyWith(
          status: TimerStatus.running, durationSec: 60, remainingSec: 0,
          endAt: DateTime.now().add(const Duration(minutes: 1)));
      _put(n);
      _schedule(n);
    } else {
      _put(t.copyWith(remainingSec: t.remainingSec + 60, durationSec: t.durationSec + 60));
    }
  }

  void edit(String id, {String? label, String? soundRef}) {
    final t = byId(id);
    if (t == null) return;
    final n = t.copyWith(label: label, soundRef: soundRef);
    _put(n);
    if (n.isRunning) _schedule(n);
  }

  void delete(String id) {
    final t = byId(id);
    if (t == null) return;
    _p.scheduler.cancelTimer(t);
    _s.timers.delete(id);
    state = state.where((x) => x.id != id).toList();
  }

  /// Called by the engine when the end time has passed. Returns the item as
  /// it was when it finished (for the ring screen / history).
  TimerItem? markDone(String id, {required bool ringing}) {
    final t = byId(id);
    if (t == null) return null;
    if (t.isPomodoro) {
      final cfg = t.pomodoro!;
      var cycle = t.cycle;
      PomodoroPhase next;
      if (t.phase == PomodoroPhase.focus) {
        cycle++;
        next = cycle % cfg.cyclesBeforeLong == 0 ? PomodoroPhase.longBreak : PomodoroPhase.shortBreak;
      } else {
        next = PomodoroPhase.focus;
      }
      final secs = cfg.minutesFor(next) * 60;
      var n = t.copyWith(
          phase: next, cycle: cycle, durationSec: secs, remainingSec: secs,
          status: TimerStatus.idle, clearEnd: true, finishedAt: t.endAt);
      _put(n);
      if (cfg.autoStart) start(n.id);
      return t;
    }
    _put(t.copyWith(
        status: ringing ? TimerStatus.ringing : TimerStatus.finished,
        remainingSec: 0, finishedAt: t.endAt ?? DateTime.now()));
    return t;
  }

  void ackRing(String id) {
    final t = byId(id);
    if (t != null && t.status == TimerStatus.ringing) _put(t.copyWith(status: TimerStatus.finished));
  }

  void snooze(String id, int minutes) {
    final t = byId(id);
    if (t == null) return;
    final n = t.copyWith(
      status: TimerStatus.running,
      durationSec: minutes * 60,
      remainingSec: minutes * 60,
      endAt: DateTime.now().add(Duration(minutes: minutes)),
    );
    _put(n);
    _schedule(n);
  }

  Future<void> rescheduleAll() async {
    for (final t in state.where((t) => t.isRunning)) {
      await _schedule(t);
    }
  }

  void replaceAll(List<TimerItem> items) {
    for (final t in state) {
      _p.scheduler.cancelTimer(t);
    }
    _s.replaceAll(_s.timers, {for (final t in items) t.id: t.toJson()});
    state = items;
    rescheduleAll();
  }
}

final timersProvider = NotifierProvider<TimersNotifier, List<TimerItem>>(TimersNotifier.new);

// --------------------------------------------------------------- alarms ---

class AlarmsNotifier extends Notifier<List<Alarm>> {
  Store get _s => ref.read(storeProvider);
  PlatformServices get _p => ref.read(platformProvider);

  @override
  List<Alarm> build() => _s.readAll(_s.alarms, Alarm.fromJson)..sort(_cmp);

  static int _cmp(Alarm a, Alarm b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);

  Alarm? byId(String id) {
    for (final a in state) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> _put(Alarm a) async {
    await _s.put(_s.alarms, a.id, a.toJson());
    final exists = state.any((x) => x.id == a.id);
    state = (exists ? [for (final x in state) x.id == a.id ? a : x] : [...state, a])..sort(_cmp);
    await _p.scheduler.scheduleAlarm(a,
        soundRef: ref.read(settingsProvider.notifier).resolve(a.soundRef, alarm: true));
  }

  Alarm newAlarm({required int hour, required int minute}) {
    final st = ref.read(settingsProvider);
    return Alarm(
      id: newId(),
      notifId: ref.read(settingsProvider.notifier).allocNotifId(),
      hour: hour,
      minute: minute,
      snoozeMin: st.snoozeMin,
      fadeSec: st.fadeSec,
      vibrate: st.vibrate,
    );
  }

  /// Saves and (re)arms the alarm. Returns the next ring time.
  Future<DateTime?> save(Alarm a) async {
    final armed = a.enabled
        ? a.copyWith(nextAt: nextOccurrence(a, DateTime.now()), clearSnooze: true, snoozeCount: 0)
        : a.copyWith(clearNext: true, clearSnooze: true, snoozeCount: 0);
    await _put(armed);
    return armed.nextAt;
  }

  /// Arms [a] to ring at an exact moment (used by "Test alarm in 1 minute").
  Future<void> armAt(Alarm a, DateTime at) => _put(a.copyWith(enabled: true, nextAt: at));

  Future<DateTime?> setEnabled(String id, bool on) async {
    final a = byId(id);
    if (a == null) return null;
    return save(a.copyWith(enabled: on));
  }

  Future<void> delete(String id) async {
    final a = byId(id);
    if (a == null) return;
    await _p.scheduler.cancelAlarm(a);
    await _s.alarms.delete(id);
    state = state.where((x) => x.id != id).toList();
  }

  /// After a ring (or a missed ring): clear snooze, or advance to the next
  /// occurrence; one-time alarms switch off.
  Future<void> advance(String id) async {
    final a = byId(id);
    if (a == null) return;
    if (a.snoozeUntil != null) {
      await _put(a.copyWith(clearSnooze: true));
      return;
    }
    if (a.repeatDays.isEmpty) {
      await _put(a.copyWith(enabled: false, clearNext: true, snoozeCount: 0));
    } else {
      await _put(a.copyWith(nextAt: nextOccurrence(a, DateTime.now()), snoozeCount: 0));
    }
  }

  Future<void> snooze(String id, int minutes) async {
    final a = byId(id);
    if (a == null) return;
    final now = DateTime.now();
    // Move a one-shot's nextAt out of the way so only the snooze is pending.
    var base = a;
    if (a.snoozeUntil == null) {
      base = a.repeatDays.isEmpty
          ? a.copyWith(clearNext: true)
          : a.copyWith(nextAt: nextOccurrence(a, now));
    }
    await _put(base.copyWith(
        snoozeUntil: now.add(Duration(minutes: minutes)), snoozeCount: a.snoozeCount + 1, enabled: true));
  }

  Future<void> rescheduleAll() async {
    final now = DateTime.now();
    for (final a in [...state]) {
      if (!a.enabled) {
        await _p.scheduler.cancelAlarm(a);
        continue;
      }
      // Repair: an enabled alarm always has a future (or just-due) time.
      if (a.dueAt == null) {
        await _put(a.copyWith(nextAt: nextOccurrence(a, now)));
      } else {
        await _put(a);
      }
    }
  }

  void replaceAll(List<Alarm> items) {
    for (final a in state) {
      _p.scheduler.cancelAlarm(a);
    }
    _s.replaceAll(_s.alarms, {for (final a in items) a.id: a.toJson()});
    state = items..sort(_cmp);
    rescheduleAll();
  }
}

final alarmsProvider = NotifierProvider<AlarmsNotifier, List<Alarm>>(AlarmsNotifier.new);

// -------------------------------------------------------------- presets ---

const builtinPresetMinutes = [5, 10, 15, 25, 45, 60];

class PresetsNotifier extends Notifier<List<TimerPreset>> {
  Store get _s => ref.read(storeProvider);
  @override
  List<TimerPreset> build() => _s.readAll(_s.presets, TimerPreset.fromJson);

  void add(String label, int seconds) {
    final p = TimerPreset(id: newId(), label: label, seconds: seconds);
    _s.put(_s.presets, p.id, p.toJson());
    state = [...state, p];
  }

  void remove(String id) {
    _s.presets.delete(id);
    state = state.where((p) => p.id != id).toList();
  }

  void replaceAll(List<TimerPreset> items) {
    _s.replaceAll(_s.presets, {for (final p in items) p.id: p.toJson()});
    state = items;
  }
}

final presetsProvider = NotifierProvider<PresetsNotifier, List<TimerPreset>>(PresetsNotifier.new);

// --------------------------------------------------------- race groups ---

class GroupsNotifier extends Notifier<List<RaceGroup>> {
  Store get _s => ref.read(storeProvider);
  @override
  List<RaceGroup> build() => _s.readAll(_s.groups, RaceGroup.fromJson);

  void save(RaceGroup g) {
    _s.put(_s.groups, g.id, g.toJson());
    final exists = state.any((x) => x.id == g.id);
    state = exists ? [for (final x in state) x.id == g.id ? g : x] : [...state, g];
  }

  void remove(String id) {
    _s.groups.delete(id);
    state = state.where((g) => g.id != id).toList();
  }

  void replaceAll(List<RaceGroup> items) {
    _s.replaceAll(_s.groups, {for (final g in items) g.id: g.toJson()});
    state = items;
  }
}

final groupsProvider = NotifierProvider<GroupsNotifier, List<RaceGroup>>(GroupsNotifier.new);

// -------------------------------------------------------------- history ---

class HistoryNotifier extends Notifier<List<HistoryEntry>> {
  Store get _s => ref.read(storeProvider);
  static const _max = 3000;

  @override
  List<HistoryEntry> build() =>
      _s.readAll(_s.history, HistoryEntry.fromJson)..sort((a, b) => b.at.compareTo(a.at));

  void add(HistoryKind kind, String label, int seconds, HistoryStatus status, {DateTime? at}) {
    final e = HistoryEntry(
        id: newId(), kind: kind, label: label, seconds: seconds, at: at ?? DateTime.now(), status: status);
    _s.put(_s.history, e.id, e.toJson());
    var next = [e, ...state]..sort((a, b) => b.at.compareTo(a.at));
    if (next.length > _max) {
      for (final old in next.sublist(_max)) {
        _s.history.delete(old.id);
      }
      next = next.sublist(0, _max);
    }
    state = next;
  }

  void clear() {
    _s.history.clear();
    state = [];
  }

  void replaceAll(List<HistoryEntry> items) {
    _s.replaceAll(_s.history, {for (final e in items) e.id: e.toJson()});
    state = items..sort((a, b) => b.at.compareTo(a.at));
  }
}

final historyProvider = NotifierProvider<HistoryNotifier, List<HistoryEntry>>(HistoryNotifier.new);

// ----------------------------------------------------------- countdowns ---

class CountdownsNotifier extends Notifier<List<Countdown>> {
  Store get _s => ref.read(storeProvider);
  @override
  List<Countdown> build() => _s.readAll(_s.countdowns, Countdown.fromJson)..sort((a, b) => a.date.compareTo(b.date));

  void save(Countdown c) {
    _s.put(_s.countdowns, c.id, c.toJson());
    final exists = state.any((x) => x.id == c.id);
    state = (exists ? [for (final x in state) x.id == c.id ? c : x] : [...state, c])..sort((a, b) => a.date.compareTo(b.date));
  }

  void remove(String id) {
    _s.countdowns.delete(id);
    state = state.where((c) => c.id != id).toList();
  }

  void replaceAll(List<Countdown> items) {
    _s.replaceAll(_s.countdowns, {for (final c in items) c.id: c.toJson()});
    state = items..sort((a, b) => a.date.compareTo(b.date));
  }
}

final countdownsProvider = NotifierProvider<CountdownsNotifier, List<Countdown>>(CountdownsNotifier.new);

// -------------------------------------------------------------- notices ---

/// One-off messages such as "Biology finished at 10:32 while Sandali was closed".
class NoticesNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => const [];
  void add(String m) => state = [...state, m];
  void dismiss(String m) => state = state.where((x) => x != m).toList();
  void clear() => state = const [];
}

final noticesProvider = NotifierProvider<NoticesNotifier, List<String>>(NoticesNotifier.new);

/// Which timer the keyboard shortcuts act on (web/desktop).
class FocusedTimerNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? id) => state = id;
}

final focusedTimerProvider = NotifierProvider<FocusedTimerNotifier, String?>(FocusedTimerNotifier.new);

// ---------------------------------------------------------------- stats ---

/// Recomputed when history changes, plus once a minute so "today" rolls over.
final statsProvider = Provider<FocusStats>((ref) {
  final history = ref.watch(historyProvider);
  final minute = ref.watch(nowProvider.select((n) => n.millisecondsSinceEpoch ~/ 60000));
  return FocusStats.compute(history, DateTime.fromMillisecondsSinceEpoch(minute * 60000));
});
