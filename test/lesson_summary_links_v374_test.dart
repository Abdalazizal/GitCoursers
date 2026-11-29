import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_summary_bridge.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15, 13);
  final version = now.toIso8601String();
  final lesson = <String, dynamic>{
    'id': 'lesson_1',
    'type': 'lesson',
    'title': 'أمن الشبكات',
    'status': 'published',
    'updatedAt': version,
    'body': 'الفقرة الأولى\n\nالفقرة الثانية',
  };

  test('source anchor round-trips to lesson ID, version and paragraph', () {
    final doc = LessonSummaryBridge.draft(
        publishedLesson: lesson, paragraph: 1, id: 'summary_1', now: now);
    final ref = LessonSummaryReference.tryParse(doc['sourceRef'] as String);
    expect(ref, isNotNull);
    expect(ref!.lessonId, 'lesson_1');
    expect(ref.sourceVersion, version);
    expect(ref.paragraph, 2);
    expect(doc['markdown'], contains('الفقرة الثانية'));
    expect(KnowledgeStudio.validate([doc]), isEmpty);
  });

  test('external, invalid, forged and malformed anchors are not indexed', () {
    for (final source in [
      'https://example.org/lesson',
      'academy:other@bad-date#paragraph=1',
      'academy:lesson_1@$version#paragraph=-2',
      'academy:lesson_1@$version#paragraph=999999999999999999',
      'academy:lesson_1@$version#paragraph=0',
    ]) {
      expect(LessonSummaryReference.tryParse(source), isNull);
    }
  });

  test('only active summaries attached to the same lesson are returned', () {
    final linked = LessonSummaryBridge.draft(
        publishedLesson: lesson, paragraph: 0, id: 'linked', now: now);
    final archived = {...linked, 'id': 'old', 'archived': true};
    final unrelated = KnowledgeStudio.create(
        id: 'unrelated',
        title: 'ملاحظات أخرى',
        markdown: 'لا شيء',
        sourceRef: 'manual',
        now: now);
    final all = [archived, unrelated, linked];
    final results = LessonSummaryBridge.relatedDocuments(all, 'lesson_1');
    expect(results.length, 1);
    expect(results.single['id'], 'linked');
  });
}
