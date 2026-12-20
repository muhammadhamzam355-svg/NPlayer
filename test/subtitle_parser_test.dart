import 'package:flutter_test/flutter_test.dart';
import 'package:novaplayer/services/subtitle_parser.dart';

void main() {
  test('parses SRT cues and sorts them by start time', () {
    final cues = SubtitleParser.parse('''
2
00:00:03,000 --> 00:00:05,500
Second line

1
00:00:01,000 --> 00:00:02,000
First line
''');

    expect(cues, hasLength(2));
    expect(cues.first.text, 'First line');
    expect(cues.first.start, const Duration(seconds: 1));
    expect(cues.last.end, const Duration(seconds: 5, milliseconds: 500));
  });

  test('parses WebVTT timestamps without an hours field', () {
    final cues = SubtitleParser.parse('''
WEBVTT

00:01.250 --> 00:02.500
Hello from VTT
''');

    expect(cues, hasLength(1));
    expect(cues.single.start, const Duration(seconds: 1, milliseconds: 250));
    expect(cues.single.text, 'Hello from VTT');
  });

  test('returns the cue active at the requested playback position', () {
    final cues = SubtitleParser.parse('''
00:00:01.000 --> 00:00:03.000
Visible
''');

    expect(SubtitleParser.at(cues, const Duration(seconds: 2))?.text, 'Visible');
    expect(SubtitleParser.at(cues, const Duration(seconds: 3)), isNull);
  });

  test('ignores malformed and empty subtitle blocks', () {
    expect(
      SubtitleParser.parse('''
not a timestamp
No cue

00:00:03,000 --> 00:00:01,000
Invalid range
'''),
      isEmpty,
    );
  });
}
