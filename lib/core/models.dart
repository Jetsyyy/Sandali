// Plain data models, stored as JSON strings in Hive (no code generation).
// The same models are used on Android and on the web, and the same JSON is
// used for backup export/import, so data moves freely between the two.

enum TimerStatus { idle, running, paused, ringing, finished }

enum PomodoroPhase { focus, shortBreak, longBreak }

/// Sound reference strings:
///  - `default`          use the default from Settings
///  - `builtin:<name>`   one of [BuiltinSound]
///  - `custom:<id>`      a user-imported file (see [CustomSound])
class BuiltinSound {
  final String key;
  final String title;
  final String emoji;
  const BuiltinSound(this.key, this.title, this.emoji);

  String get ref => 'builtin:$key';
  String get asset => 'assets/sounds/$key.wav';

  static const chime = BuiltinSound('chime', 'Gentle chime', '🎐');
  static const hoot = BuiltinSound('hoot', 'Owl hoot', '🦉');
  static const bell = BuiltinSound('bell', 'Classic bell', '🔔');
  static const beep = BuiltinSound('beep', 'Digital beep', '📟');
  static const all = [chime, hoot, bell, beep];

  static BuiltinSound? fromRef(String ref) {
    if (!ref.startsWith('builtin:')) return null;
    final k = ref.substring(8);
    for (final b in all) {
      if (b.key == k) return b;
    }
    return null;
  }
}

DateTime? _dt(Object? v) => v == null ? null : DateTime.parse(v as String);

class PomodoroConfig {
  final int focusMin;
  final int shortMin;
  final int longMin;
  final int cyclesBeforeLong;
  final bool autoStart;

  const PomodoroConfig({
    this.focusMin = 25,
    this.shortMin = 5,
    this.longMin = 15,
    this.cyclesBeforeLong = 4,
    this.autoStart = true,
  });

  int minutesFor(PomodoroPhase p) => switch (p) {
        PomodoroPhase.focus => focusMin,
        PomodoroPhase.shortBreak => shortMin,
        PomodoroPhase.longBreak => longMin,
      };

  Map<String, dynamic> toJson() => {
        'focusMin': focusMin,
        'shortMin': shortMin,
        'longMin': longMin,
        'cyclesBeforeLong': cyclesBeforeLong,
        'autoStart': autoStart,
      };

  factory PomodoroConfig.fromJson(Map<String, dynamic> j) => PomodoroConfig(
        focusMin: j['focusMin'] ?? 25,
        shortMin: j['shortMin'] ?? 5,
        longMin: j['longMin'] ?? 15,
        cyclesBeforeLong: j['cyclesBeforeLong'] ?? 4,
        autoStart: j['autoStart'] ?? true,
      );
}

class TimerItem {
  final String id;
  final int notifId;
  final String label;

  /// Total length of the current run, used for the progress ring.
  final int durationSec;

  /// Absolute end time while running. The single source of truth: remaining
  /// time is always `endAt - now`, never a decremented counter.
  final DateTime? endAt;

  /// Remaining seconds while idle or paused.
  final int remainingSec;
  final TimerStatus status;
  final String soundRef;
  final DateTime createdAt;
  final DateTime? finishedAt;

  final PomodoroConfig? pomodoro;
  final PomodoroPhase phase;
  final int cycle; // completed focus sessions

  const TimerItem({
    required this.id,
    required this.notifId,
    required this.label,
    required this.durationSec,
    required this.remainingSec,
    required this.status,
    required this.createdAt,
    this.endAt,
    this.soundRef = 'default',
    this.finishedAt,
    this.pomodoro,
    this.phase = PomodoroPhase.focus,
    this.cycle = 0,
  });

  bool get isPomodoro => pomodoro != null;
  bool get isRunning => status == TimerStatus.running;

  Duration remaining(DateTime now) {
    if (status == TimerStatus.running && endAt != null) {
      final d = endAt!.difference(now);
      return d.isNegative ? Duration.zero : d;
    }
    if (status == TimerStatus.ringing || status == TimerStatus.finished) {
      return Duration.zero;
    }
    return Duration(seconds: remainingSec);
  }

  double progress(DateTime now) {
    if (durationSec <= 0) return 0;
    final r = remaining(now).inMilliseconds / 1000.0;
    return (1 - r / durationSec).clamp(0.0, 1.0);
  }

  String get phaseLabel => switch (phase) {
        PomodoroPhase.focus => 'Focus',
        PomodoroPhase.shortBreak => 'Short break',
        PomodoroPhase.longBreak => 'Long break',
      };

  String get displayLabel => isPomodoro ? '$label · $phaseLabel' : label;

  TimerItem copyWith({
    String? label,
    int? durationSec,
    DateTime? endAt,
    bool clearEnd = false,
    int? remainingSec,
    TimerStatus? status,
    String? soundRef,
    DateTime? finishedAt,
    PomodoroConfig? pomodoro,
    bool clearPomodoro = false,
    PomodoroPhase? phase,
    int? cycle,
  }) =>
      TimerItem(
        id: id,
        notifId: notifId,
        label: label ?? this.label,
        durationSec: durationSec ?? this.durationSec,
        endAt: clearEnd ? null : (endAt ?? this.endAt),
        remainingSec: remainingSec ?? this.remainingSec,
        status: status ?? this.status,
        soundRef: soundRef ?? this.soundRef,
        createdAt: createdAt,
        finishedAt: finishedAt ?? this.finishedAt,
        pomodoro: clearPomodoro ? null : (pomodoro ?? this.pomodoro),
        phase: phase ?? this.phase,
        cycle: cycle ?? this.cycle,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'notifId': notifId,
        'label': label,
        'durationSec': durationSec,
        'endAt': endAt?.toUtc().toIso8601String(),
        'remainingSec': remainingSec,
        'status': status.name,
        'soundRef': soundRef,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'finishedAt': finishedAt?.toUtc().toIso8601String(),
        'pomodoro': pomodoro?.toJson(),
        'phase': phase.name,
        'cycle': cycle,
      };

  factory TimerItem.fromJson(Map<String, dynamic> j) => TimerItem(
        id: j['id'],
        notifId: j['notifId'],
        label: j['label'] ?? 'Timer',
        durationSec: j['durationSec'] ?? 0,
        endAt: _dt(j['endAt'])?.toLocal(),
        remainingSec: j['remainingSec'] ?? 0,
        status: TimerStatus.values.byName(j['status'] ?? 'idle'),
        soundRef: j['soundRef'] ?? 'default',
        createdAt: _dt(j['createdAt'])?.toLocal() ?? DateTime.now(),
        finishedAt: _dt(j['finishedAt'])?.toLocal(),
        pomodoro: j['pomodoro'] == null
            ? null
            : PomodoroConfig.fromJson(Map<String, dynamic>.from(j['pomodoro'])),
        phase: PomodoroPhase.values.byName(j['phase'] ?? 'focus'),
        cycle: j['cycle'] ?? 0,
      );
}

class Alarm {
  final String id;
  final int notifId;
  final int hour;
  final int minute;
  final String label;
  final bool enabled;

  /// ISO weekdays 1 (Mon) … 7 (Sun). Empty = rings once.
  final Set<int> repeatDays;
  final String soundRef;
  final int startOffsetSec;
  final int fadeSec; // 0, 30 or 60
  final bool vibrate;
  final double? volumeOverride; // Android only, 0..1, null = system volume
  final int snoozeMin;
  final int maxSnooze;
  final bool mathCheck;
  final int autoStopMin;

  /// The next absolute ring time (scheduled), or null when disabled.
  final DateTime? nextAt;
  final DateTime? snoozeUntil;
  final int snoozeCount;

  const Alarm({
    required this.id,
    required this.notifId,
    required this.hour,
    required this.minute,
    this.label = '',
    this.enabled = true,
    this.repeatDays = const {},
    this.soundRef = 'default',
    this.startOffsetSec = 0,
    this.fadeSec = 0,
    this.vibrate = true,
    this.volumeOverride,
    this.snoozeMin = 5,
    this.maxSnooze = 3,
    this.mathCheck = false,
    this.autoStopMin = 10,
    this.nextAt,
    this.snoozeUntil,
    this.snoozeCount = 0,
  });

  /// The moment this alarm should ring next (snooze wins).
  DateTime? get dueAt => snoozeUntil ?? nextAt;

  Alarm copyWith({
    int? hour,
    int? minute,
    String? label,
    bool? enabled,
    Set<int>? repeatDays,
    String? soundRef,
    int? startOffsetSec,
    int? fadeSec,
    bool? vibrate,
    double? volumeOverride,
    bool clearVolume = false,
    int? snoozeMin,
    int? maxSnooze,
    bool? mathCheck,
    int? autoStopMin,
    DateTime? nextAt,
    bool clearNext = false,
    DateTime? snoozeUntil,
    bool clearSnooze = false,
    int? snoozeCount,
  }) =>
      Alarm(
        id: id,
        notifId: notifId,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        label: label ?? this.label,
        enabled: enabled ?? this.enabled,
        repeatDays: repeatDays ?? this.repeatDays,
        soundRef: soundRef ?? this.soundRef,
        startOffsetSec: startOffsetSec ?? this.startOffsetSec,
        fadeSec: fadeSec ?? this.fadeSec,
        vibrate: vibrate ?? this.vibrate,
        volumeOverride:
            clearVolume ? null : (volumeOverride ?? this.volumeOverride),
        snoozeMin: snoozeMin ?? this.snoozeMin,
        maxSnooze: maxSnooze ?? this.maxSnooze,
        mathCheck: mathCheck ?? this.mathCheck,
        autoStopMin: autoStopMin ?? this.autoStopMin,
        nextAt: clearNext ? null : (nextAt ?? this.nextAt),
        snoozeUntil: clearSnooze ? null : (snoozeUntil ?? this.snoozeUntil),
        snoozeCount: snoozeCount ?? this.snoozeCount,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'notifId': notifId,
        'hour': hour,
        'minute': minute,
        'label': label,
        'enabled': enabled,
        'repeatDays': repeatDays.toList()..sort(),
        'soundRef': soundRef,
        'startOffsetSec': startOffsetSec,
        'fadeSec': fadeSec,
        'vibrate': vibrate,
        'volumeOverride': volumeOverride,
        'snoozeMin': snoozeMin,
        'maxSnooze': maxSnooze,
        'mathCheck': mathCheck,
        'autoStopMin': autoStopMin,
        'nextAt': nextAt?.toUtc().toIso8601String(),
        'snoozeUntil': snoozeUntil?.toUtc().toIso8601String(),
        'snoozeCount': snoozeCount,
      };

  factory Alarm.fromJson(Map<String, dynamic> j) => Alarm(
        id: j['id'],
        notifId: j['notifId'],
        hour: j['hour'],
        minute: j['minute'],
        label: j['label'] ?? '',
        enabled: j['enabled'] ?? true,
        repeatDays: {...((j['repeatDays'] as List?) ?? const []).cast<int>()},
        soundRef: j['soundRef'] ?? 'default',
        startOffsetSec: j['startOffsetSec'] ?? 0,
        fadeSec: j['fadeSec'] ?? 0,
        vibrate: j['vibrate'] ?? true,
        volumeOverride: (j['volumeOverride'] as num?)?.toDouble(),
        snoozeMin: j['snoozeMin'] ?? 5,
        maxSnooze: j['maxSnooze'] ?? 3,
        mathCheck: j['mathCheck'] ?? false,
        autoStopMin: j['autoStopMin'] ?? 10,
        nextAt: _dt(j['nextAt'])?.toLocal(),
        snoozeUntil: _dt(j['snoozeUntil'])?.toLocal(),
        snoozeCount: j['snoozeCount'] ?? 0,
      );
}

class TimerPreset {
  final String id;
  final String label;
  final int seconds;
  const TimerPreset({required this.id, required this.label, required this.seconds});

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'seconds': seconds};
  factory TimerPreset.fromJson(Map<String, dynamic> j) =>
      TimerPreset(id: j['id'], label: j['label'], seconds: j['seconds']);
}

enum PlanetStyle { rocky, gas, ringed, icy, lava }

extension PlanetStyleX on PlanetStyle {
  String get title => switch (this) {
        PlanetStyle.rocky => 'Rocky',
        PlanetStyle.gas => 'Gas giant',
        PlanetStyle.ringed => 'Ringed',
        PlanetStyle.icy => 'Icy',
        PlanetStyle.lava => 'Lava',
      };
}

class Racer {
  final String id;
  final String name;
  final int color; // ARGB
  final PlanetStyle style;
  final String emoji; // may be empty = default face

  const Racer({
    required this.id,
    required this.name,
    required this.color,
    this.style = PlanetStyle.rocky,
    this.emoji = '',
  });

  Racer copyWith({String? name, int? color, PlanetStyle? style, String? emoji}) => Racer(
        id: id,
        name: name ?? this.name,
        color: color ?? this.color,
        style: style ?? this.style,
        emoji: emoji ?? this.emoji,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'color': color, 'style': style.name, 'emoji': emoji};
  factory Racer.fromJson(Map<String, dynamic> j) => Racer(
        id: j['id'],
        name: j['name'],
        color: j['color'],
        style: PlanetStyle.values.byName(j['style'] ?? 'rocky'),
        emoji: j['emoji'] ?? '',
      );
}

class RaceGroup {
  final String id;
  final String name;
  final List<Racer> racers;
  const RaceGroup({required this.id, required this.name, required this.racers});

  RaceGroup copyWith({String? name, List<Racer>? racers}) =>
      RaceGroup(id: id, name: name ?? this.name, racers: racers ?? this.racers);

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'racers': racers.map((r) => r.toJson()).toList()};
  factory RaceGroup.fromJson(Map<String, dynamic> j) => RaceGroup(
        id: j['id'],
        name: j['name'],
        racers: ((j['racers'] as List?) ?? const [])
            .map((e) => Racer.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

enum HistoryKind { timer, alarm }

enum HistoryStatus { completed, missed, dismissed, snoozed }

class HistoryEntry {
  final String id;
  final HistoryKind kind;
  final String label;
  final int seconds; // focused seconds for timers
  final DateTime at;
  final HistoryStatus status;

  const HistoryEntry({
    required this.id,
    required this.kind,
    required this.label,
    required this.seconds,
    required this.at,
    required this.status,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'label': label,
        'seconds': seconds,
        'at': at.toUtc().toIso8601String(),
        'status': status.name,
      };
  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        id: j['id'],
        kind: HistoryKind.values.byName(j['kind']),
        label: j['label'],
        seconds: j['seconds'] ?? 0,
        at: DateTime.parse(j['at']).toLocal(),
        status: HistoryStatus.values.byName(j['status']),
      );
}

class CustomSound {
  final String id;
  final String name;
  final String ext;
  final int sizeBytes;
  final DateTime addedAt;

  /// Android: absolute path inside app-private storage. Web: unused (bytes
  /// live in IndexedDB keyed by [id]).
  final String? path;

  const CustomSound({
    required this.id,
    required this.name,
    required this.ext,
    required this.sizeBytes,
    required this.addedAt,
    this.path,
  });

  String get ref => 'custom:$id';

  CustomSound rename(String n) =>
      CustomSound(id: id, name: n, ext: ext, sizeBytes: sizeBytes, addedAt: addedAt, path: path);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'ext': ext,
        'sizeBytes': sizeBytes,
        'addedAt': addedAt.toUtc().toIso8601String(),
        'path': path,
      };
  factory CustomSound.fromJson(Map<String, dynamic> j) => CustomSound(
        id: j['id'],
        name: j['name'],
        ext: j['ext'] ?? 'mp3',
        sizeBytes: j['sizeBytes'] ?? 0,
        addedAt: DateTime.parse(j['addedAt']).toLocal(),
        path: j['path'],
      );
}

enum ThemePref { system, light, dark }

enum ClockPref { system, h12, h24 }

class AppSettings {
  final String defaultTimerSound;
  final String defaultAlarmSound;
  final bool vibrate;
  final int snoozeMin;
  final int fadeSec;
  final ThemePref theme;
  final ClockPref clock;
  final bool keepScreenOn;
  final bool raceSound;
  final int raceLength; // 0 short, 1 normal, 2 long
  final bool permissionsIntroSeen;
  final int nextNotifId;
  final int dailyGoalMin;
  final double ambientVolume;
  final RaceMode raceMode;
  final int teamCount;

  const AppSettings({
    this.defaultTimerSound = 'builtin:chime',
    this.defaultAlarmSound = 'builtin:hoot',
    this.vibrate = true,
    this.snoozeMin = 5,
    this.fadeSec = 0,
    this.theme = ThemePref.system,
    this.clock = ClockPref.system,
    this.keepScreenOn = false,
    this.raceSound = true,
    this.raceLength = 1,
    this.permissionsIntroSeen = false,
    this.nextNotifId = 100,
    this.dailyGoalMin = 120,
    this.ambientVolume = 0.6,
    this.raceMode = RaceMode.winner,
    this.teamCount = 2,
  });

  AppSettings copyWith({
    String? defaultTimerSound,
    String? defaultAlarmSound,
    bool? vibrate,
    int? snoozeMin,
    int? fadeSec,
    ThemePref? theme,
    ClockPref? clock,
    bool? keepScreenOn,
    bool? raceSound,
    int? raceLength,
    bool? permissionsIntroSeen,
    int? nextNotifId,
    int? dailyGoalMin,
    double? ambientVolume,
    RaceMode? raceMode,
    int? teamCount,
  }) =>
      AppSettings(
        defaultTimerSound: defaultTimerSound ?? this.defaultTimerSound,
        defaultAlarmSound: defaultAlarmSound ?? this.defaultAlarmSound,
        vibrate: vibrate ?? this.vibrate,
        snoozeMin: snoozeMin ?? this.snoozeMin,
        fadeSec: fadeSec ?? this.fadeSec,
        theme: theme ?? this.theme,
        clock: clock ?? this.clock,
        keepScreenOn: keepScreenOn ?? this.keepScreenOn,
        raceSound: raceSound ?? this.raceSound,
        raceLength: raceLength ?? this.raceLength,
        permissionsIntroSeen: permissionsIntroSeen ?? this.permissionsIntroSeen,
        nextNotifId: nextNotifId ?? this.nextNotifId,
        dailyGoalMin: dailyGoalMin ?? this.dailyGoalMin,
        ambientVolume: ambientVolume ?? this.ambientVolume,
        raceMode: raceMode ?? this.raceMode,
        teamCount: teamCount ?? this.teamCount,
      );

  Map<String, dynamic> toJson() => {
        'defaultTimerSound': defaultTimerSound,
        'defaultAlarmSound': defaultAlarmSound,
        'vibrate': vibrate,
        'snoozeMin': snoozeMin,
        'fadeSec': fadeSec,
        'theme': theme.name,
        'clock': clock.name,
        'keepScreenOn': keepScreenOn,
        'raceSound': raceSound,
        'raceLength': raceLength,
        'permissionsIntroSeen': permissionsIntroSeen,
        'nextNotifId': nextNotifId,
        'dailyGoalMin': dailyGoalMin,
        'ambientVolume': ambientVolume,
        'raceMode': raceMode.name,
        'teamCount': teamCount,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        defaultTimerSound: j['defaultTimerSound'] ?? 'builtin:chime',
        defaultAlarmSound: j['defaultAlarmSound'] ?? 'builtin:hoot',
        vibrate: j['vibrate'] ?? true,
        snoozeMin: j['snoozeMin'] ?? 5,
        fadeSec: j['fadeSec'] ?? 0,
        theme: ThemePref.values.byName(j['theme'] ?? 'system'),
        clock: ClockPref.values.byName(j['clock'] ?? 'system'),
        keepScreenOn: j['keepScreenOn'] ?? false,
        raceSound: j['raceSound'] ?? true,
        raceLength: j['raceLength'] ?? 1,
        permissionsIntroSeen: j['permissionsIntroSeen'] ?? false,
        nextNotifId: j['nextNotifId'] ?? 100,
        dailyGoalMin: j['dailyGoalMin'] ?? 120,
        ambientVolume: (j['ambientVolume'] as num?)?.toDouble() ?? 0.6,
        raceMode: RaceMode.values.asNameMap()[j['raceMode']] ?? RaceMode.winner,
        teamCount: j['teamCount'] ?? 2,
      );
}

enum RaceMode { winner, podium, fullOrder, teams }

extension RaceModeX on RaceMode {
  String get title => switch (this) {
        RaceMode.winner => 'Winner',
        RaceMode.podium => 'Top 3',
        RaceMode.fullOrder => 'Full order',
        RaceMode.teams => 'Teams',
      };
  String get help => switch (this) {
        RaceMode.winner => 'Pick one winner.',
        RaceMode.podium => '1st, 2nd and 3rd place.',
        RaceMode.fullOrder => 'Everyone gets a place: great for "who presents first".',
        RaceMode.teams => 'Fair random teams, drafted in finishing order.',
      };
}

/// "Biology exam in 12 days".
class Countdown {
  final String id;
  final String title;
  final DateTime date; // local calendar day (time ignored)
  final String emoji;
  final int color;

  const Countdown({required this.id, required this.title, required this.date, this.emoji = '📚', this.color = 0xFF7B5CF5});

  /// Whole calendar days from [now] (0 = today, negative = past).
  int daysLeft(DateTime now) {
    final a = DateTime.utc(now.year, now.month, now.day);
    final b = DateTime.utc(date.year, date.month, date.day);
    return b.difference(a).inDays;
  }

  Countdown copyWith({String? title, DateTime? date, String? emoji, int? color}) => Countdown(
      id: id, title: title ?? this.title, date: date ?? this.date, emoji: emoji ?? this.emoji, color: color ?? this.color);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        'emoji': emoji,
        'color': color,
      };

  factory Countdown.fromJson(Map<String, dynamic> j) {
    final d = DateTime.parse(j['date'] as String);
    return Countdown(
      id: j['id'],
      title: j['title'] ?? 'Event',
      date: DateTime(d.year, d.month, d.day),
      emoji: j['emoji'] ?? '📚',
      color: j['color'] ?? 0xFF7B5CF5,
    );
  }
}
