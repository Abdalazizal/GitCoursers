// Acceptance test for portfolio system section_04_item_05 «الوسوم».
// Acceptance line: «تغيير الوسم لا يقطع ارتباط الملخص بالدروس».
// The other section 04 lines are proven by existing tests listed in
// assets/data/portfolio_acceptance_first50.json.
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/lesson_summary_bridge.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_tags.dart';

void main() {
  group('section_04_item_05 الوسوم: تغيير الوسم لا يقطع ارتباط الملخص بالدروس',
      () {
    final now = DateTime.utc(2026, 12, 8, 9);
    final lesson = <String, dynamic>{
      'id': 'lesson_1',
      'type': 'lesson',
      'title': 'أمن الشبكات',
      'status': 'published',
      'updatedAt': now.toIso8601String(),
      'body': 'الفقرة الأولى\n\nالفقرة الثانية',
    };

    test('merging a tag keeps the summary linked to its lesson and paragraph',
        () {
      final linked = {
        ...LessonSummaryBridge.draft(
            publishedLesson: lesson, paragraph: 1, id: 'linked', now: now),
        'tags': ['شبكات', 'أمن'],
      };
      final merged = KnowledgeTags.merge([linked], 'شبكات', 'الشبكات',
          now: now.add(const Duration(hours: 1)));
      expect(merged.changed, 1);
      final doc = merged.docs.single;
      expect(doc['tags'], containsAll(['الشبكات', 'أمن']));
      expect(doc['sourceRef'], linked['sourceRef']);
      expect(doc['version'], linked['version']);
      expect(KnowledgeStudio.validate([doc]), isEmpty);
      final related =
          LessonSummaryBridge.relatedDocuments(merged.docs, 'lesson_1');
      expect(related.single['id'], 'linked');
      final ref = LessonSummaryReference.tryParse(doc['sourceRef'] as String);
      expect(ref!.paragraph, 2);
    });
  });
}
