import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_vtt.dart';

void main() {
  test('parses chronological cues and supports synchronized search', () {
    final cues = LearningHallVtt.parse(
        'WEBVTT\n\n1\n00:00:01.000 --> 00:00:02.500\nمرحبا\n\n2\n00:00:03.000 --> 00:00:04.000\nالعالم\n');
    expect(cues.length, 2);
    expect(LearningHallVtt.at(cues, 1500), 'مرحبا');
    expect(LearningHallVtt.at(cues, 2600), '');
    expect(LearningHallVtt.at(cues, 3500), 'العالم');
  });
  test('rejects oversized and invalid captions', () {
    expect(() => LearningHallVtt.parse('wrong'), throwsFormatException);
    expect(() => LearningHallVtt.parse('WEBVTT\n${'x' * (1024 * 1024)}'),
        throwsFormatException);
  });
  test('ignores malformed timing and strips markup', () {
    final cues = LearningHallVtt.parse(
        'WEBVTT\n\n00:00:02.000 --> 00:00:01.000\nbad\n\n00:00:04.000 --> 00:00:05.000\n<b>valid</b>\n');
    expect(cues.length, 1);
    expect(cues.single.text, 'valid');
  });
}
