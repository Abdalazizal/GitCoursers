import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/enterprise/requirement_tracker.dart';

void main() {
  test('status cannot claim even user verification without review evidence',
      () {
    final ids = {'section_01_item_01'};
    expect(
        RequirementTracker.validate(
            {'id': 'section_01_item_01', 'status': 'user_verified'}, ids),
        isNotEmpty);
    expect(
        RequirementTracker.validate({
          'id': 'section_01_item_01',
          'status': 'user_verified',
          'check': 'flutter test',
          'result': 'passed',
          'environment': 'Flutter 3.35.7 Linux',
          'reviewer': 'Reviewer A'
        }, ids),
        isEmpty);
    expect(
        RequirementTracker.validate(
            {'id': 'invented', 'status': 'not_started'}, ids),
        isNotEmpty);
  });
  test('counts are based only on explicitly stored statuses', () {
    final result = RequirementTracker.counts([
      {'id': 'a', 'status': 'in_progress'},
      {'id': 'b', 'status': 'ready_for_review'},
    ], {
      'a',
      'b',
      'c'
    });
    expect(result['total'], 3);
    expect(result['in_progress'], 1);
    expect(result['ready_for_review'], 1);
    expect(result['not_started'], 1);
    expect(result['user_verified'], 0);
  });
}
