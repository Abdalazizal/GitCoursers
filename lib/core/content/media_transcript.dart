/// Offline transcript utilities. Timestamps are milliseconds from media start.
class TranscriptCue {
  const TranscriptCue(this.startMs, this.endMs, this.text);
  final int startMs;
  final int endMs;
  final String text;

  Map<String, dynamic> toJson() =>
      {'startMs': startMs, 'endMs': endMs, 'text': text};

  static TranscriptCue fromJson(Map<String, dynamic> json) => TranscriptCue(
      (json['startMs'] as num).toInt(),
      (json['endMs'] as num).toInt(),
      json['text'] as String);
}

class MediaTranscript {
  static List<String> validate(List<TranscriptCue> cues) {
    final errors = <String>[];
    var previousEnd = 0;
    for (var i = 0; i < cues.length; i++) {
      final c = cues[i];
      if (c.startMs < 0 || c.endMs <= c.startMs) {
        errors.add('المقطع ${i + 1}: توقيت غير صالح');
      }
      if (i > 0 && c.startMs < previousEnd) {
        errors.add('المقطع ${i + 1}: تداخل مع السابق');
      }
      if (c.text.trim().isEmpty) errors.add('المقطع ${i + 1}: النص فارغ');
      previousEnd = c.endMs;
    }
    return errors;
  }

  static String timestamp(int milliseconds) {
    final hours = milliseconds ~/ 3600000;
    final minutes = (milliseconds ~/ 60000) % 60;
    final seconds = (milliseconds ~/ 1000) % 60;
    final millis = milliseconds % 1000;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')},${millis.toString().padLeft(3, '0')}';
  }

  static String toSrt(List<TranscriptCue> cues) {
    final errors = validate(cues);
    if (errors.isNotEmpty) throw FormatException(errors.join('؛ '));
    return [
      for (var i = 0; i < cues.length; i++)
        '${i + 1}\n${timestamp(cues[i].startMs)} --> ${timestamp(cues[i].endMs)}\n${cues[i].text.trim()}\n'
    ].join('\n');
  }

  static int? parseSeconds(String source) {
    final value = double.tryParse(source.trim());
    if (value == null || !value.isFinite || value < 0 || value > 86400) {
      return null;
    }
    return (value * 1000).round();
  }
}
