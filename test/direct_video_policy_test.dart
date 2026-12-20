import 'package:flutter_test/flutter_test.dart';
import 'package:novaplayer/services/direct_video_policy.dart';

void main() {
  group('DirectVideoPolicy', () {
    test('accepts supported direct video file URLs', () {
      for (final url in [
        'https://cdn.example/video.mp4',
        'https://cdn.example/path/clip.WEBM?token=public',
        'http://media.example/movie.m4v#preview',
        'https://media.example/movie.mov',
        'https://media.example/movie.ogv',
      ]) {
        expect(DirectVideoPolicy.isSupportedDirectVideoUrl(url), isTrue, reason: url);
      }
    });

    test('rejects manifests, blob URLs and unsupported media', () {
      for (final url in [
        'https://media.example/master.m3u8',
        'https://media.example/stream.mpd',
        'blob:https://media.example/abc',
        'data:video/mp4;base64,AAAA',
        'https://media.example/video.mp4.exe',
        'https://media.example/page',
        'https://user:password@media.example/video.mp4',
        'javascript:alert(1)',
      ]) {
        expect(DirectVideoPolicy.isSupportedDirectVideoUrl(url), isFalse, reason: url);
      }
    });
  });
}
