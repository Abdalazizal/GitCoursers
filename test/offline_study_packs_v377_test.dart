import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/lesson_attachments.dart';
import 'package:smart_horizons_academy/core/academy/offline_study_packs.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final at = DateTime.utc(2026, 11, 15, 11);
  late List<Map<String, dynamic>> nodes;
  late Map<String, dynamic> file;

  setUp(() {
    nodes = [
      AcademyCurriculum.create(
          id: 'field', type: 'field', title: 'المجال', now: at),
      AcademyCurriculum.create(
          id: 'discipline',
          type: 'discipline',
          title: 'التخصص',
          parentId: 'field',
          now: at),
      AcademyCurriculum.create(
          id: 'track',
          type: 'track',
          title: 'المسار',
          parentId: 'discipline',
          now: at),
      AcademyCurriculum.create(
          id: 'program',
          type: 'program',
          title: 'البرنامج',
          parentId: 'track',
          now: at),
      AcademyCurriculum.create(
          id: 'course',
          type: 'course',
          title: 'الدورة',
          parentId: 'program',
          now: at),
      AcademyCurriculum.create(
          id: 'unit',
          type: 'unit',
          title: 'الوحدة',
          parentId: 'course',
          now: at),
      AcademyCurriculum.create(
          id: 'lesson',
          type: 'lesson',
          title: 'درس موثق',
          parentId: 'unit',
          body: 'نص مفيد ومكتمل',
          outcome: 'هدف معرفي',
          sourceRef: 'رخصة ومصدر معتمدان من المؤلف',
          now: at),
    ];
    nodes = [
      for (final row in nodes) {...row, 'status': 'published'}
    ];
    // A pack carries only attachments a learner may export, which needs a
    // declared licence (section_03_item_05); this file is the author's own.
    file = LessonAttachments.create(
        id: 'attach-1',
        lesson: nodes.last,
        fileName: 'lesson.txt',
        data: Uint8List.fromList(utf8.encode('تعلم دون إنترنت')),
        now: at,
        license: 'owned');
  });

  Map<String, dynamic> makePack() => OfflineStudyPacks.create(
      id: 'pack-one',
      title: 'مختارات',
      lessonIds: {'lesson'},
      nodes: nodes,
      links: [],
      progress: [],
      attachments: [file],
      now: at);

  test('published local lesson and attachment survive a portable round-trip',
      () {
    final pack = makePack();
    final decoded = OfflineStudyPacks.decode(OfflineStudyPacks.encode(pack));
    expect((decoded['lessons'] as List).single['body'], 'نص مفيد ومكتمل');
    expect(decoded['title'], 'مختارات');
    expect((decoded['attachments'] as List).single['lessonId'], 'lesson');
    expect(
        OfflineStudyPacks.attachmentBytes(
            Map<String, dynamic>.from((decoded['attachments'] as List).single)),
        utf8.encode('تعلم دون إنترنت'));
    expect(decoded.containsKey('notes'), false);
    expect(decoded.containsKey('attempts'), false);
  });

  test('a published lesson beneath an unpublished parent is never exported',
      () {
    nodes[4] = {...nodes[4], 'status': 'approved'};
    expect(() => makePack(), throwsA(isA<FormatException>()));
  });

  test('rejects unpublished lessons and missing content provenance', () {
    nodes.last = {...nodes.last, 'status': 'approved'};
    expect(() => makePack(), throwsStateError);
    nodes.last = {...nodes.last, 'status': 'published', 'sourceRef': '  '};
    expect(() => makePack(), throwsStateError);
  });

  test('prevents bypassing skill prerequisites through portable export', () {
    final skill = AcademyCurriculum.create(
        id: 'skill',
        type: 'skill',
        title: 'المهارة المطلوبة',
        parentId: 'lesson',
        outcome: 'دليل',
        sourceRef: 'مرجع',
        now: at);
    final withSkill = [
      ...nodes,
      {...skill, 'status': 'published'}
    ];
    final links = <Map<String, dynamic>>[
      {'id': 'prerequisite', 'beforeId': 'skill', 'afterId': 'lesson'},
    ];
    expect(
        () => OfflineStudyPacks.create(
            id: 'pack',
            title: 'تجاوز',
            lessonIds: {'lesson'},
            nodes: withSkill,
            links: links,
            progress: [],
            attachments: [file],
            now: at),
        throwsStateError);
  });

  test('rejects altered attachment identity and data on imported packages', () {
    final pack = makePack();
    final badRef = {
      ...pack,
      'attachments': [
        (Map<String, dynamic>.from(file)..['lessonId'] = 'other')
      ],
    };
    expect(() => OfflineStudyPacks.decode(jsonEncode(badRef)),
        throwsFormatException);
    final badBytes = {
      ...pack,
      'attachments': [(Map<String, dynamic>.from(file)..['encoded'] = 'Zm9v')],
    };
    expect(() => OfflineStudyPacks.decode(jsonEncode(badBytes)),
        throwsFormatException);
  });

  test('import never overwrites existing package; archival keeps all bytes',
      () {
    final original = makePack();
    final one = OfflineStudyPacks.add([], original);
    expect(() => OfflineStudyPacks.add(one, original), throwsStateError);
    final archived = OfflineStudyPacks.setArchived(one, 'pack-one', true);
    expect(archived.single['archived'], true);
    expect(original['archived'], false);
    expect((archived.single['attachments'] as List).single['encoded'],
        file['encoded']);
    expect(
        OfflineStudyPacks.setArchived(archived, 'pack-one', false)
            .single['archived'],
        false);
  });

  test('explicit removal frees a local pack slot without touching old rows',
      () {
    final old = OfflineStudyPacks.add([], makePack());
    final archived = OfflineStudyPacks.setArchived(old, 'pack-one', true);
    final removed = OfflineStudyPacks.remove(archived, 'pack-one');
    expect(removed, isEmpty);
    expect(old.length, 1);
    expect(
        (old.single['attachments'] as List).single['encoded'], file['encoded']);
    expect(
        () => OfflineStudyPacks.remove(removed, 'pack-one'), throwsStateError);
  });

  test(
      'backup codec validates and restores offline library without touching curriculum',
      () {
    final pack = makePack();
    final collections = <String, List<Map<String, dynamic>>>{
      OfflineStudyPacks.key: [pack],
    };
    final backup = WorkspaceBackupCodec.encode(collections, exportedAt: at);
    final restored =
        WorkspaceBackupCodec.decode(backup, [OfflineStudyPacks.key]);
    expect(restored[OfflineStudyPacks.key]!.single['title'], 'مختارات');
    final tampered = <String, dynamic>{...pack, 'lessons': []};
    final badBackup = WorkspaceBackupCodec.encode({
      OfflineStudyPacks.key: [tampered]
    });
    expect(
        () => WorkspaceBackupCodec.decode(badBackup, [OfflineStudyPacks.key]),
        throwsFormatException);
  });

  test('does not import duplicated lesson identifiers or unsupported schema',
      () {
    final pack = makePack();
    final lesson = (pack['lessons'] as List).single;
    expect(
        () => OfflineStudyPacks.decode(jsonEncode({
              ...pack,
              'lessons': [lesson, lesson],
            })),
        throwsFormatException);
    expect(
        () => OfflineStudyPacks.decode(jsonEncode({
              ...pack,
              'schemaVersion': 8,
            })),
        throwsFormatException);
  });
}
