import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PlaylistStore {
  PlaylistStore._(this._preferences, this._playlists);

  static const _key = 'library_playlists_v1';
  final SharedPreferences _preferences;
  final Map<String, List<String>> _playlists;

  Map<String, List<String>> get playlists => Map<String, List<String>>.unmodifiable(
        _playlists.map((key, value) => MapEntry(key, List<String>.unmodifiable(value))),
      );

  static Future<PlaylistStore> create() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    final values = <String, List<String>>{};
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          if (entry.value is List) {
            values[entry.key] = (entry.value as List).whereType<String>().toList();
          }
        }
      } catch (_) {
        await preferences.remove(_key);
      }
    }
    return PlaylistStore._(preferences, values);
  }

  Future<void> createPlaylist(String name) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Playlist name cannot be empty.');
    if (_playlists.keys.any((key) => key.toLowerCase() == value.toLowerCase())) {
      throw ArgumentError('A playlist with this name already exists.');
    }
    _playlists[value] = [];
    await _persist();
  }

  Future<void> add(String playlist, String path) async {
    final entries = _playlists[playlist];
    if (entries == null) throw StateError('Playlist does not exist.');
    if (!entries.contains(path)) entries.add(path);
    await _persist();
  }

  Future<void> remove(String playlist, String path) async {
    _playlists[playlist]?.remove(path);
    await _persist();
  }

  Future<void> delete(String playlist) async {
    _playlists.remove(playlist);
    await _persist();
  }

  Future<void> _persist() async {
    await _preferences.setString(_key, jsonEncode(_playlists));
  }
}
