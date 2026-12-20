import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/library_entry.dart';

class LibraryStore {
  LibraryStore._(this._preferences, this._entries);

  static const _key = 'library_entries_v1';
  final SharedPreferences _preferences;
  final List<LibraryEntry> _entries;

  List<LibraryEntry> get entries => List.unmodifiable(_entries);

  static Future<LibraryStore> create() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_key);
    final entries = <LibraryEntry>[];
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final value in decoded) {
          if (value is Map<String, dynamic>) {
            entries.add(LibraryEntry.fromJson(value));
          }
        }
      } catch (_) {
        await preferences.remove(_key);
      }
    }
    return LibraryStore._(preferences, entries);
  }

  Future<void> addAll(Iterable<LibraryEntry> values) async {
    for (final entry in values) {
      final index = _entries.indexWhere((item) => item.path == entry.path);
      if (index >= 0) {
        final existing = _entries[index];
        _entries[index] = LibraryEntry(
          path: entry.path,
          name: entry.name,
          size: entry.size,
          extension: entry.extension,
          addedAt: entry.addedAt,
          kind: entry.kind,
          favorite: entry.favorite || existing.favorite,
        );
      } else {
        _entries.add(entry);
      }
    }
    _entries.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    await _persist();
  }

  Future<void> update(LibraryEntry entry) async {
    final index = _entries.indexWhere((item) => item.path == entry.path);
    if (index < 0) return;
    _entries[index] = entry;
    await _persist();
  }

  Future<void> remove(String path) async {
    _entries.removeWhere((entry) => entry.path == path);
    await _persist();
  }

  Future<void> clear() async {
    _entries.clear();
    await _persist();
  }

  Future<void> _persist() async {
    await _preferences.setString(
      _key,
      jsonEncode(_entries.map((entry) => entry.toJson()).toList()),
    );
  }
}
