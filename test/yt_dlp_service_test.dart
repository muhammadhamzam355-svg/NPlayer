import 'package:flutter_test/flutter_test.dart';
import 'package:novaplayer/services/yt_dlp_service.dart';

void main() {
  group('YtDlpService URL validation', () {
    final service = YtDlpService.instance;

    test('accepts public HTTP and HTTPS page URLs', () {
      expect(
        service.validateUrl('https://media.example/watch?id=1').scheme,
        'https',
      );
      expect(
        service.validateUrl('http://media.example/video').host,
        'media.example',
      );
    });

    test('rejects embedded credentials and missing hosts', () {
      expect(
        () => service.validateUrl('https://name:secret@media.example/video'),
        throwsFormatException,
      );
      expect(
        () => service.validateUrl('https:///missing-host'),
        throwsFormatException,
      );
    });

    test('trims surrounding whitespace', () {
      expect(
        service.validateUrl('  https://media.example/watch  ').host,
        'media.example',
      );
    });

    test('rejects unsupported and malformed URL schemes', () {
      expect(() => service.validateUrl('file:///sdcard/video.mp4'),
          throwsFormatException);
      expect(() => service.validateUrl('javascript:alert(1)'),
          throwsFormatException);
      expect(() => service.validateUrl('not a url'), throwsFormatException);
    });
  });
}
