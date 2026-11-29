import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/code_draft.dart';
import 'package:smart_horizons_academy/core/labs/submission_review.dart';

void main() {
  final at = DateTime.utc(2026, 11, 16, 8);

  group('code drafts (write-only)', () {
    test('create starts at revision 1 and a save increments it', () {
      final first = CodeDraft.create(
          id: 'd1', language: 'dart', text: 'void main(){}', at: at);
      expect(first['revision'], 1);
      final second = CodeDraft.save(first, 'void main(){ print(1); }',
          expectedRevision: 1, at: at);
      expect(second['revision'], 2);
      expect(first['revision'], 1, reason: 'the original draft is not mutated');
    });

    test('a stale revision is refused and nothing changes', () {
      final draft =
          CodeDraft.create(id: 'd1', language: 'python', text: 'a', at: at);
      final saved = CodeDraft.save(draft, 'b', expectedRevision: 1, at: at);
      // The other view still holds revision 1 while the stored draft is now 2.
      expect(() => CodeDraft.save(saved, 'c', expectedRevision: 1, at: at),
          throwsStateError);
      expect(saved['text'], 'b');
    });

    test('unsupported languages and oversized text are refused', () {
      expect(
          () => CodeDraft.create(id: 'd', language: 'bash', text: '', at: at),
          throwsFormatException);
      expect(
          () => CodeDraft.create(
              id: 'd',
              language: 'dart',
              text: 'x' * (CodeDraft.maxChars + 1),
              at: at),
          throwsFormatException);
    });
  });

  group('teacher review (human only)', () {
    final pending = {'id': 's1', 'state': 'pending_review', 'text': 'حل'};

    test('approval records the reviewer and moves out of pending', () {
      final reviewed = SubmissionReview.decide(pending,
          decision: 'approved', reviewerId: 'teacher-1', at: at);
      expect(reviewed['state'], 'approved');
      expect(reviewed['reviewerId'], 'teacher-1');
    });

    test('revision requests need a note', () {
      expect(
          () => SubmissionReview.decide(pending,
              decision: 'needs_revision', reviewerId: 't', note: '   ', at: at),
          throwsFormatException);
      final reviewed = SubmissionReview.decide(pending,
          decision: 'needs_revision',
          reviewerId: 't',
          note: 'أضف الشرط',
          at: at);
      expect(reviewed['reviewNote'], 'أضف الشرط');
    });

    test(
        'a reviewer id is required and already-reviewed rows cannot be re-decided',
        () {
      expect(
          () => SubmissionReview.decide(pending,
              decision: 'approved', reviewerId: '', at: at),
          throwsFormatException);
      final reviewed = SubmissionReview.decide(pending,
          decision: 'approved', reviewerId: 't', at: at);
      expect(
          () => SubmissionReview.decide(reviewed,
              decision: 'approved', reviewerId: 't', at: at),
          throwsStateError);
    });

    test('unknown decisions such as an automatic grade are refused', () {
      expect(
          () => SubmissionReview.decide(pending,
              decision: 'auto_graded', reviewerId: 't', at: at),
          throwsFormatException);
    });
  });
}
