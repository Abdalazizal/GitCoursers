import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_program_admissions.dart';

void main() {
  test('only pending and waitlisted applicants can be admitted', () {
    expect(AcademyProgramAdmissions.canAdmit('pending'), isTrue);
    expect(AcademyProgramAdmissions.canAdmit('waitlisted'), isTrue);
    expect(AcademyProgramAdmissions.canAdmit('admitted'), isFalse);
    expect(AcademyProgramAdmissions.canRevoke('admitted'), isTrue);
  });

  test('terminal applications can reapply but active applicants cannot', () {
    for (final status in ['pending', 'waitlisted', 'admitted']) {
      expect(AcademyProgramAdmissions.canApply(status), isFalse);
      expect(AcademyProgramAdmissions.active(status), isTrue);
    }
    for (final status in ['rejected', 'revoked', 'cancelled']) {
      expect(AcademyProgramAdmissions.canApply(status), isTrue);
      expect(AcademyProgramAdmissions.active(status), isFalse);
    }
    expect(AcademyProgramAdmissions.canApply(null), isTrue);
  });

  test('a queue action is only offered with a valid candidate and vacancy', () {
    expect(
        AcademyProgramAdmissions.canPromote(
            {'studentUid': 'student_2', 'expectedRevision': 1}, 1),
        isTrue);
    expect(
        AcademyProgramAdmissions.canPromote(
            {'studentUid': 'student_2', 'expectedRevision': 1}, 0),
        isFalse);
    expect(AcademyProgramAdmissions.canPromote(null, 1), isFalse);
  });

  test(
      'academic registration verification control only appears for admitted applicants',
      () {
    for (final status in [
      'pending',
      'waitlisted',
      'rejected',
      'revoked',
      'cancelled'
    ]) {
      expect(AcademyProgramAdmissions.canCheckAcademicRegistration(status),
          isFalse);
    }
    expect(AcademyProgramAdmissions.canCheckAcademicRegistration('admitted'),
        isTrue);
    expect(
        AcademyProgramAdmissions.canCheckAcademicRegistration(null), isFalse);
  });

  test('cohort picker accepts only typed, audited enrollment options', () {
    final good = <String, dynamic>{
      'id': 'cohort_1',
      'title': 'الشعبة المعتمدة',
      'cohortRevision': 3,
      'provenance': 'approved_internal_department_enrollment',
    };
    expect(AcademyProgramAdmissions.verifiedCohorts([good]).single['id'],
        'cohort_1');
    expect(() => AcademyProgramAdmissions.verifiedCohorts(null),
        throwsFormatException);
    expect(
        () => AcademyProgramAdmissions.verifiedCohorts([
              {...good, 'id': 'bad/id'}
            ]),
        throwsFormatException);
    expect(
        () => AcademyProgramAdmissions.verifiedCohorts([
              {...good, 'provenance': 'unverified'}
            ]),
        throwsFormatException);
    expect(() => AcademyProgramAdmissions.verifiedCohorts([good, good]),
        throwsFormatException);
  });

  test('Arabic student application states are explicit', () {
    expect(AcademyProgramAdmissions.statusLabel('waitlisted'),
        'في قائمة الانتظار');
    expect(AcademyProgramAdmissions.statusLabel('pending'),
        'بانتظار قرار الإدارة');
    expect(AcademyProgramAdmissions.statusLabel(null), 'لم يُقدم طلب بعد');
  });

  test('cohort requests require admitted programme but never imply enrollment',
      () {
    expect(AcademyProgramAdmissions.canRequestCohort('pending', null), isFalse);
    expect(AcademyProgramAdmissions.canRequestCohort('admitted', null), isTrue);
    expect(AcademyProgramAdmissions.canRequestCohort('admitted', 'pending'),
        isFalse);
    expect(AcademyProgramAdmissions.canRequestCohort('admitted', 'staged'),
        isFalse);
    expect(AcademyProgramAdmissions.canRequestCohort('admitted', 'declined'),
        isTrue);
    expect(AcademyProgramAdmissions.departmentWorkflowLabels['approved'],
        contains('تحقق'));
  });
  test('available cohort choices cannot impersonate approved enrollment', () {
    final candidate = <String, dynamic>{
      'id': 'cohort_1',
      'title': 'شعبة مؤسسية',
      'cohortRevision': 1,
      'remainingSeats': 4,
      'provenance': 'approved_internal_department_cohort',
    };
    expect(AcademyProgramAdmissions.requestableCohorts([candidate]).length, 1);
    expect(() => AcademyProgramAdmissions.verifiedCohorts([candidate]),
        throwsFormatException);
    expect(
        () => AcademyProgramAdmissions.requestableCohorts([
              {...candidate, 'remainingSeats': -1}
            ]),
        throwsFormatException);
    expect(
        () =>
            AcademyProgramAdmissions.requestableCohorts([candidate, candidate]),
        throwsFormatException);
  });
}
