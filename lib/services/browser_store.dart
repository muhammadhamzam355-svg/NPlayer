import 'package:shared_preferences/shared_preferences.dart';

class BrowserStore {
  BrowserStore._(this._preferences);

  static const _historyKey = 'browser_history_v1';
  static const _bookmarksKey = 'browser_bookmarks_v1';
  final SharedPreferences _preferences;

  static Future<BrowserStore> create() async =>
      BrowserStore._(await SharedPreferences.getInstance());

  List<String> get history => List.unmodifiable(_preferences.getStringList(_historyKey) ?? const []);
  List<String> get bookmarks => List.unmodifiable(_preferences.getStringList(_bookmarksKey) ?? const []);

  Future<void> addVisit(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !{'http', 'https'}.contains(uri.scheme) || !uri.hasAuthority) return;
    final entries = [...history]..remove(url);
    entries.insert(0, url);
    await _preferences.setStringList(_historyKey, entries.take(100).toList());
  }

  Future<void> toggleBookmark(String url) async {
    final entries = [...bookmarks];
    if (entries.contains(url)) {
      entries.remove(url);
    } else {
      entries.insert(0, url);
    }
    await _preferences.setStringList(_bookmarksKey, entries.take(100).toList());
  }

  Future<void> clearHistory() => _preferences.remove(_historyKey);

  Future<void> clearBookmarks() => _preferences.remove(_bookmarksKey);
}
