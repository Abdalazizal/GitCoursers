import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/lesson_reading.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_revisions.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  List<Map<String, dynamic>> chain() {
    final nodes = <Map<String, dynamic>>[];
    String? parent;
    for (final type in AcademyCurriculum.types) {
      final n = AcademyCurriculum.create(
          id: type,
          type: type,
          title: type,
          parentId: parent,
          body: 'فقرة أولى\n\nفقرة ثانية',
          outcome: 'هدف',
          now: DateTime.utc(2026, 11, 15));
      n['status'] = 'published';
      nodes.add(n);
      parent = type;
    }
    return nodes;
  }

  test('published and ancestor withdrawn lessons cannot be opened', () {
    final n = chain();
    expect(LessonReading.lesson('lesson', n)['id'], 'lesson');
    n.first['status'] = 'draft';
    expect(() => LessonReading.lesson('lesson', n), throwsStateError);
    expect(() => LessonReading.lesson('missing', n), throwsStateError);
  });
  test(
      'checkpoint preserves notes and validates paragraph boundaries without awarding completion',
      () {
    final n = chain()[7];
    final old = {
      'notes': [
        {
          'id': 'n',
          'text': 'ملاحظة',
          'quote': 'فقرة',
          'paragraph': 0,
          'sourceVersion': n['updatedAt'],
          'createdAt': n['updatedAt']
        }
      ]
    };
    final row = LessonReading.checkpoint(n, 1, old);
    expect(row['paragraph'], 1);
    expect(row['notes'], old['notes']);
    expect(row.containsKey('status'), isFalse);
    expect(LessonReading.validate([row]), isEmpty);
    expect(() => LessonReading.checkpoint(n, 2, old), throwsFormatException);
  });
  test(
      'prerequisites include transitive unmet lessons and never invent skill mastery',
      () {
    final n = chain();
    n.add({...n[7], 'id': 'next'});
    final links = <Map<String, dynamic>>[
      {'id': '1', 'beforeId': 'lesson', 'afterId': 'next'},
      {'id': '2', 'beforeId': 'skill', 'afterId': 'lesson'}
    ];
    expect(LessonReading.incompletePrerequisites('next', n, links, []).toSet(),
        {'lesson', 'skill'});
    expect(
        LessonReading.incompletePrerequisites('next', n, links, [
          {'id': 'lesson', 'status': 2}
        ]),
        ['skill']);
  });
  test(
      'published edits rejected and approved edits return to draft preserving identity',
      () {
    final old = chain()[7];
    expect(() => CurriculumRevisions.edit(old, {...old, 'body': 'غير مراجع'}),
        throwsStateError);
    old['status'] = 'approved';
    final edited = CurriculumRevisions.edit(
        old, {...old, 'id': 'changed', 'body': 'جديد'});
    expect(edited['id'], 'lesson');
    expect(edited['status'], 'draft');
  });
  test(
      'version snapshot remains immutable after source changes and roundtrips links',
      () {
    final n = chain();
    final snapshot = CurriculumRevisions.snapshot(n, [], 'قبل التغيير');
    n[7]['body'] = 'new';
    final restored = CurriculumRevisions.restore(snapshot);
    expect(restored.nodes[7]['body'], 'فقرة أولى\n\nفقرة ثانية');
    expect(() => CurriculumRevisions.validate([snapshot]), returnsNormally);
  });
  test(
      'full backup preserves reading notes and curriculum versions, rejects invalid notes',
      () {
    final n = chain();
    final r = LessonReading.checkpoint(n[7], 0, null);
    final data = {
      LessonReading.key: [r],
      CurriculumRevisions.key: [CurriculumRevisions.snapshot(n, [], 'version')]
    };
    final result = WorkspaceBackupCodec.decode(
        WorkspaceBackupCodec.encode(data), data.keys);
    expect(result[LessonReading.key]!.single['paragraph'], 0);
    r['paragraph'] = -1;
    expect(
        () => WorkspaceBackupCodec.decode(
            WorkspaceBackupCodec.encode(data), data.keys),
        throwsFormatException);
  });
}
