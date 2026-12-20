import 'package:flutter_test/flutter_test.dart';
import 'package:novaplayer/services/direct_download_policy.dart';

void main() {
  group('DirectDownloadPolicy', () {
    test('accepts ordinary HTTP and HTTPS URLs', () {
      expect(DirectDownloadPolicy.isAllowedUrl('https://example.com/video.mp4'), isTrue);
      expect(DirectDownloadPolicy.isAllowedUrl('http://cdn.example.org/file'), isTrue);
      expect(DirectDownloadPolicy.isAllowedUrl(' HTTPS://example.com/a '), isTrue);
    });

    test('rejects non-web schemes, malformed URLs and embedded credentials', () {
      expect(DirectDownloadPolicy.isAllowedUrl('file:///sdcard/video.mp4'), isFalse);
      expect(DirectDownloadPolicy.isAllowedUrl('javascript:alert(1)'), isFalse);
      expect(DirectDownloadPolicy.isAllowedUrl('blob:https://example.com/id'), isFalse);
      expect(DirectDownloadPolicy.isAllowedUrl('https://user:pass@example.com/file.mp4'), isFalse);
      expect(DirectDownloadPolicy.isAllowedUrl('https:///missing-host'), isFalse);
      expect(DirectDownloadPolicy.isAllowedUrl('not a url'), isFalse);
    });
  });
}
