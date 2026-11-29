import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/lesson_summary_bridge.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15);
  final lesson = {
    ...AcademyCurriculum.create(
        id: 'lesson1',
        type: 'lesson',
        title: 'تعليم',
        body: 'فقرة أولى\n\nفقرة ثانية',
        outcome: 'تعلّم',
        now: now),
    'status': 'published'
  };
  test('الاقتباس يحتفظ بمعرّف المصدر ونسخته والفقرة دون تعديل المصدر', () {
    final summary = LessonSummaryBridge.draft(
        publishedLesson: lesson, paragraph: 1, id: 'summary_1', now: now);
    expect(summary['markdown'], contains('> فقرة ثانية'));
    expect(summary['markdown'], isNot(contains('> فقرة أولى')));
    expect(summary['sourceRef'], contains('academy:lesson1@'));
    expect(summary['sourceRef'], contains('#paragraph=2'));
    expect(KnowledgeStudio.validate([summary]), isEmpty);
    expect(lesson['body'], 'فقرة أولى\n\nفقرة ثانية');
  });
  test('يرفض الاقتباس من مصدر غير منشور أو فقرة خارج النطاق', () {
    expect(
        () => LessonSummaryBridge.draft(
            publishedLesson: {...lesson, 'status': 'draft'},
            paragraph: 0,
            id: 's'),
        throwsStateError);
    expect(
        () => LessonSummaryBridge.draft(
            publishedLesson: lesson, paragraph: 3, id: 's'),
        throwsRangeError);
  });
}
