import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'models.dart';

typedef CustomSourceResolver = Future<AudioSource?> Function(String customId);

/// All app audio: ringing (with fallback + fade-in), previews and small
/// effects. Shared by Android and web.
class SandaliAudio {
  SandaliAudio._();
  static final instance = SandaliAudio._();

  /// Browsers block audio until the user interacts with the page once.
  final unlockedNotifier = ValueNotifier<bool>(!kIsWeb);
  bool get unlocked => unlockedNotifier.value;

  CustomSourceResolver? resolver;

  AudioPlayer? _ring;
  AudioPlayer? _preview;
  final _fx = <AudioPlayer>[];
  Timer? _fade;
  final previewing = ValueNotifier<String?>(null);

  Future<AudioPlayer> _newPlayer({bool alarm = false}) async {
    final p = AudioPlayer(handleInterruptions: !alarm);
    if (alarm && !kIsWeb) {
      // Android: use the ALARM stream so it rings even when media is muted.
      await p.setAndroidAudioAttributes(const AndroidAudioAttributes(
        contentType: AndroidAudioContentType.sonification,
        usage: AndroidAudioUsage.alarm,
      ));
    }
    return p;
  }

  /// Call from a user tap (web). The tap itself grants the page "user
  /// activation"; playing a short silent clip inside it unlocks audio.
  Future<void> unlock() async {
    if (unlocked) return;
    unlockedNotifier.value = true;
    try {
      final p = await _newPlayer();
      await p.setAsset('assets/sounds/silence.wav');
      await p.setVolume(0);
      unawaited(p.play());
      Future.delayed(const Duration(seconds: 2), p.dispose);
    } catch (_) {}
  }

  Future<AudioSource> _source(String ref) async {
    if (ref.startsWith('custom:') && resolver != null) {
      final s = await resolver!(ref.substring(7));
      if (s != null) return s;
    }
    final b = BuiltinSound.fromRef(ref) ?? BuiltinSound.chime;
    return AudioSource.asset(b.asset);
  }

  /// Rings [ref] on loop. If anything about the custom sound fails, falls
  /// back to the built-in chime: an alarm must never ring silently.
  Future<void> startRinging(String ref, {int startOffsetSec = 0, int fadeSec = 0}) async {
    await stopRinging();
    await AmbientPlayer.instance.duck(true);
    final p = await _newPlayer(alarm: true);
    _ring = p;
    Future<bool> tryPlay(AudioSource src, int offset) async {
      try {
        await p.setAudioSource(src, initialPosition: Duration(seconds: offset));
        await p.setLoopMode(LoopMode.one);
        await p.setVolume(fadeSec > 0 ? 0.05 : 1.0);
        unawaited(p.play());
        return true;
      } catch (e) {
        debugPrint('ring source failed: $e');
        return false;
      }
    }

    var ok = await tryPlay(await _source(ref), ref.startsWith('custom:') ? startOffsetSec : 0);
    if (!ok) ok = await tryPlay(AudioSource.asset(BuiltinSound.chime.asset), 0);
    if (!ok) ok = await tryPlay(AudioSource.asset(BuiltinSound.beep.asset), 0);

    // If playback dies later (corrupt file), switch to the default sound.
    p.playbackEventStream.listen((_) {}, onError: (Object e, StackTrace _) async {
      if (_ring != p) return;
      await tryPlay(AudioSource.asset(BuiltinSound.chime.asset), 0);
    });

    if (fadeSec > 0) {
      final started = DateTime.now();
      _fade = Timer.periodic(const Duration(milliseconds: 500), (t) {
        final f = DateTime.now().difference(started).inMilliseconds / (fadeSec * 1000);
        if (f >= 1) {
          p.setVolume(1);
          t.cancel();
        } else {
          p.setVolume(0.05 + 0.95 * f);
        }
      });
    }
  }

  Future<void> stopRinging() async {
    _fade?.cancel();
    _fade = null;
    final p = _ring;
    _ring = null;
    if (p != null) unawaited(AmbientPlayer.instance.duck(false));
    if (p != null) {
      try {
        await p.stop();
        await p.dispose();
      } catch (_) {}
    }
  }

  /// Preview a sound from the editor. Calling again with the same ref stops.
  Future<void> togglePreview(String ref, {int startOffsetSec = 0}) async {
    final was = previewing.value;
    await stopPreview();
    if (was == ref) return;
    try {
      final p = await _newPlayer();
      _preview = p;
      previewing.value = ref;
      await p.setAudioSource(await _source(ref),
          initialPosition: Duration(seconds: ref.startsWith('custom:') ? startOffsetSec : 0));
      p.playerStateStream.listen((s) {
        if (s.processingState == ProcessingState.completed && _preview == p) stopPreview();
      });
      await p.play();
    } catch (e) {
      debugPrint('preview failed: $e');
      previewing.value = null;
    }
  }

  Future<void> stopPreview() async {
    final p = _preview;
    _preview = null;
    previewing.value = null;
    if (p != null) {
      try {
        await p.stop();
        await p.dispose();
      } catch (_) {}
    }
  }

  /// Duration of a sound (for the "start at" slider).
  Future<Duration?> durationOf(String ref) async {
    final p = AudioPlayer();
    try {
      return await p.setAudioSource(await _source(ref));
    } catch (_) {
      return null;
    } finally {
      await p.dispose();
    }
  }

  /// Short one-shot effect (race countdown/win).
  Future<void> effect(BuiltinSound s, {double volume = 0.8}) async {
    try {
      final p = AudioPlayer(handleInterruptions: false);
      _fx.add(p);
      await p.setAsset(s.asset);
      await p.setVolume(volume);
      p.playerStateStream.listen((st) {
        if (st.processingState == ProcessingState.completed) {
          _fx.remove(p);
          p.dispose();
        }
      });
      await p.play();
    } catch (_) {}
  }

  static Future<void> configureSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (_) {}
  }
}

enum AmbientSound {
  rain('Rain', '🌧️'),
  ocean('Ocean', '🌊'),
  brown('Brown noise', '🟤'),
  fan('Fan', '🌀'),
  night('Night', '🌙');

  final String title;
  final String emoji;
  const AmbientSound(this.title, this.emoji);
  String get asset => 'assets/ambient/$name.m4a';
}

/// Looping background sounds for focus. Pauses itself while an alarm or timer
/// rings so it never covers the ring, then continues.
class AmbientPlayer {
  AmbientPlayer._();
  static final instance = AmbientPlayer._();

  final current = ValueNotifier<AmbientSound?>(null);
  AudioPlayer? _p;
  double _volume = 0.6;
  bool _ducked = false;

  Future<void> toggle(AmbientSound s, {double? volume}) =>
      current.value == s ? stop() : play(s, volume: volume);

  Future<void> play(AmbientSound s, {double? volume}) async {
    if (volume != null) _volume = volume;
    await stop();
    current.value = s;
    final p = AudioPlayer();
    _p = p;
    try {
      await p.setAudioSource(AudioSource.asset(s.asset));
      await p.setLoopMode(LoopMode.one);
      await p.setVolume(_volume);
      if (!_ducked) unawaited(p.play());
    } catch (e) {
      debugPrint('ambient failed: $e');
      if (_p == p) await stop();
    }
  }

  Future<void> setVolume(double v) async {
    _volume = v;
    await _p?.setVolume(v);
  }

  Future<void> duck(bool on) async {
    _ducked = on;
    final p = _p;
    if (p == null) return;
    try {
      on ? await p.pause() : unawaited(p.play());
    } catch (_) {}
  }

  Future<void> stop() async {
    final p = _p;
    _p = null;
    current.value = null;
    if (p != null) {
      try {
        await p.stop();
        await p.dispose();
      } catch (_) {}
    }
  }
}
