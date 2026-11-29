import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/lab_challenges.dart';

void main() {
  const c = LabChallenge(
    id: 'c1',
    title: 'اكتب دالة تجمع رقمين',
    scenario: 'لديك رقمان ويجب إرجاع مجموعهما',
    level: 'beginner',
    hints: ['ابدأ بتعريف الدالة', 'استخدم return'],
    timeLimitMinutes: 10,
    acceptanceTests: [
      'تعيد الدالة 2+3 = 5',
      'تعيد الدالة 0 عند إدخال صفر وصفر',
      'تقبل الأرقام السالبة',
    ],
  );
  const c2 = LabChallenge(
    id: 'c2',
    title: 'صمّم خوارزمية بحث',
    scenario: 'قائمة مرتبة',
    level: 'advanced',
    hints: [],
    timeLimitMinutes: 45,
    acceptanceTests: ['تجد العنصر الموجود'],
  );

  test('a complete challenge has no validation problems', () {
    expect(LabChallenges.validate(c), isEmpty);
  });

  test('empty title, unknown level and zero minutes give three problems', () {
    const bad = LabChallenge(
      id: 'x',
      title: '',
      scenario: 's',
      level: 'expert',
      hints: [],
      timeLimitMinutes: 0,
      acceptanceTests: ['t'],
    );
    final issues = LabChallenges.validate(bad);
    expect(issues, hasLength(3));
    expect(
        issues,
        containsAll([
          'عنوان التحدي فارغ',
          'مستوى غير معروف',
          'الوقت المقترح خارج المدى'
        ]));
  });

  test('more than five hints is refused', () {
    const many = LabChallenge(
      id: 'x',
      title: 't',
      scenario: 's',
      level: 'beginner',
      hints: ['1', '2', '3', '4', '5', '6'],
      timeLimitMinutes: 5,
      acceptanceTests: ['t'],
    );
    expect(LabChallenges.validate(many), contains('عدد التلميحات يتجاوز 5'));
  });

  test(
      'Arabic folding removes harakat and unifies alef, taa marbuta and alef maqsura',
      () {
    expect(LabChallenges.normalizeAr('إِسْلَام  آلة'), 'اسلام اله');
    expect(LabChallenges.normalizeAr('مَدرسَة'), 'مدرسه');
    expect(LabChallenges.normalizeAr('مُصطفى'), 'مصطفي');
  });

  test('filter by level, by folded query, and by blank query', () {
    final all = [c, c2];
    expect(LabChallenges.filter(all, level: 'beginner'), [c]);
    expect(LabChallenges.filter(all, query: 'دالة'), [c]);
    expect(LabChallenges.filter(all, query: 'مرتبة'), [c2]);
    expect(LabChallenges.filter(all, query: '   '), [c, c2]);
    expect(LabChallenges.filter(all, query: 'غير موجود'), isEmpty);
  });

  test('hints are revealed one by one and stop at the last one', () {
    expect(LabChallenges.hintAt(c, 0), 'ابدأ بتعريف الدالة');
    expect(LabChallenges.hintAt(c, 1), 'استخدم return');
    expect(LabChallenges.hintAt(c, 2), isNull);
    expect(LabChallenges.hintAt(c, -1), isNull);
  });

  test('partial self-check lists the open test and never claims a pass', () {
    final e = LabChallenges.explain(c, {0, 2});
    expect(e.met, 2);
    expect(e.total, 3);
    expect(e.unmet, ['تعيد الدالة 0 عند إدخال صفر وصفر']);
    expect(e.text, contains('تحقق 2 من 3'));
    expect(e.text, isNot(contains('مقبول')));
  });

  test('full self-check still waits for teacher review', () {
    final e = LabChallenges.explain(c, {0, 1, 2});
    expect(e.unmet, isEmpty);
    expect(e.text, contains('بانتظار مراجعة المعلم'));
  });

  test('a check index that does not exist is refused', () {
    expect(() => LabChallenges.explain(c, {3}), throwsFormatException);
  });

  test('progress keeps sorted ticks and revealed hints, one row per challenge',
      () {
    final first = LabChallenges.progressRow(
        challenge: c,
        checked: {2, 0},
        revealed: 1,
        at: DateTime.utc(2026, 11, 16));
    expect(first['checked'], [0, 2]);
    expect(first['revealed'], 1);
    var rows = LabChallenges.saveProgress([], first);
    rows = LabChallenges.saveProgress(
        rows,
        LabChallenges.progressRow(
            challenge: c,
            checked: {1},
            revealed: 2,
            at: DateTime.utc(2026, 11, 16)));
    expect(rows, hasLength(1));
    expect(LabChallenges.progressFor(rows, 'c1')!['checked'], [1]);
    expect(LabChallenges.progressFor(rows, 'other'), isNull);
  });

  test('progress refuses a missing test index or more hints than exist', () {
    expect(
        () => LabChallenges.progressRow(
            challenge: c, checked: {3}, revealed: 0, at: DateTime.utc(2026)),
        throwsFormatException);
    expect(
        () => LabChallenges.progressRow(
            challenge: c, checked: {}, revealed: 3, at: DateTime.utc(2026)),
        throwsFormatException);
  });
}
