class SubtitleCue {
  const SubtitleCue(this.start, this.end, this.text);

  final Duration start;
  final Duration end;
  final String text;
}

class SubtitleParser {
  static final RegExp _timing = RegExp(
    r'((?:\d{1,2}:)?\d{1,2}:\d{2}[,.]\d{3})\s*-->\s*((?:\d{1,2}:)?\d{1,2}:\d{2}[,.]\d{3})',
  );

  static List<SubtitleCue> parse(String source) {
    final normalized = source
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\uFEFF', '');
    final blocks = normalized.split(RegExp(r'\n\s*\n'));
    final cues = <SubtitleCue>[];
    for (final block in blocks) {
      final lines = block.split('\n');
      final index = lines.indexWhere((line) => _timing.hasMatch(line));
      if (index < 0) continue;
      final match = _timing.firstMatch(lines[index]);
      if (match == null) continue;
      final start = _parseTime(match.group(1)!);
      final end = _parseTime(match.group(2)!);
      final text = lines.skip(index + 1).join('\n').trim();
      if (start == null || end == null || end <= start || text.isEmpty) continue;
      cues.add(SubtitleCue(start, end, text));
    }
    cues.sort((a, b) => a.start.compareTo(b.start));
    return List.unmodifiable(cues);
  }

  static SubtitleCue? at(List<SubtitleCue> cues, Duration position) {
    for (final cue in cues) {
      if (position >= cue.start && position < cue.end) return cue;
    }
    return null;
  }

  static Duration? _parseTime(String value) {
    final parts = value.replaceAll(',', '.').split(':');
    if (parts.length != 2 && parts.length != 3) return null;
    final seconds = parts.last.split('.');
    if (seconds.length != 2) return null;
    final hours = parts.length == 3 ? int.tryParse(parts[0]) : 0;
    final minutes = int.tryParse(parts[parts.length - 2]);
    final wholeSeconds = int.tryParse(seconds[0]);
    final milliseconds = int.tryParse(seconds[1]);
    if (hours == null ||
        minutes == null ||
        wholeSeconds == null ||
        milliseconds == null) {
      return null;
    }
    if (minutes > 59 || wholeSeconds > 59 || milliseconds > 999) return null;
    return Duration(
      hours: hours,
      minutes: minutes,
      seconds: wholeSeconds,
      milliseconds: milliseconds,
    );
  }
}
