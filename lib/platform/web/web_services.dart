// Web implementation. Only compiled for the web (see the conditional import
// in platform_services.dart). Uses package:web + dart:js_interop.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:just_audio/just_audio.dart';
import 'package:uuid/uuid.dart';
import 'package:web/web.dart' as web;

import '../../core/audio.dart';
import '../../core/models.dart';
import '../platform_services.dart';

PlatformServices createPlatformServices() => PlatformServices(
      scheduler: WebScheduler(),
      notifications: WebNotifications(),
      sounds: WebSoundStorage(),
      host: WebHost(),
    );

/// Browsers cannot wake a closed tab, so there is nothing to schedule with
/// the OS. The open tab checks the stored end times on every Web Worker tick,
/// on visibilitychange and on focus (see [WebHost.wakeups]).
class WebScheduler implements AlarmScheduler {
  @override
  Future<void> scheduleTimer(TimerItem t, {required String soundRef, required bool vibrate}) async {}
  @override
  Future<void> cancelTimer(TimerItem t) async {}
  @override
  Future<void> scheduleAlarm(Alarm a, {required String soundRef}) async {}
  @override
  Future<void> cancelAlarm(Alarm a) async {}
  @override
  Future<void> updateRunning(List<TimerItem> running) async {}
}

class WebNotifications implements NotificationService {
  final _intents = StreamController<NotificationIntent>.broadcast();

  bool get _supported => web.window.has('Notification');

  @override
  Stream<NotificationIntent> get intents => _intents.stream;

  @override
  Future<void> init() async {}

  @override
  Future<NotificationIntent?> launchIntent() async => null;

  @override
  Future<void> showNow({required int id, required String title, required String body}) async {
    if (!_supported || web.Notification.permission != 'granted') return;
    final options = web.NotificationOptions(
      body: body,
      icon: 'icons/Icon-192.png',
      badge: 'icons/Icon-192.png',
      tag: 'sandali-$id',
      requireInteraction: true,
    );
    try {
      // Service-worker notifications also work when the tab is in background.
      final reg = await web.window.navigator.serviceWorker.getRegistration().toDart;
      if (reg != null) {
        await reg.showNotification(title, options).toDart;
        return;
      }
    } catch (_) {}
    try {
      web.Notification(title, options);
    } catch (_) {}
  }

  @override
  Future<void> dismiss(int id) async {}

  @override
  Future<bool> isStillAlerting(int notifId) async => true;

  @override
  Future<bool> hasPermission() async => _supported && web.Notification.permission == 'granted';

  @override
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    try {
      final r = await web.Notification.requestPermission().toDart;
      return r.toDart == 'granted';
    } catch (_) {
      return false;
    }
  }

  String get permissionState => _supported ? web.Notification.permission : 'unsupported';
}

/// Custom music lives in IndexedDB (through a Hive lazy box), so it survives
/// reloads and keeps working even if the original file is moved or deleted.
class WebSoundStorage implements SoundStorage {
  LazyBox<Uint8List>? _box;
  final _urls = <String, String>{};

  Future<LazyBox<Uint8List>> _b() async => _box ??= await Hive.openLazyBox<Uint8List>('sound_blobs');

  @override
  int get maxBytes => 20 * 1024 * 1024;

  @override
  Future<CustomSound> save({required String name, required String ext, required Uint8List bytes}) async {
    if (bytes.length > maxBytes) {
      throw StateError('This file is ${(bytes.length / 1048576).toStringAsFixed(1)} MB. '
          'The web version can store files up to 20 MB.');
    }
    final id = const Uuid().v4();
    await (await _b()).put(id, bytes);
    return CustomSound(id: id, name: name, ext: ext, sizeBytes: bytes.length, addedAt: DateTime.now());
  }

  static String _mime(String ext) => switch (ext.toLowerCase()) {
        'mp3' => 'audio/mpeg',
        'm4a' => 'audio/mp4',
        'wav' => 'audio/wav',
        'ogg' => 'audio/ogg',
        'flac' => 'audio/flac',
        _ => 'application/octet-stream',
      };

  @override
  Future<AudioSource?> sourceFor(CustomSound s) async {
    var url = _urls[s.id];
    if (url == null) {
      final bytes = await (await _b()).get(s.id);
      if (bytes == null) return null;
      final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: _mime(s.ext)));
      url = web.URL.createObjectURL(blob);
      _urls[s.id] = url;
    }
    return AudioSource.uri(Uri.parse(url));
  }

  @override
  Future<void> delete(CustomSound s) async {
    await (await _b()).delete(s.id);
    final url = _urls.remove(s.id);
    if (url != null) web.URL.revokeObjectURL(url);
  }
}

class WebHost implements PlatformHost {
  final _wake = StreamController<void>.broadcast();
  bool _guard = false;
  web.Worker? _worker;

  WebHost() {
    // A Web Worker keeps ticking in background tabs, where main-thread
    // timers are throttled to once a minute or less.
    try {
      _worker = web.Worker('timer_worker.js'.toJS);
      _worker!.onmessage = ((web.MessageEvent _) => _wake.add(null)).toJS;
    } catch (_) {}
    web.document.addEventListener(
        'visibilitychange', ((web.Event _) => _wake.add(null)).toJS);
    web.window.addEventListener('focus', ((web.Event _) => _wake.add(null)).toJS);
    web.window.addEventListener(
        'beforeunload',
        ((web.BeforeUnloadEvent e) {
          if (!_guard) return;
          e.preventDefault();
          e.returnValue = 'A timer or alarm is active. Leave site?';
        }).toJS);
  }

  @override
  bool get isWeb => true;
  @override
  Stream<void> get wakeups => _wake.stream;

  @override
  void setTitle(String title) => web.document.title = title;

  @override
  void setLeaveGuard(bool active) => _guard = active;

  @override
  bool get isFullscreen => web.document.fullscreenElement != null;

  @override
  Future<void> toggleFullscreen() async {
    try {
      if (isFullscreen) {
        await web.document.exitFullscreen().toDart;
      } else {
        await web.document.documentElement?.requestFullscreen().toDart;
      }
    } catch (_) {}
  }

  @override
  Future<void> vibrate(bool on) async {
    try {
      if (!web.window.navigator.has('vibrate')) return;
      web.window.navigator.vibrate(on ? [800, 600, 800, 600, 800].map((e) => e.toJS).toList().toJS : 0.toJS);
    } catch (_) {}
  }

  @override
  Future<void> setAlarmVolume(double? fraction) async {}

  @override
  Future<String> deviceBrand() async => 'web';

  @override
  Future<void> openAutostartSettings() async {}

  bool get _standalone => web.window.matchMedia('(display-mode: standalone)').matches;

  @override
  Future<List<ReliabilityCheck>> reliabilityChecks() async {
    final n = WebNotifications();
    final perm = n.permissionState;
    final wakeLock = web.window.navigator.has('wakeLock');
    return [
      ReliabilityCheck(
        title: 'Sound enabled',
        detail: 'Browsers block sound until you tap once on the page.',
        ok: SandaliAudio.instance.unlocked,
        fixLabel: 'Enable',
        fix: SandaliAudio.instance.unlock,
      ),
      ReliabilityCheck(
        title: 'Browser notifications',
        detail: perm == 'denied'
            ? 'Blocked. Sandali will still show an in-page alert and play sound. '
                'To allow, click the lock icon in the address bar.'
            : perm == 'unsupported'
                ? 'Not supported in this browser. In-page alerts and sound still work.'
                : 'Shows an alert even when this tab is in the background.',
        ok: perm == 'granted',
        fixLabel: perm == 'default' ? 'Allow' : null,
        fix: perm == 'default' ? () async => n.requestPermission() : null,
      ),
      ReliabilityCheck(
        title: 'Background timer worker',
        detail: 'Keeps checking your timers in background tabs.',
        ok: _worker != null,
      ),
      ReliabilityCheck(
        title: 'Screen Wake Lock',
        detail: wakeLock
            ? 'Supported: turn on "Keep screen on" in Settings for focus sessions.'
            : 'Not supported in this browser.',
        ok: wakeLock,
      ),
      ReliabilityCheck(
        title: 'Installed as an app',
        detail: _standalone
            ? 'Running as an installed app.'
            : 'Optional: install Sandali from the browser menu for a full-screen app.',
        ok: _standalone,
      ),
      const ReliabilityCheck(
        title: 'Keep this tab open',
        detail: 'Closing the browser stops alarms. Install the Android app for '
            'alarms that ring even when closed.',
        ok: false,
      ),
    ];
  }

  @override
  Future<bool> saveFile(String name, Uint8List bytes, String mime) async {
    final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
    final url = web.URL.createObjectURL(blob);
    final a = web.HTMLAnchorElement()
      ..href = url
      ..download = name;
    web.document.body?.append(a);
    a.click();
    a.remove();
    Timer(const Duration(seconds: 5), () => web.URL.revokeObjectURL(url));
    return true;
  }
}
