import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/projects/project_tracker.dart';
import 'package:smart_horizons_academy/core/projects/project_workflow.dart';

Map<String, dynamic> base({DateTime? deadline}) => ProjectTracker.createProject(
    id: 'P',
    title: 'مشروع أ',
    deadline: deadline,
    now: DateTime.utc(2026, 11, 1));

final criteria = [
  {'id': 'c1', 'name': 'الجودة', 'weight': 60},
  {'id': 'c2', 'name': 'التوثيق', 'weight': 40},
];

Map<String, dynamic> submitted() {
  var p = {...base(), 'workflow': 'in_progress'};
  p = ProjectWorkflow.setCriteria(p, criteria, now: DateTime.utc(2026, 11, 2));
  p = ProjectWorkflow.addSubmission(p,
      reference: 'report.pdf', now: DateTime.utc(2026, 11, 3));
  return ProjectWorkflow.changeWorkflow(p, 'submitted',
      now: DateTime.utc(2026, 11, 4));
}

void main() {
  test('a new project starts as an idea and cannot jump to in-progress', () {
    final p = base();
    expect(ProjectWorkflow.stateOf(p), 'idea');
    expect(() => ProjectWorkflow.changeWorkflow(p, 'in_progress'),
        throwsStateError);
    expect(
        ProjectWorkflow.changeWorkflow(p, 'planning')['workflow'], 'planning');
  });

  test('submitting needs a chosen version and criteria', () {
    final noVersion = {...base(), 'workflow': 'in_progress'};
    expect(
        () => ProjectWorkflow.changeWorkflow(noVersion, 'submitted'),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', contains('نسخة التسليم'))));
    final noCriteria =
        ProjectWorkflow.addSubmission(noVersion, reference: 'r.pdf');
    expect(
        () => ProjectWorkflow.changeWorkflow(noCriteria, 'submitted'),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', contains('معايير'))));
  });

  test('criteria must total exactly 100, with unique ids', () {
    expect(
        () => ProjectWorkflow.cleanCriteria([
              {'id': 'a', 'name': 'أ', 'weight': 60},
              {'id': 'b', 'name': 'ب', 'weight': 30},
            ]),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('90'))));
    expect(
        () => ProjectWorkflow.cleanCriteria([
              {'id': 'a', 'name': 'أ', 'weight': 50},
              {'id': 'a', 'name': 'ب', 'weight': 50},
            ]),
        throwsFormatException);
    expect(ProjectWorkflow.cleanCriteria(const []), isEmpty);
  });

  test('a supervisor review gives the weighted score: 80×60% + 50×40% = 68',
      () {
    final reviewed = ProjectWorkflow.review(submitted(),
        reviewerId: 'R1',
        scores: {'c1': 80, 'c2': 50},
        now: DateTime.utc(2026, 11, 5));
    expect(ProjectWorkflow.stateOf(reviewed), 'reviewed');
    expect((reviewed['review'] as Map)['finalScore'], 68);
  });

  test(
      'a team member cannot review its own project, and a missing score is refused',
      () {
    final withOwner = ProjectWorkflow.addMember(submitted(),
        id: 'O1', name: 'أحمد', role: 'owner');
    expect(
        () => ProjectWorkflow.review(withOwner,
            reviewerId: 'O1', scores: {'c1': 80, 'c2': 50}),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', contains('تضارب'))));
    expect(
        () => ProjectWorkflow.review(submitted(),
            reviewerId: 'R1', scores: {'c1': 80}),
        throwsA(isA<FormatException>()));
  });

  test('a recorded adjustment keeps the old value and recomputes the score',
      () {
    final reviewed = ProjectWorkflow.review(submitted(),
        reviewerId: 'R1', scores: {'c1': 80, 'c2': 50});
    final adjusted = ProjectWorkflow.adjustReview(reviewed,
        criterionId: 'c1',
        to: 70,
        reason: 'تصحيح',
        by: 'R1',
        now: DateTime.utc(2026, 11, 6));
    final review = adjusted['review'] as Map;
    // 70×60 + 50×40 = 6200 / 100 = 62
    expect(review['finalScore'], 62);
    final changes = review['adjustments'] as List;
    expect(changes.length, 1);
    expect((changes.single as Map)['from'], 80);
    expect((changes.single as Map)['to'], 70);
  });

  test('completion needs a passing score and every approved task done', () {
    final reviewed = ProjectWorkflow.review(submitted(),
        reviewerId: 'R1', scores: {'c1': 40, 'c2': 40});
    expect(
        () => ProjectWorkflow.changeWorkflow(reviewed, 'completed'),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', contains('50'))));
    final passing = ProjectWorkflow.review(submitted(),
        reviewerId: 'R1', scores: {'c1': 80, 'c2': 50});
    expect(
        () => ProjectWorkflow.changeWorkflow(passing, 'completed', tasks: [
              {'id': 'T1', 'projectId': 'P', 'status': 'doing'}
            ]),
        throwsStateError);
    final done = ProjectWorkflow.changeWorkflow(passing, 'completed', tasks: [
      {'id': 'T1', 'projectId': 'P', 'status': 'done'}
    ]);
    expect(ProjectWorkflow.stateOf(done), 'completed');
  });

  test('a returned project resumes work, and the return path is valid', () {
    final reviewed = ProjectWorkflow.review(submitted(),
        reviewerId: 'R1', scores: {'c1': 40, 'c2': 40});
    final returned = ProjectWorkflow.changeWorkflow(reviewed, 'returned');
    expect(ProjectWorkflow.changeWorkflow(returned, 'in_progress')['workflow'],
        'in_progress');
  });

  test('a late version is flagged, and only an on-time version can be chosen',
      () {
    var p = {
      ...base(deadline: DateTime.utc(2026, 11, 5)),
      'workflow': 'in_progress'
    };
    p = ProjectWorkflow.addSubmission(p,
        reference: 'v1.pdf', now: DateTime.utc(2026, 11, 3));
    p = ProjectWorkflow.addSubmission(p,
        reference: 'v2.pdf', now: DateTime.utc(2026, 11, 10));
    final subs = p['submissions'] as List;
    expect((subs[0] as Map)['late'], false);
    expect((subs[1] as Map)['late'], true);
    expect(() => ProjectWorkflow.selectSubmission(p, 2), throwsStateError);
    expect((ProjectWorkflow.selectSubmission(p, 1))['submittedVersion'], 1);
  });

  test(
      'a milestone cannot fall after the project deadline, and must be a real date',
      () {
    final p = base(deadline: DateTime.utc(2026, 11, 5));
    expect(
        ProjectWorkflow.addMilestone(p,
            id: 'm1', title: 'تصميم', due: '2026-11-05')['milestones'],
        isNotEmpty);
    expect(
        () => ProjectWorkflow.addMilestone(p,
            id: 'm2', title: 'تنفيذ', due: '2026-11-20'),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('بعد موعد'))));
    expect(
        () => ProjectWorkflow.addMilestone(p,
            id: 'm3', title: 'خطأ', due: '2026-02-30'),
        throwsFormatException);
    expect(ProjectWorkflow.parseDate('2024-02-29'), isNotNull);
    expect(ProjectWorkflow.parseDate('2026-02-29'), isNull);
  });

  test(
      'team membership: one owner, no duplicates, owner cannot be removed, reviewers cannot join',
      () {
    var p = ProjectWorkflow.addMember(base(),
        id: 'O1', name: 'أحمد', role: 'owner');
    p = ProjectWorkflow.addMember(p, id: 'M1', name: 'سارة', role: 'member');
    expect(
        () => ProjectWorkflow.addMember(p,
            id: 'M1', name: 'سارة', role: 'member'),
        throwsFormatException);
    expect(
        () =>
            ProjectWorkflow.addMember(p, id: 'O2', name: 'خالد', role: 'owner'),
        throwsFormatException);
    expect(() => ProjectWorkflow.removeMember(p, 'O1'), throwsStateError);
    expect(
        (ProjectWorkflow.removeMember(p, 'M1')['members'] as List).length, 1);
    final reviewed = ProjectWorkflow.review(submitted(),
        reviewerId: 'R1', scores: {'c1': 80, 'c2': 50});
    expect(
        () => ProjectWorkflow.addMember(reviewed,
            id: 'R1', name: 'مراجع', role: 'member'),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', contains('تضارب'))));
  });

  test(
      'peer reviews are averaged, anonymous names are hidden, and members cannot review',
      () {
    var p = submitted();
    p = ProjectWorkflow.addPeerReview(p,
        reviewerId: 'R2', scores: {'c1': 90, 'c2': 70}, anonymous: true);
    p = ProjectWorkflow.addPeerReview(p,
        reviewerId: 'R3', scores: {'c1': 70, 'c2': 50}, anonymous: false);
    // (90×60 + 70×40)/100 = 82; (70×60 + 50×40)/100 = 62; average (82+62)/2 = 72
    final summary = ProjectWorkflow.peerSummary(p);
    expect(summary.count, 2);
    expect(summary.average, 72);
    expect(summary.visible[0]['reviewer'], 'مجهول');
    expect(summary.visible[1]['reviewer'], 'R3');
    expect(
        () => ProjectWorkflow.addPeerReview(p,
            reviewerId: 'R2', scores: {'c1': 60, 'c2': 60}, anonymous: false),
        throwsStateError);
    final withMember =
        ProjectWorkflow.addMember(p, id: 'M1', name: 'سارة', role: 'member');
    expect(
        () => ProjectWorkflow.addPeerReview(withMember,
            reviewerId: 'M1', scores: {'c1': 60, 'c2': 60}, anonymous: false),
        throwsA(isA<StateError>()
            .having((e) => e.message, 'message', contains('تضارب'))));
  });

  test(
      'showcase needs consent and a completed project, and withdrawing consent removes it',
      () {
    final done = {
      ...submitted(),
      'workflow': 'completed',
      'review': {'finalScore': 68}
    };
    expect(() => ProjectWorkflow.publishShowcase(done, publish: true),
        throwsStateError);
    final consented = ProjectWorkflow.setShowcaseConsent(done, consent: true);
    expect(() => ProjectWorkflow.publishShowcase(submitted(), publish: true),
        throwsStateError);
    final shown = ProjectWorkflow.publishShowcase(consented, publish: true);
    expect(shown['showcase'], true);
    expect(
        ProjectWorkflow.setShowcaseConsent(shown, consent: false)['showcase'],
        false);
  });

  test('skill and track links must point at live curriculum records', () {
    final nodes = [
      {'id': 'S1', 'type': 'skill', 'archived': false},
      {'id': 'S2', 'type': 'skill', 'archived': true},
      {'id': 'T1', 'type': 'track', 'archived': false},
    ];
    expect(
        ProjectWorkflow.linkIssues({
          ...base(),
          'skillIds': ['S1'],
          'trackId': 'T1'
        }, nodes),
        isEmpty);
    expect(
        ProjectWorkflow.linkIssues({
          ...base(),
          'skillIds': ['S1', 'S2', 'missing'],
          'trackId': 'T0'
        }, nodes)
            .length,
        3);
  });

  test(
      'validation reports a bad workflow, bad version numbers, and showcase without completion',
      () {
    expect(
        ProjectWorkflow.validateWorkflow({...base(), 'workflow': 'bogus'})
            .length,
        1);
    expect(
        ProjectWorkflow.validateWorkflow({
          ...base(),
          'submissions': [
            {
              'version': 1,
              'at': '2026-11-01T00:00:00.000Z',
              'reference': 'a',
              'late': false
            },
            {
              'version': 3,
              'at': '2026-11-02T00:00:00.000Z',
              'reference': 'b',
              'late': false
            },
          ],
        }).length,
        1);
    expect(
        ProjectWorkflow.validateWorkflow({
          ...base(),
          'workflow': 'in_progress',
          'showcase': true,
          'showcaseConsent': true,
        }).length,
        1);
  });

  test('the project tracker validation includes the workflow rules', () {
    final errors = ProjectTracker.validateAll([
      {...base(), 'workflow': 'bogus'}
    ], const []);
    expect(errors.any((e) => e.contains('حالة سير العمل')), isTrue);
  });
}
