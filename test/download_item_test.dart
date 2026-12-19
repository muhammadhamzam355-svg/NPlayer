import 'package:flutter_test/flutter_test.dart';
import 'package:novaplayer/models/download_item.dart';

void main() {
  final sample = DownloadItem(
    id: '42',
    url: 'https://example.com/video.mp4',
    fileName: 'video.mp4',
    filePath: '/tmp/video.mp4',
    status: DownloadStatus.downloading,
    receivedBytes: 25,
    totalBytes: 100,
    createdAt: DateTime.utc(2026, 1, 1),
  );

  test('calculates bounded transfer progress', () {
    expect(sample.progress, 0.25);
    expect(sample.copyWith(receivedBytes: 150).progress, 1);
  });

  test('serializes and restores a download task', () {
    final restored = DownloadItem.fromJson(sample.toJson());
    expect(restored.id, sample.id);
    expect(restored.url, sample.url);
    expect(restored.status, sample.status);
    expect(restored.receivedBytes, sample.receivedBytes);
    expect(restored.createdAt, sample.createdAt);
  });

  test('unknown persisted status safely restores as failed', () {
    final json = sample.toJson()..['status'] = 'not-a-status';
    final restored = DownloadItem.fromJson(Map<String, dynamic>.from(json));
    expect(restored.status, DownloadStatus.failed);
  });
}
