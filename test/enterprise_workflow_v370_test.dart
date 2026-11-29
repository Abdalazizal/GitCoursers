import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/enterprise/enterprise_workflow.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15, 12);
  Map<String, dynamic> record() => {
        'id': 'r-1',
        'title': 'ملف',
        'status': 'draft',
        'revision': 1,
        'archivedAt': null,
        'history': <Map<String, dynamic>>[],
      };

  test('workflow follows explicit transitions and writes a revisioned reason',
      () {
    final review = EnterpriseWorkflow.change(
        record: record(),
        target: 'in_review',
        reason: 'مطابقة أولية للبيانات',
        now: now);
    expect(review['revision'], 2);
    expect(review['status'], 'in_review');
    expect((review['history'] as List).single['from'], 'draft');
    expect(
        (review['history'] as List).single['reason'], 'مطابقة أولية للبيانات');
    final rejected = EnterpriseWorkflow.change(
        record: review,
        target: 'rejected_local',
        reason: 'يلزم تصحيح المصدر',
        now: now);
    expect(rejected['revision'], 3);
    expect(EnterpriseWorkflow.mayEdit(rejected), isTrue);
    expect(EnterpriseWorkflow.mayEdit(review), isFalse);
  });

  test('cannot skip review or edit archived data', () {
    expect(
        () => EnterpriseWorkflow.change(
            record: record(),
            target: 'accepted_local',
            reason: 'اعتماد نهائي غير صحيح',
            now: now),
        throwsStateError);
    expect(
        () => EnterpriseWorkflow.change(
            record: record(), target: 'in_review', reason: 'لا', now: now),
        throwsFormatException);
    final archived = {...record(), 'archivedAt': '2026-11-15T12:00:00Z'};
    expect(
        () => EnterpriseWorkflow.change(
            record: archived,
            target: 'in_review',
            reason: 'تجربة غير مسموحة',
            now: now),
        throwsStateError);
  });

  test('local metrics count only active records', () {
    expect(
        EnterpriseWorkflow.counts([
          record(),
          {...record(), 'status': 'accepted_local'},
          {...record(), 'archivedAt': '2026-11-15T12:00:00Z'},
        ]),
        {'draft': 1, 'in_review': 0, 'accepted_local': 1, 'rejected_local': 0});
  });
}
