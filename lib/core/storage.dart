import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import 'models.dart';

/// Thin wrapper around Hive. Every record is stored as a JSON string, which
/// keeps the schema readable, lets backups reuse the same format, and works the
/// same on Android (files) and web (IndexedDB).
class Store {
  static const _timers = 'timers';
  static const _alarms = 'alarms';
  static const _presets = 'presets';
  static const _groups = 'race_groups';
  static const _history = 'history';
  static const _sounds = 'custom_sounds';
  static const _settings = 'settings';
  static const _countdowns = 'countdowns';

  late final Box<String> timers;
  late final Box<String> alarms;
  late final Box<String> presets;
  late final Box<String> groups;
  late final Box<String> history;
  late final Box<String> sounds;
  late final Box<String> settings;
  late final Box<String> countdowns;

  Future<void> open() async {
    await Hive.initFlutter('sandali');
    timers = await Hive.openBox<String>(_timers);
    alarms = await Hive.openBox<String>(_alarms);
    presets = await Hive.openBox<String>(_presets);
    groups = await Hive.openBox<String>(_groups);
    history = await Hive.openBox<String>(_history);
    sounds = await Hive.openBox<String>(_sounds);
    settings = await Hive.openBox<String>(_settings);
    countdowns = await Hive.openBox<String>(_countdowns);
  }

  static Map<String, dynamic> _m(String s) => Map<String, dynamic>.from(jsonDecode(s));

  List<T> readAll<T>(Box<String> box, T Function(Map<String, dynamic>) f) {
    final out = <T>[];
    for (final v in box.values) {
      try {
        out.add(f(_m(v)));
      } catch (_) {
        // Skip a corrupt record instead of crashing the whole app.
      }
    }
    return out;
  }

  Future<void> put(Box<String> box, String id, Map<String, dynamic> json) =>
      box.put(id, jsonEncode(json));

  Future<void> replaceAll(Box<String> box, Map<String, Map<String, dynamic>> items) async {
    await box.clear();
    await box.putAll({for (final e in items.entries) e.key: jsonEncode(e.value)});
  }

  AppSettings readSettings() {
    final s = settings.get('app');
    if (s == null) return const AppSettings();
    try {
      return AppSettings.fromJson(_m(s));
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> writeSettings(AppSettings s) => settings.put('app', jsonEncode(s.toJson()));
}
