import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_preferences_sync.dart';

void main() {
  final a = KnowledgeTemplates.create(id: 'a', title: 'أ', markdown: 'نص');
  final b = KnowledgeTemplates.create(id: 'b', title: 'ب', markdown: 'نص');
  KnowledgePreferencesSnapshot snapshot(List<Map<String, dynamic>> rows) =>
      KnowledgePreferencesSnapshot.parse({
        'revision': 1,
        'payload': KnowledgePreferencesSnapshot.encode(rows, null)
      });
  test('empty server revision', () {
    expect(
        KnowledgePreferencesSnapshot.parse({'revision': 0, 'payload': null})
            .templates,
        isEmpty);
  });
  test('union preserves both templates', () {
    expect(snapshot([b]).addTo([a]).map((v) => v['id']), ['a', 'b']);
  });
  test('same-id change blocks all local writes', () {
    expect(
        () => snapshot([
              {...a, 'title': 'آخر'},
              b
            ]).addTo([a]),
        throwsFormatException);
  });
  test('canonical key ordering is not a conflict', () {
    expect(snapshot([Map.fromEntries(a.entries.toList().reversed)]).addTo([a]),
        [a]);
  });
  test('invalid server data does not decode', () {
    expect(
        () => KnowledgePreferencesSnapshot.parse(
            {'revision': 1, 'payload': '{}'}),
        throwsFormatException);
  });
}
