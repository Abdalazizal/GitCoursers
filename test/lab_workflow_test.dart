import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/lab_workflow.dart';

void main() {
  final steps = <Map<String, dynamic>>[
    {'id': 's2', 'order': 1},
    {'id': 's1', 'order': 0},
    {'id': 's3', 'order': 2},
  ];
  final at = DateTime.utc(2026, 11, 16, 8);

  group('training steps', () {
    test('next step follows the declared order, not list position', () {
      expect(LabWorkflow.nextStep(steps, {})!['id'], 's1');
      expect(LabWorkflow.nextStep(steps, {'s1'})!['id'], 's2');
      expect(LabWorkflow.nextStep(steps, {'s1', 's2', 's3'}), isNull);
    });

    test('duplicate ids or orders are refused', () {
      expect(
          LabWorkflow.validateSteps([
            {'id': 'a', 'order': 0},
            {'id': 'a', 'order': 1},
          ]),
          isNotEmpty);
      expect(
          LabWorkflow.validateSteps([
            {'id': 'a', 'order': 0},
            {'id': 'b', 'order': 0},
          ]),
          isNotEmpty);
      expect(
          () => LabWorkflow.nextStep([
                {'id': 'a', 'order': -1},
              ], {}),
          throwsFormatException);
    });
  });

  group('attempt log', () {
    final attempt = {
      'id': 'a1',
      'labId': 'net',
      'stepId': 's1',
      'outcome': 'passed',
      'at': '2026-11-16T08:00:00Z',
    };

    test('records a valid attempt without mutating the input', () {
      final existing = <Map<String, dynamic>>[];
      final next = LabWorkflow.recordAttempt(existing, attempt);
      expect(next.single['outcome'], 'passed');
      expect(existing, isEmpty);
    });

    test('refuses duplicate ids and unknown outcomes', () {
      final once = LabWorkflow.recordAttempt([], attempt);
      expect(() => LabWorkflow.recordAttempt(once, attempt),
          throwsFormatException);
      expect(
          () => LabWorkflow.recordAttempt(
              [], {...attempt, 'id': 'a2', 'outcome': 'graded_perfect'}),
          throwsFormatException);
    });

    test('keeps only the newest entries at the limit', () {
      var log = <Map<String, dynamic>>[];
      for (var i = 0; i < LabWorkflow.attemptLimit + 3; i++) {
        // Distinct times: identical lab, step, outcome and time is a
        // duplicate and is refused (section_05_item_08).
        log = LabWorkflow.recordAttempt(log, {
          ...attempt,
          'id': 'x$i',
          'at': DateTime.utc(2026, 11, 16, 8)
              .add(Duration(seconds: i))
              .toIso8601String()
        });
      }
      expect(log.length, LabWorkflow.attemptLimit);
      expect(log.first['id'], 'x3');
      expect(log.last['id'], 'x${LabWorkflow.attemptLimit + 2}');
    });
  });

  group('submissions', () {
    test('new submissions are always pending human review', () {
      final row = LabWorkflow.createSubmission(
          id: 'sub1', challengeId: 'ch1', text: '  حل  ', at: at);
      expect(row['state'], LabWorkflow.pendingReview);
      expect(row['text'], 'حل');
    });

    test('empty and oversized solutions are refused', () {
      expect(
          () => LabWorkflow.createSubmission(
              id: 'a', challengeId: 'c', text: '   ', at: at),
          throwsFormatException);
      expect(
          () => LabWorkflow.createSubmission(
              id: 'a',
              challengeId: 'c',
              text: 'x' * (LabWorkflow.maxSubmissionChars + 1),
              at: at),
          throwsFormatException);
    });

    test('duplicate submission ids are refused', () {
      final row = LabWorkflow.createSubmission(
          id: 'sub1', challengeId: 'ch1', text: 'حل', at: at);
      final once = LabWorkflow.addSubmission([], row);
      expect(() => LabWorkflow.addSubmission(once, row), throwsFormatException);
    });
  });
}
