/// Strict, bounded WebVTT parser for optional lesson captions. This is a
/// presentation aid, never evidence of attendance or lesson completion.
class LearningHallCue {
  const LearningHallCue(this.startMs, this.endMs, this.text);
  final int startMs, endMs;
  final String text;
}

class LearningHallVtt {
  static final _time = RegExp(r'^(?:(\d{2}):)?(\d{2}):(\d{2})\.(\d{3})$');

  static int? _milliseconds(String value) {
    final match = _time.firstMatch(value.trim());
    if (match == null) return null;
    final hours = int.parse(match.group(1) ?? '0');
    final minutes = int.parse(match.group(2)!);
    final seconds = int.parse(match.group(3)!);
    final millis = int.parse(match.group(4)!);
    if (minutes > 59 || seconds > 59 || hours > 23) return null;
    return ((hours * 60 + minutes) * 60 + seconds) * 1000 + millis;
  }

  static List<LearningHallCue> parse(String source) {
    if (source.length > 1024 * 1024) {
      throw const FormatException('Caption file too large');
    }
    final lines = source
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    if (lines.isEmpty || lines.first.trim() != 'WEBVTT') {
      throw const FormatException('Not a WebVTT caption file');
    }
    final result = <LearningHallCue>[];
    for (var i = 1; i < lines.length;) {
      if (lines[i].trim().isEmpty) {
        i++;
        continue;
      }
      final block = <String>[];
      while (i < lines.length && lines[i].trim().isNotEmpty) {
        block.add(lines[i++]);
        if (block.length > 16) {
          throw const FormatException('Caption block too large');
        }
      }
      if (block.isEmpty ||
          block.first.startsWith('NOTE') ||
          block.first.startsWith('STYLE') ||
          block.first.startsWith('REGION')) {
        continue;
      }
      final timingIndex = block.indexWhere((line) => line.contains(' --> '));
      if (timingIndex < 0 ||
          timingIndex > 1 ||
          timingIndex + 1 >= block.length) {
        continue;
      }
      final parts = block[timingIndex].split(' --> ');
      if (parts.length != 2) continue;
      final start = _milliseconds(parts[0]);
      final end = _milliseconds(parts[1].split(' ').first);
      if (start == null || end == null || end <= start || end > 86400000) {
        continue;
      }
      final text = block
          .skip(timingIndex + 1)
          .join(' ')
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.isEmpty || text.length > 2000) continue;
      result.add(LearningHallCue(start, end, text));
      if (result.length > 10000) {
        throw const FormatException('Too many caption cues');
      }
    }
    result.sort((a, b) => a.startMs.compareTo(b.startMs));
    return List.unmodifiable(result);
  }

  static String at(List<LearningHallCue> cues, int positionMs) {
    // Overlapping cues are possible; display the first chronological match.
    for (final cue in cues) {
      if (cue.startMs > positionMs) break;
      if (cue.endMs > positionMs) return cue.text;
    }
    return '';
  }
}
