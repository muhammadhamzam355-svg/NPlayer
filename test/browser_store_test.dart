import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novaplayer/services/browser_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('history is newest first, deduplicated and rejects invalid schemes', () async {
    final store = await BrowserStore.create();
    await store.addVisit('https://example.com/one');
    await store.addVisit('https://example.com/two');
    await store.addVisit('https://example.com/one');
    await store.addVisit('javascript:alert(1)');
    expect(store.history, ['https://example.com/one', 'https://example.com/two']);
  });

  test('clearing bookmarks leaves browsing history untouched', () async {
    final store = await BrowserStore.create();
    await store.addVisit('https://example.com');
    await store.toggleBookmark('https://example.com');
    await store.clearBookmarks();
    expect(store.bookmarks, isEmpty);
    expect(store.history, ['https://example.com']);
  });

  test('bookmark toggles add and remove an address', () async {
    final store = await BrowserStore.create();
    await store.toggleBookmark('https://example.com');
    expect(store.bookmarks, ['https://example.com']);
    await store.toggleBookmark('https://example.com');
    expect(store.bookmarks, isEmpty);
  });
}
