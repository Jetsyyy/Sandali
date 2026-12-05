import 'dart:async';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

import '../core/models.dart';

// Conditional import: the web build never sees dart:io or Android-only
// plugins, and the Android build never sees package:web / js_interop.
import 'web/web_services.dart'
    if (dart.library.io) 'android/android_services.dart' as impl;

/// What a notification tap/action asks the app to do.
class NotificationIntent {
  final String kind; // 'timer' | 'alarm'
  final String id;
  final String? action; // null = tapped, 'snooze', 'dismiss'
  const NotificationIntent(this.kind, this.id, this.action);
}

/// A row on the Reliability check screen.
class ReliabilityCheck {
  final String title;
  final String detail;
  final bool ok;
  final String? fixLabel;
  final Future<void> Function()? fix;
  const ReliabilityCheck({
    required this.title,
    required this.detail,
    required this.ok,
    this.fixLabel,
    this.fix,
  });
}

/// Schedules OS-level wake-ups so timers/alarms fire with the app closed.
/// Android: exact AlarmManager alarms. Web: no-op (the open tab does the work).
abstract class AlarmScheduler {
  Future<void> scheduleTimer(TimerItem t, {required String soundRef, required bool vibrate});
  Future<void> cancelTimer(TimerItem t);
  Future<void> scheduleAlarm(Alarm a, {required String soundRef});
  Future<void> cancelAlarm(Alarm a);

  /// Shows/updates the "timers running" ongoing notification (Android
  /// foreground service) or clears it when [running] is empty.
  Future<void> updateRunning(List<TimerItem> running);
}

abstract class NotificationService {
  Stream<NotificationIntent> get intents;
  Future<void> init();

  /// The notification that launched the app, if any.
  Future<NotificationIntent?> launchIntent();

  /// Immediate notification (used when something rings in-app).
  Future<void> showNow({required int id, required String title, required String body});

  /// Removes a shown notification (stops the native alarm sound because the
  /// in-app ringing screen takes over).
  Future<void> dismiss(int id);

  /// Is the native alert for [notifId] still on screen (i.e. not dismissed
  /// by the user from the shade)? Web always returns true.
  Future<bool> isStillAlerting(int notifId);

  Future<bool> hasPermission();
  Future<bool> requestPermission();
}

abstract class SoundStorage {
  /// Max bytes per custom file (web: 20 MB, Android: 50 MB).
  int get maxBytes;
  Future<CustomSound> save({required String name, required String ext, required Uint8List bytes});
  Future<AudioSource?> sourceFor(CustomSound s);
  Future<void> delete(CustomSound s);
}

/// Everything else that differs between platforms.
abstract class PlatformHost {
  bool get isWeb;

  /// Extra "wake up and re-check" signals: Web Worker ticks, tab visibility
  /// changes and window focus on web; app resume on Android.
  Stream<void> get wakeups;

  void setTitle(String title);
  void setLeaveGuard(bool active);
  Future<void> toggleFullscreen();
  bool get isFullscreen;
  Future<void> vibrate(bool on);
  Future<void> setAlarmVolume(double? fraction);
  Future<String> deviceBrand();
  Future<void> openAutostartSettings();
  Future<List<ReliabilityCheck>> reliabilityChecks();

  /// Downloads (web) or saves via the system dialog (Android).
  Future<bool> saveFile(String name, Uint8List bytes, String mime);
}

class PlatformServices {
  final AlarmScheduler scheduler;
  final NotificationService notifications;
  final SoundStorage sounds;
  final PlatformHost host;
  const PlatformServices({
    required this.scheduler,
    required this.notifications,
    required this.sounds,
    required this.host,
  });

  static PlatformServices create() => impl.createPlatformServices();
}
