import 'package:flutter_test/flutter_test.dart';
import 'package:novaplayer/models/ytdlp_task.dart';

void main() {
  group('YtDlpTask', () {
    test('round trips persisted task metadata', () {
      final createdAt = DateTime.utc(2026, 12, 20, 1, 30);
      final original = YtDlpTask(
        id: 'task-1',
        url: 'https://example.com/media',
        title: 'Sample audio',
        status: 'completed',
        createdAt: createdAt,
        filePath: '/data/user/0/app/files/sample.m4a',
      );

      final restored = YtDlpTask.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.url, original.url);
      expect(restored.title, original.title);
      expect(restored.status, 'completed');
      expect(restored.createdAt, createdAt);
      expect(restored.filePath, original.filePath);
      expect(restored.error, isNull);
    });

    test('tolerates missing optional and legacy fields', () {
      final restored = YtDlpTask.fromJson({
        'id': 'legacy',
        'status': 'failed',
      });

      expect(restored.title, 'Untitled media');
      expect(restored.url, isEmpty);
      expect(restored.filePath, isNull);
      expect(restored.error, isNull);
    });

    test('copyWith updates status and error without changing identity', () {
      final original = YtDlpTask(
        id: 'task-2',
        url: 'https://example.com/audio',
        title: 'Audio',
        status: 'downloading',
        createdAt: DateTime.utc(2026, 12, 20),
      );

      final interrupted = original.copyWith(
        status: 'interrupted',
        error: 'App closed',
      );

      expect(interrupted.id, original.id);
      expect(interrupted.createdAt, original.createdAt);
      expect(interrupted.status, 'interrupted');
      expect(interrupted.error, 'App closed');
    });
  });
}
