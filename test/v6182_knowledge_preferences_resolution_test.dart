import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_preferences_sync.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_preferences_resolution.dart';

void main() {
  final local =
      KnowledgeTemplates.create(id: 'a', title: 'محلي', markdown: 'محتوى محلي');
  final cloud = {...local, 'title': 'سحابي'};
  final copyId = 'conflict_${List.filled(64, 'a').join()}';
  final copy = {...local, 'id': copyId};
  final token = List.filled(64, 'b').join();
  final remote = KnowledgePreferencesSnapshot.parse({
    'revision': 1,
    'payload': KnowledgePreferencesSnapshot.encode([cloud], 'cloud')
  });
  Map<String, dynamic> preview(List<Map<String, dynamic>> rows,
          {String? view = 'cloud'}) =>
      {
        'revision': 1,
        'payload': KnowledgePreferencesSnapshot.encode(rows, view),
        'summary': {
          'copies': [
            {'originalId': 'a', 'copyId': copyId}
          ]
        },
        'token': token,
        'unchanged': false,
      };
  KnowledgePreferencesResolution parse(Map<String, dynamic> raw) =>
      KnowledgePreferencesResolution.parse(raw,
          remote: remote,
          local: [local],
          localView: 'local',
          viewChoice: 'remote');
  test('validated plan retains local and cloud rows and verifies commit', () {
    final p = parse(preview([cloud, copy]));
    expect(p.copies, {'a': copyId});
    expect(
        p
            .verifyCommit({
              'revision': 2,
              'payload':
                  KnowledgePreferencesSnapshot.encode([cloud, copy], 'cloud')
            })
            .templates
            .length,
        2);
  });
  test('rejects preview missing original or conflict copy', () {
    expect(() => parse(preview([copy])), throwsFormatException);
    expect(() => parse(preview([cloud])), throwsFormatException);
  });
  test('rejects silent overwrite, unexpected view or extra row', () {
    expect(() => parse(preview([local, copy])), throwsFormatException);
    expect(() => parse(preview([cloud, copy], view: 'local')),
        throwsFormatException);
    expect(
        () => parse(preview([
              cloud,
              copy,
              {...local, 'id': 'extra'}
            ])),
        throwsFormatException);
  });
  test('rejects stale preview or changed commit', () {
    expect(
        () => parse({
              ...preview([cloud, copy]),
              'revision': 2
            }),
        throwsFormatException);
    final p = parse(preview([cloud, copy]));
    expect(
        () => p.verifyCommit({
              'revision': 3,
              'payload':
                  KnowledgePreferencesSnapshot.encode([cloud, copy], 'cloud')
            }),
        throwsFormatException);
    expect(
        () => p.verifyCommit({
              'revision': 2,
              'payload': KnowledgePreferencesSnapshot.encode([
                cloud,
                {...copy, 'title': 'changed'}
              ], 'cloud')
            }),
        throwsFormatException);
  });
  test('rejects incorrect unchanged flag and duplicate copy mapping', () {
    expect(
        () => parse({
              ...preview([cloud, copy]),
              'unchanged': true
            }),
        throwsFormatException);
    expect(
        () => parse({
              ...preview([cloud, copy]),
              'summary': {
                'copies': [
                  {'originalId': 'a', 'copyId': copyId},
                  {'originalId': 'a', 'copyId': copyId}
                ]
              }
            }),
        throwsFormatException);
  });
}
