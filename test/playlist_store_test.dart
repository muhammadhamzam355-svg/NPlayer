import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novaplayer/services/playlist_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('playlists persist and avoid duplicate tracks', () async {
    final store = await PlaylistStore.create();
    await store.createPlaylist('Road trip');
    await store.add('Road trip', '/music/song.mp3');
    await store.add('Road trip', '/music/song.mp3');
    final restored = await PlaylistStore.create();
    expect(restored.playlists['Road trip'], ['/music/song.mp3']);
  });

  test('duplicate playlist names are rejected case-insensitively', () async {
    final store = await PlaylistStore.create();
    await store.createPlaylist('Favorites');
    await expectLater(store.createPlaylist('favorites'), throwsArgumentError);
  });

  test('tracks and playlists can be removed', () async {
    final store = await PlaylistStore.create();
    await store.createPlaylist('Mix');
    await store.add('Mix', '/music/a.mp3');
    await store.remove('Mix', '/music/a.mp3');
    expect(store.playlists['Mix'], isEmpty);
    await store.delete('Mix');
    expect(store.playlists, isEmpty);
  });
}
