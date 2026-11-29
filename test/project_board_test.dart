import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/delivery/project_board.dart';

void main() {
  final scope = Map<String, dynamic>.from(
      jsonDecode(File('assets/data/project_scope.json').readAsStringSync()));
  test(
      'authoritative scope contains 134 unique units and ten phases without legacy proposals',
      () {
    expect((scope['requirements'] as List).length, 134);
    expect((scope['phases'] as List).map((r) => r['id']).toSet(),
        List.generate(10, (i) => i + 1).toSet());
    final state = ProjectBoard.seed(scope);
    expect(ProjectBoard.validate(state, scope), isEmpty);
    expect(
        ProjectBoard.records(state).every((r) => r['status'] == 'يحتاج قرارًا'),
        isTrue);
  });
  test(
      'completion rejects missing evidence, failed tests and unfinished dependencies',
      () {
    final state = ProjectBoard.seed(scope);
    final rows = state['records'] as List;
    rows[0]['status'] = 'مكتمل';
    expect(ProjectBoard.validate(state, scope), isNotEmpty);
    rows[0].addAll({
      'result': 'ناجح',
      'evidence': 'report.md',
      'command': 'flutter test: exit 0',
      'environment': 'Linux Flutter 3.35.7',
      'reviewer': 'Reviewer',
      'files': 'lib/main.dart',
      'verifiedOn': '2026-11-15'
    });
    expect(ProjectBoard.validate(state, scope), isEmpty);
    rows[0]['dependencies'] = [rows[1]['id']];
    expect(ProjectBoard.validate(state, scope),
        contains('لا يُعتمد سجل قبل إنجاز تبعياته'));
  });
  test('rejects impossible dates and cycles, accepts leap date', () {
    expect(ProjectBoard.validDate('2026-02-30'), isFalse);
    expect(ProjectBoard.validDate('2024-02-29'), isTrue);
    final state = ProjectBoard.seed(scope);
    final rows = state['records'] as List;
    rows[0]['dependencies'] = [rows[1]['id']];
    rows[1]['dependencies'] = [rows[0]['id']];
    expect(ProjectBoard.validate(state, scope), contains('تبعيات دائرية'));
  });
  test('rejects incompatible restore, duplicate IDs and unknown references',
      () {
    final state = ProjectBoard.seed(scope);
    state['sourceHash'] = 'other';
    expect(ProjectBoard.validate(state, scope), isNotEmpty);
    state['sourceHash'] = scope['sha256'];
    final rows = state['records'] as List;
    rows[0]['requirementId'] = 'missing';
    rows[1]['id'] = rows[0]['id'];
    expect(ProjectBoard.validate(state, scope).length, greaterThanOrEqualTo(2));
  });
}
