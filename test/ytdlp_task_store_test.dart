import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:novaplayer/models/ytdlp_task.dart';
import 'package:novaplayer/services/ytdlp_task_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('persists and reloads yt-dlp task history', () async {
    final store = await YtDlpTaskStore.create();
    final task = YtDlpTask(
      id: 'persisted-task',
      url: 'https://example.com/audio',
      title: 'Persisted audio',
      status: 'completed',
      createdAt: DateTime.utc(2026, 12, 20),
      filePath: '/app/files/audio.m4a',
    );

    await store.save(task);
    final restored = await YtDlpTaskStore.loadTasks();

    expect(restored, hasLength(1));
    expect(restored.single.id, task.id);
    expect(restored.single.title, task.title);
    expect(restored.single.status, 'completed');
    expect(restored.single.filePath, task.filePath);
  });

  test('marks an unfinished task interrupted after restart', () async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'ytdlp_task_history_v1',
      '[{"id":"running","url":"https://example.com","title":"Running",'
      '"status":"downloading","createdAt":"2026-12-20T00:00:00.000Z"}]',
    );

    await YtDlpTaskStore.recoverInterruptedTasks();
    final restored = await YtDlpTaskStore.loadTasks();

    expect(restored, hasLength(1));
    expect(restored.single.status, 'interrupted');
    expect(restored.single.error, contains('App closed'));

    final persisted = await YtDlpTaskStore.loadTasks();
    expect(persisted.single.status, 'interrupted');
  });

  test('removes a history record', () async {
    final store = await YtDlpTaskStore.create();
    await store.save(YtDlpTask(
      id: 'remove-me',
      url: 'https://example.com',
      title: 'Temporary',
      status: 'failed',
      createdAt: DateTime.utc(2026, 12, 20),
    ));

    await store.remove('remove-me');

    expect(await YtDlpTaskStore.loadTasks(), isEmpty);
  });
}
