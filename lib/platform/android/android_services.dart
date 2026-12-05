// Android implementation. Only compiled for non-web targets (see the
// conditional import in platform_services.dart).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';
import 'package:vibration/vibration.dart';

import '../../core/models.dart';
import '../../core/time_utils.dart';
import '../platform_services.dart';

PlatformServices createPlatformServices() {
  final n = AndroidNotifications();
  return PlatformServices(
    scheduler: n,
    notifications: n,
    sounds: AndroidSoundStorage(),
    host: AndroidHost(n),
  );
}

const _native = MethodChannel('sandali/native');

/// Runs in a background isolate when "Dismiss" is pressed on a notification
/// while the app is closed. The plugin already cancels the notification
/// (cancelNotification: true), which stops the alarm sound; nothing else to do.
@pragma('vm:entry-point')
void notificationBackgroundHandler(NotificationResponse response) {}

/// Notification id layout (per item `notifId`):
///   notifId*10 + 0      timer end / one-shot or daily alarm
///   notifId*10 + 1..7   weekly alarm for ISO weekday 1..7
///   notifId*10 + 8      snooze
const _runningId = 7;

class AndroidNotifications implements AlarmScheduler, NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _intents = StreamController<NotificationIntent>.broadcast();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Stream<NotificationIntent> get intents => _intents.stream;

  static Future<void> refreshTimezone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Unknown zone name: keep the previous location (UTC by default).
    }
  }

  @override
  Future<void> init() async {
    tzdata.initializeTimeZones();
    await refreshTimezone();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_sandali'),
      ),
      onDidReceiveNotificationResponse: (r) {
        final i = _parse(r);
        if (i != null) _intents.add(i);
      },
      onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
    );
  }

  NotificationIntent? _parse(NotificationResponse r) {
    final p = r.payload;
    if (p == null || p.isEmpty) return null;
    try {
      final j = jsonDecode(p) as Map<String, dynamic>;
      return NotificationIntent(j['k'], j['id'], r.actionId);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<NotificationIntent?> launchIntent() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    if (d == null || !d.didNotificationLaunchApp || d.notificationResponse == null) return null;
    return _parse(d.notificationResponse!);
  }

  String _soundKey(String ref) =>
      // Custom files can't be played by the notification itself (they live in
      // private storage); the notification uses the chime and the in-app
      // ringing screen switches to the custom file. Never silent.
      BuiltinSound.fromRef(ref)?.key ?? BuiltinSound.chime.key;

  NotificationDetails _ringDetails({
    required String soundRef,
    required bool vibrate,
    required int autoStopMin,
    required bool snoozeAction,
    String snoozeLabel = 'Snooze 5 min',
  }) {
    final key = _soundKey(soundRef);
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'ring_${key}_${vibrate ? 'v' : 'n'}_v1',
        'Alarms & timers (${BuiltinSound.fromRef('builtin:$key')?.title}${vibrate ? '' : ', no vibration'})',
        channelDescription: 'Rings when a Sandali timer ends or an alarm goes off',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        sound: RawResourceAndroidNotificationSound('sandali_$key'),
        playSound: true,
        enableVibration: vibrate,
        vibrationPattern: vibrate ? Int64List.fromList([0, 800, 600, 800]) : null,
        fullScreenIntent: true,
        visibility: NotificationVisibility.public,
        // FLAG_INSISTENT (4): repeat the sound until the user reacts.
        additionalFlags: Int32List.fromList([4]),
        timeoutAfter: autoStopMin * 60 * 1000,
        autoCancel: true,
        color: const Color(0xFF6C4CF1),
        actions: [
          if (snoozeAction)
            AndroidNotificationAction('snooze', snoozeLabel, showsUserInterface: true),
          const AndroidNotificationAction('dismiss', 'Dismiss', cancelNotification: true),
        ],
      ),
    );
  }

  String _payload(String kind, String id) => jsonEncode({'k': kind, 'id': id});

  @override
  Future<void> scheduleTimer(TimerItem t, {required String soundRef, required bool vibrate}) async {
    if (t.endAt == null) return;
    await _plugin.zonedSchedule(
      id: t.notifId * 10,
      scheduledDate: tz.TZDateTime.from(t.endAt!, tz.local),
      notificationDetails: _ringDetails(
          soundRef: soundRef, vibrate: vibrate, autoStopMin: 10, snoozeAction: true),
      androidScheduleMode: AndroidScheduleMode.alarmClock,
      title: '⏰ ${t.displayLabel}',
      body: 'Time is up! Isang sandali, isang hakbang.',
      payload: _payload('timer', t.id),
    );
  }

  @override
  Future<void> cancelTimer(TimerItem t) => _plugin.cancel(id: t.notifId * 10);

  @override
  Future<void> scheduleAlarm(Alarm a, {required String soundRef}) async {
    await cancelAlarm(a);
    if (!a.enabled) return;
    final title = '⏰ ${a.label.isEmpty ? 'Alarm' : a.label}';
    final body = 'Sandali alarm · ${formatTimeOfDay(a.hour, a.minute, true)}';
    final details = _ringDetails(
      soundRef: soundRef,
      vibrate: a.vibrate,
      autoStopMin: a.autoStopMin,
      snoozeAction: a.snoozeCount < a.maxSnooze,
      snoozeLabel: 'Snooze ${a.snoozeMin} min',
    );
    final payload = _payload('alarm', a.id);

    Future<void> sched(int id, DateTime at, DateTimeComponents? match) => _plugin.zonedSchedule(
          id: id,
          scheduledDate: tz.TZDateTime(tz.local, at.year, at.month, at.day, at.hour, at.minute, at.second),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.alarmClock,
          title: title,
          body: body,
          payload: payload,
          matchDateTimeComponents: match,
        );

    if (a.snoozeUntil != null) {
      await sched(a.notifId * 10 + 8, a.snoozeUntil!, null);
    }
    final now = DateTime.now();
    if (a.repeatDays.isEmpty) {
      if (a.nextAt != null && a.nextAt!.isAfter(now)) await sched(a.notifId * 10, a.nextAt!, null);
    } else if (a.repeatDays.length == 7) {
      await sched(a.notifId * 10, nextOccurrence(a, now), DateTimeComponents.time);
    } else {
      for (final d in a.repeatDays) {
        final single = a.copyWith(repeatDays: {d});
        await sched(a.notifId * 10 + d, nextOccurrence(single, now), DateTimeComponents.dayOfWeekAndTime);
      }
    }
  }

  @override
  Future<void> cancelAlarm(Alarm a) async {
    for (var i = 0; i <= 8; i++) {
      await _plugin.cancel(id: a.notifId * 10 + i);
    }
  }

  @override
  Future<void> updateRunning(List<TimerItem> running) async {
    final a = _android;
    if (a == null) return;
    try {
      if (running.isEmpty) {
        await a.stopForegroundService();
        return;
      }
      running.sort((x, y) => x.endAt!.compareTo(y.endAt!));
      final first = running.first;
      await a.startForegroundService(
        id: _runningId,
        title: running.length == 1 ? first.displayLabel : '${running.length} timers running',
        body: running.map((t) => t.displayLabel).join(' · '),
        notificationDetails: AndroidNotificationDetails(
          'running_v1',
          'Running timers',
          channelDescription: 'Keeps your countdown visible while timers run',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          onlyAlertOnce: true,
          playSound: false,
          enableVibration: false,
          usesChronometer: true,
          chronometerCountDown: true,
          showWhen: true,
          when: first.endAt!.millisecondsSinceEpoch,
          color: const Color(0xFF6C4CF1),
        ),
        payload: _payload('timer', first.id),
        foregroundServiceTypes: {AndroidServiceForegroundType.foregroundServiceTypeSpecialUse},
      );
    } catch (e) {
      // Starting a foreground service can be refused when the app is in the
      // background (Android 12+). The exact alarm still fires, so it's safe.
      debugPrint('foreground service: $e');
    }
  }

  @override
  Future<void> showNow({required int id, required String title, required String body}) async {
    // In-app ringing already plays sound, so this one is silent.
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails('info_v1', 'Sandali updates',
            importance: Importance.defaultImportance, playSound: false),
      ),
    );
  }

  @override
  Future<void> dismiss(int id) => _plugin.cancel(id: id);

  @override
  Future<bool> isStillAlerting(int notifId) async {
    try {
      final active = await _android?.getActiveNotifications() ?? const [];
      return active.any((n) => n.id != null && n.id! ~/ 10 == notifId);
    } catch (_) {
      return true;
    }
  }

  @override
  Future<bool> hasPermission() async => await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> requestPermission() async => await _android?.requestNotificationsPermission() ?? false;

  Future<bool> canExact() async => await _android?.canScheduleExactNotifications() ?? false;
  Future<void> requestExact() async => _android?.requestExactAlarmsPermission();
  Future<void> requestFullScreen() async => _android?.requestFullScreenIntentPermission();
}

class AndroidSoundStorage implements SoundStorage {
  @override
  int get maxBytes => 50 * 1024 * 1024;

  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/sounds');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  @override
  Future<CustomSound> save({required String name, required String ext, required Uint8List bytes}) async {
    final id = const Uuid().v4();
    final f = File('${(await _dir()).path}/$id.$ext');
    // A private copy: the alarm keeps working if the original is moved or deleted.
    await f.writeAsBytes(bytes, flush: true);
    return CustomSound(
        id: id, name: name, ext: ext, sizeBytes: bytes.length, addedAt: DateTime.now(), path: f.path);
  }

  @override
  Future<AudioSource?> sourceFor(CustomSound s) async {
    if (s.path == null) return null;
    final f = File(s.path!);
    if (!await f.exists()) return null;
    return AudioSource.file(f.path);
  }

  @override
  Future<void> delete(CustomSound s) async {
    if (s.path == null) return;
    final f = File(s.path!);
    if (await f.exists()) await f.delete();
  }
}

class AndroidHost implements PlatformHost {
  final AndroidNotifications _n;
  final _wake = StreamController<void>.broadcast();
  // Held for the app's lifetime so resume events keep arriving.
  // ignore: unused_field
  AppLifecycleListener? _lifecycle;

  AndroidHost(this._n) {
    _lifecycle = AppLifecycleListener(onResume: () async {
      // Time or timezone may have changed while we were away.
      await AndroidNotifications.refreshTimezone();
      _wake.add(null);
    });
  }

  @override
  bool get isWeb => false;
  @override
  Stream<void> get wakeups => _wake.stream;
  @override
  void setTitle(String title) {}
  @override
  void setLeaveGuard(bool active) {}

  bool _full = false;
  @override
  bool get isFullscreen => _full;
  @override
  Future<void> toggleFullscreen() async {
    _full = !_full;
    await SystemChrome.setEnabledSystemUIMode(
        _full ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  @override
  Future<void> vibrate(bool on) async {
    try {
      if (on) {
        if (await Vibration.hasVibrator()) {
          await Vibration.vibrate(pattern: [0, 800, 600], repeat: 0);
        }
      } else {
        await Vibration.cancel();
      }
    } catch (_) {}
  }

  @override
  Future<void> setAlarmVolume(double? fraction) async {
    try {
      await _native.invokeMethod('setAlarmVolume', {'fraction': fraction});
    } catch (_) {}
  }

  @override
  Future<String> deviceBrand() async {
    try {
      return (await _native.invokeMethod<String>('brand')) ?? 'android';
    } catch (_) {
      return 'android';
    }
  }

  @override
  Future<void> openAutostartSettings() async {
    try {
      await _native.invokeMethod('openAutostart');
    } catch (_) {
      await openAppSettings();
    }
  }

  Future<bool> _canFullScreen() async {
    try {
      return (await _native.invokeMethod<bool>('canUseFullScreenIntent')) ?? true;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<List<ReliabilityCheck>> reliabilityChecks() async {
    final notif = await _n.hasPermission();
    final exact = await _n.canExact();
    final full = await _canFullScreen();
    final battery = await Permission.ignoreBatteryOptimizations.isGranted;
    return [
      ReliabilityCheck(
        title: 'Notifications',
        detail: 'Needed to alert you when a timer ends or an alarm rings.',
        ok: notif,
        fixLabel: 'Allow',
        fix: () async {
          if (!await _n.requestPermission()) await openAppSettings();
        },
      ),
      ReliabilityCheck(
        title: 'Exact alarms',
        detail: 'Lets Sandali ring at the exact second, even in Doze mode.',
        ok: exact,
        fixLabel: 'Allow',
        fix: _n.requestExact,
      ),
      ReliabilityCheck(
        title: 'Full-screen alerts',
        detail: 'Shows the ringing screen over the lock screen.',
        ok: full,
        fixLabel: 'Allow',
        fix: () async {
          try {
            await _native.invokeMethod('openFullScreenIntentSettings');
          } catch (_) {
            await _n.requestFullScreen();
          }
        },
      ),
      ReliabilityCheck(
        title: 'Battery optimization off',
        detail: 'Stops the system from killing Sandali in the background.',
        ok: battery,
        fixLabel: 'Fix',
        fix: () async {
          await Permission.ignoreBatteryOptimizations.request();
        },
      ),
    ];
  }

  @override
  Future<bool> saveFile(String name, Uint8List bytes, String mime) async {
    final uri = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: mime);
    return uri != null;
  }
}
