import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_restore_guard.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15);
  List<Map<String, dynamic>> chain() {
    final nodes = <Map<String, dynamic>>[];
    String? parent;
    for (final type in AcademyCurriculum.types) {
      nodes.add({
        ...AcademyCurriculum.create(
            id: type,
            type: type,
            parentId: parent,
            title: type,
            body: 'فقرة تعليمية',
            outcome: 'ناتج تعلم',
            sourceRef: 'مرجع محلي',
            now: now),
        'status': 'published',
      });
      parent = type;
    }
    return nodes;
  }

  CurriculumRestorePreview inspect(
    List<Map<String, dynamic>> current,
    List<Map<String, dynamic>> target, {
    List<Map<String, dynamic>> currentLinks = const [],
    List<Map<String, dynamic>> targetLinks = const [],
    List<Map<String, dynamic>> progress = const [],
    List<Map<String, dynamic>> reading = const [],
    List<Map<String, dynamic>> attachments = const [],
    List<Map<String, dynamic>> summaries = const [],
    List<Map<String, dynamic>> questions = const [],
    List<Map<String, dynamic>> attempts = const [],
  }) =>
      CurriculumRestoreGuard.preview(
        currentNodes: current,
        currentLinks: currentLinks,
        target: AcademyCurriculum.readBundle(
            AcademyCurriculum.exportBundle(target, targetLinks)),
        progress: progress,
        reading: reading,
        attachments: attachments,
        summaries: summaries,
        questions: questions,
        attempts: attempts,
      );

  test('مطابقة الإصدارات حتى لو اختلف ترتيب مفاتيح JSON', () {
    final original = chain();
    final reordered = original
        .map((r) => <String, dynamic>{
              'updatedAt': r['updatedAt'],
              ...r,
            })
        .toList();
    final preview = inspect(original, reordered);
    expect(preview.hasChanges, isFalse);
    expect(preview.canRestore, isTrue);
  });

  test('استعادة حذف مهارة لا مراجع لها تعرض الفرق وتبقى مسموحة', () {
    final original = chain();
    final preview = inspect(original, original.sublist(0, original.length - 1));
    expect(preview.removedIds, ['skill']);
    expect(preview.canRestore, isTrue);
    expect(original.length, 9); // preview is read-only.
  });

  test('منع حذف درس مع تقدم دراسة مرتبط به', () {
    final original = chain();
    // A lesson removal must also remove its child skill for a valid candidate.
    final target = original
        .where((n) => n['type'] != 'lesson' && n['type'] != 'skill')
        .toList();
    final preview = inspect(original, target, progress: [
      {'id': 'lesson', 'status': 2}
    ]);
    expect(preview.canRestore, isFalse);
    expect(preview.blockers.join(' '), contains('تقدم الدراسة'));
    expect(preview.removedIds, ['lesson', 'skill']);
  });

  test('منع حذف درس مع ملاحظات قراءة حتى إن لم يكتمل', () {
    final original = chain();
    final target = original.take(7).toList();
    final preview = inspect(original, target, reading: [
      {'id': 'lesson', 'notes': []}
    ]);
    expect(preview.canRestore, isFalse);
    expect(preview.blockers.join(' '), contains('القراءة والملاحظات'));
  });

  test('منع حذف محتوى مرتبط بملخصات حتى لو كانت مؤرشفة', () {
    final original = chain();
    final summary = KnowledgeStudio.create(
        id: 'note',
        title: 'اقتباس',
        markdown: 'المحتوى',
        now: now,
        sourceRef: 'academy:lesson@${now.toIso8601String()}#paragraph=1');
    summary['archived'] = true;
    final preview =
        inspect(original, original.take(7).toList(), summaries: [summary]);
    expect(preview.canRestore, isFalse);
    expect(preview.blockers.join(' '), contains('ملخصات'));
  });

  test('منع حذف مهارة مربوطة ببنك الأسئلة', () {
    final original = chain();
    final preview = inspect(original, original.take(8).toList(), questions: [
      {'skillId': 'skill'}
    ]);
    expect(preview.canRestore, isFalse);
    expect(preview.blockers.join(' '), contains('أسئلة'));
  });

  test('منع حذف مهارة عند وجود دليل مهارة في محاولة اختبار تاريخية', () {
    final original = chain();
    final preview = inspect(original, original.take(8).toList(), attempts: [
      {
        'questionEvidence': [
          {'skillId': 'skill', 'correct': true}
        ]
      }
    ]);
    expect(preview.canRestore, isFalse);
    expect(preview.blockers.join(' '), contains('محاولات الاختبارات'));
  });

  test('منع سحب نشر درس مرتبط بالدراسة دون تغيير معرّفه', () {
    final original = chain();
    final target = original.map((n) => {...n, 'status': 'draft'}).toList();
    final preview = inspect(original, target, progress: [
      {'id': 'lesson', 'status': 1}
    ]);
    expect(preview.canRestore, isFalse);
    expect(preview.blockers.join(' '), contains('إتاحة'));
  });

  test('السحب من أصل شجرة يمنع اختفاء تابع يحمل سجلًا', () {
    final original = chain();
    // Publishing descendants under a withdrawn parent is invalid, so the
    // valid withdrawal includes all descendants.
    final target = original.map((n) => {...n, 'status': 'draft'}).toList();
    final preview = inspect(original, target, questions: [
      {'skillId': 'skill'}
    ]);
    expect(preview.canRestore, isFalse);
  });

  test('تبديل نسخة درس مع بقاء النشر يطلق تحذيرًا لا يحذف البيانات', () {
    final original = chain();
    final target = original
        .map((n) => n['type'] == 'lesson'
            ? {
                ...n,
                'body': 'شرح جديد',
                'updatedAt': now.add(const Duration(days: 1)).toIso8601String(),
              }
            : n)
        .toList();
    final preview = inspect(original, target, reading: [
      {'id': 'lesson'}
    ]);
    expect(preview.canRestore, isTrue);
    expect(preview.warnings.join(' '), contains('ستتغير'));
    expect(preview.changedIds, ['lesson']);
  });

  test('تغييرات روابط المتطلبات تظهر في المعاينة', () {
    final original = chain();
    final preview = inspect(original, original, targetLinks: [
      {'id': 'req1', 'beforeId': 'lesson', 'afterId': 'skill'}
    ]);
    expect(preview.addedLinkIds, ['req1']);
    expect(preview.hasChanges, isTrue);
  });

  test('يرفض نسخة منهج غير سليمة قبل السماح بإجرائها', () {
    final original = chain();
    final broken = original.map((n) => Map<String, dynamic>.from(n)).toList();
    broken[1]['parentId'] = 'missing';
    expect(() => inspect(original, broken), throwsFormatException);
  });
}
