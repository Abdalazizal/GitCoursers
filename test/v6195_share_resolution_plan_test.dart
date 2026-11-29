import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_share_resolution_plan.dart';

void main() {
  Map<String, dynamic> conflict({String? choice}) => {
        'id': 'body_0',
        'kind': 'body',
        'start': 0,
        'end': 1,
        'base': 'أ',
        'local': 'ب',
        'cloud': 'ج',
        'choice': choice
      };
  Map<String, dynamic> pending() => {
        'baseRevision': 1,
        'currentRevision': 2,
        'status': 'needs_choices',
        'conflicts': [conflict()]
      };
  test('pending resolution cannot commit', () {
    final p = KnowledgeShareResolutionPlan.parse(pending(),
        base: 1, current: 2, choices: {});
    expect(p.ready, false);
    expect(p.conflicts.single.content('cloud'), 'ج');
  });
  test('verified choice and approval produce ready plan', () {
    final raw = {
      ...pending(),
      'status': 'ready',
      'conflicts': [conflict(choice: 'local')],
      'proposed': {'title': 'عنوان', 'markdown': 'ب'},
      'approval': 'a' * 64
    };
    final p = KnowledgeShareResolutionPlan.parse(raw,
        base: 1, current: 2, choices: {'body_0': 'local'});
    expect(p.ready, true);
    expect(p.markdown, 'ب');
  });
  test('reject stale revision and mismatched choices', () {
    expect(
        () => KnowledgeShareResolutionPlan.parse(pending(),
            base: 1, current: 3, choices: {}),
        throwsFormatException);
    expect(
        () => KnowledgeShareResolutionPlan.parse(pending(),
            base: 1, current: 2, choices: {'body_0': 'local'}),
        throwsFormatException);
  });
  test('reject duplicate conflicts and unexpected approval', () {
    expect(
        () => KnowledgeShareResolutionPlan.parse(
            {
              ...pending(),
              'conflicts': [conflict(), conflict()]
            },
            base: 1,
            current: 2,
            choices: {}),
        throwsFormatException);
    expect(
        () => KnowledgeShareResolutionPlan.parse(
            {...pending(), 'approval': 'a' * 64},
            base: 1,
            current: 2,
            choices: {}),
        throwsFormatException);
  });
}
