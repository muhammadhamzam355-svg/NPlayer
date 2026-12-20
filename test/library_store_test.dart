import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novaplayer/models/library_entry.dart';
import 'package:novaplayer/services/library_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('library entries persist and restore in newest-first order', () async {
    final store = await LibraryStore.create();
    await store.addAll([
      LibraryEntry(
        path: '/media/old.mp3',
        name: 'old.mp3',
        size: 100,
        extension: 'mp3',
        addedAt: DateTime.utc(2025),
      ),
      LibraryEntry(
        path: '/media/new.mp4',
        name: 'new.mp4',
        size: 200,
        extension: 'mp4',
        addedAt: DateTime.utc(2026),
        kind: 'Music',
      ),
    ]);

    final restored = await LibraryStore.create();
    expect(restored.entries.map((entry) => entry.name).toList(),
        ['new.mp4', 'old.mp3']);
    expect(restored.entries.first.kind, 'Music');
  });

  test('adding an existing path updates instead of duplicating it', () async {
    final store = await LibraryStore.create();
    final first = LibraryEntry(
      path: '/media/song.mp3',
      name: 'song.mp3',
      size: 10,
      extension: 'mp3',
      addedAt: DateTime.utc(2025),
    );
    final updated = LibraryEntry(
      path: '/media/song.mp3',
      name: 'renamed.mp3',
      size: 20,
      extension: 'mp3',
      addedAt: DateTime.utc(2026),
    );
    await store.addAll([first, updated]);
    expect(store.entries, hasLength(1));
    expect(store.entries.single.name, 'renamed.mp3');
  });

  test('favorite state is persisted and can be updated', () async {
    final store = await LibraryStore.create();
    final entry = LibraryEntry(path:'/media/fav.mp3',name:'fav.mp3',size:12,extension:'mp3',addedAt:DateTime.utc(2026));
    await store.addAll([entry]);
    await store.update(LibraryEntry(path:entry.path,name:entry.name,size:entry.size,extension:entry.extension,addedAt:entry.addedAt,favorite:true));
    expect((await LibraryStore.create()).entries.single.favorite, isTrue);
  });

  test('re-indexing a media item preserves its favorite flag', () async {
    final store = await LibraryStore.create();
    final entry = LibraryEntry(
      path: '/media/favorite.mp3',
      name: 'favorite.mp3',
      size: 100,
      extension: 'mp3',
      addedAt: DateTime.utc(2026),
      favorite: true,
    );
    await store.addAll([entry]);
    await store.addAll([
      LibraryEntry(
        path: entry.path,
        name: entry.name,
        size: 120,
        extension: entry.extension,
        addedAt: DateTime.utc(2026, 12),
      ),
    ]);
    final restored = await LibraryStore.create();
    expect(restored.entries.single.favorite, isTrue);
    expect(restored.entries.single.size, 120);
  });

  test('remove and clear update persisted library state', () async {
    final store = await LibraryStore.create();
    await store.addAll([
      LibraryEntry(
        path: '/media/a.mp3',
        name: 'a.mp3',
        size: 1,
        extension: 'mp3',
        addedAt: DateTime.utc(2025),
      ),
    ]);
    await store.remove('/media/a.mp3');
    expect((await LibraryStore.create()).entries, isEmpty);
  });
}
