import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'providers.dart';

/// Export/import everything (except the bytes of custom music files) as one
/// JSON document. The same file works on the website and the Android app.
class Backup {
  static const format = 'sandali-backup';
  static const version = 1;

  static Uint8List export(WidgetRef ref) {
    final doc = {
      'format': format,
      'version': version,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'settings': ref.read(settingsProvider).toJson(),
      'timers': ref.read(timersProvider).map((e) => e.toJson()).toList(),
      'alarms': ref.read(alarmsProvider).map((e) => e.toJson()).toList(),
      'presets': ref.read(presetsProvider).map((e) => e.toJson()).toList(),
      'raceGroups': ref.read(groupsProvider).map((e) => e.toJson()).toList(),
      'history': ref.read(historyProvider).map((e) => e.toJson()).toList(),
      'countdowns': ref.read(countdownsProvider).map((e) => e.toJson()).toList(),
    };
    return Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(doc)));
  }

  /// Returns a short summary. Throws [FormatException] on invalid files.
  static String import(WidgetRef ref, Uint8List bytes) {
    final Map<String, dynamic> doc;
    try {
      doc = Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)));
    } catch (_) {
      throw const FormatException('This is not a Sandali backup file.');
    }
    if (doc['format'] != format) throw const FormatException('This is not a Sandali backup file.');

    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) =>
        ((doc[key] as List?) ?? const []).map((e) => f(Map<String, dynamic>.from(e))).toList();

    final timers = list('timers', TimerItem.fromJson);
    final alarms = list('alarms', Alarm.fromJson);
    final presets = list('presets', TimerPreset.fromJson);
    final groups = list('raceGroups', RaceGroup.fromJson);
    final history = list('history', HistoryEntry.fromJson);
    final countdowns = list('countdowns', Countdown.fromJson);
    final imported = doc['settings'] == null
        ? null
        : AppSettings.fromJson(Map<String, dynamic>.from(doc['settings']));

    // Keep notification ids unique after the import.
    var maxId = ref.read(settingsProvider).nextNotifId;
    for (final t in timers) {
      if (t.notifId >= maxId) maxId = t.notifId + 1;
    }
    for (final a in alarms) {
      if (a.notifId >= maxId) maxId = a.notifId + 1;
    }
    final current = ref.read(settingsProvider);
    String keepSound(String s, String fallback) =>
        s.startsWith('custom:') && ref.read(soundsProvider.notifier).byId(s.substring(7)) == null ? fallback : s;
    ref.read(settingsProvider.notifier).update((_) => (imported ?? current).copyWith(
          nextNotifId: maxId,
          permissionsIntroSeen: current.permissionsIntroSeen,
          defaultAlarmSound: keepSound((imported ?? current).defaultAlarmSound, 'builtin:hoot'),
          defaultTimerSound: keepSound((imported ?? current).defaultTimerSound, 'builtin:chime'),
        ));

    ref.read(timersProvider.notifier).replaceAll(timers);
    ref.read(alarmsProvider.notifier).replaceAll(alarms);
    ref.read(presetsProvider.notifier).replaceAll(presets);
    ref.read(groupsProvider.notifier).replaceAll(groups);
    ref.read(historyProvider.notifier).replaceAll(history);
    ref.read(countdownsProvider.notifier).replaceAll(countdowns);
    return '${timers.length} timers, ${alarms.length} alarms, ${presets.length} presets, '
        '${groups.length} race lists, ${countdowns.length} countdowns, ${history.length} history entries';
  }
}
