// Acceptance tests for portfolio systems section_03_item_03 (PDF reader),
// section_03_item_04 (interactive presentations) and section_03_item_08
// (offline learning).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/offline_study_packs.dart';
import 'package:smart_horizons_academy/core/academy/presentation_activities.dart';
import 'package:smart_horizons_academy/core/assessments/objective_quiz.dart';
import 'package:smart_horizons_academy/core/content/book_file_importer.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/academy/lesson_presentation_screen.dart';
import 'package:smart_horizons_academy/features/academy/offline_study_screen.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../support/widget_hive.dart';

final at = DateTime.utc(2026, 12, 8, 9);

/// A published chain field → … → lesson, plus one published skill under the
/// lesson. The lesson has three paragraphs, so three slides.
List<Map<String, dynamic>> curriculum() {
  final nodes = <Map<String, dynamic>>[];
  String? parent;
  for (final type in AcademyCurriculum.types.take(8)) {
    final n = AcademyCurriculum.create(
        id: type,
        type: type,
        title: type == 'lesson' ? 'درس العنونة' : type,
        parentId: parent,
        body: 'الشريحة الأولى\n\nالشريحة الثانية\n\nالشريحة الثالثة',
        outcome: 'هدف الدرس',
        sourceRef: 'مرجع',
        now: at);
    n['status'] = 'published';
    nodes.add(n);
    parent = type;
  }
  final skill = AcademyCurriculum.create(
      id: 'skill1',
      type: 'skill',
      title: 'تقسيم الشبكات',
      parentId: 'lesson',
      outcome: 'يقسم شبكة /24',
      now: at);
  skill['status'] = 'published';
  nodes.add(skill);
  return nodes;
}

const links = <Map<String, dynamic>>[
  {'id': 'l1', 'beforeId': 'lesson', 'afterId': 'skill1'}
];

Map<String, dynamic> question(String id,
        {String skillId = 'skill1', String status = 'published'}) =>
    {
      'id': id,
      'prompt': 'كم مضيفًا في شبكة /26؟ ($id)',
      'subject': 'شبكات',
      'skillId': skillId,
      'options': ['62', '64', '30', '126'],
      'correctIndex': 0,
      'explanation': 'ستة بتات للمضيفين تعطي 64 عنوانًا ناقص عنوانين.',
      'status': status,
      'archived': false,
      'updatedAt': '2026-11-01T00:00:00.000Z',
    };

Uint8List pdfWithText() {
  final doc = PdfDocument();
  doc.pages.add().graphics.drawString(
      'Subnetting lesson', PdfStandardFont(PdfFontFamily.helvetica, 14));
  final bytes = Uint8List.fromList(doc.saveSync());
  doc.dispose();
  return bytes;
}

Uint8List pdfImageOnly() {
  const png =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
  final doc = PdfDocument();
  doc.pages.add().graphics.drawImage(
      PdfBitmap(base64Decode(png)), const Rect.fromLTWH(0, 0, 200, 200));
  final bytes = Uint8List.fromList(doc.saveSync());
  doc.dispose();
  return bytes;
}

void main() {
  group(
      'section_03_item_03 قارئ PDF: يميز PDF المصور عن النصي ولا يعد باستخراج غير موجود',
      () {
    test('a PDF with a text layer gives its text with honest warnings', () {
      final r = BookFileImporter.extract('lesson.pdf', pdfWithText());
      expect(r.text, contains('Subnetting lesson'));
      expect(r.warnings, isNotEmpty);
    });

    test('an image-only PDF is refused with the OCR explanation, no fake text',
        () {
      expect(
          () => BookFileImporter.extract('scan.pdf', pdfImageOnly()),
          throwsA(isA<FormatException>().having((e) => e.message, 'message',
              contains('الملفات المصورة تحتاج OCR'))));
    });
  });

  group(
      'section_03_item_04 العروض التفاعلية: تسجل نتيجة نشاط تفاعلي منفصلة عن مشاهدة الشريحة',
      () {
    final nodes = curriculum();
    final lesson = nodes.firstWhere((n) => n['id'] == 'lesson');

    test('activities come only from published questions of a linked skill', () {
      final map = PresentationActivities.forSlides(
          lessonId: 'lesson',
          slideCount: 3,
          nodes: nodes,
          links: links,
          bank: [
            question('q2'),
            question('q1'),
            question('draft', status: 'draft'),
            question('other', skillId: 'unlinked'),
          ]);
      expect(map.keys, [0, 1]);
      expect(map[0]!['id'], 'q1');
      expect(map[1]!['id'], 'q2');
    });

    test('viewing and answering are separate; the first answer is the result',
        () {
      var record = PresentationActivities.recordFor(const [], lesson, 3);
      record = PresentationActivities.markViewed(record, 0, at: at);
      record = PresentationActivities.markViewed(record, 1, at: at);
      expect(record['results'], isEmpty,
          reason: 'viewing a slide records no activity result');
      record = PresentationActivities.answer(record,
          slide: 0, question: question('q1'), chosen: 1, at: at);
      expect(record['viewed'], [0, 1]);
      expect(
          PresentationActivities.resultFor(record, 'q1')!['correct'], isFalse);
      expect(
          () => PresentationActivities.answer(record,
              slide: 0, question: question('q1'), chosen: 0, at: at),
          throwsStateError);
      final sum = PresentationActivities.summary(record, activityCount: 2);
      expect(sum.viewing, 'المشاهدة: 2 من 3 شريحة');
      expect(sum.activities, 'الأنشطة: أُجيب عن 1 من 2، الصحيح منها 0');
    });

    test('a new lesson version starts a new record and keeps the old one', () {
      var records = PresentationActivities.save(
          const [],
          PresentationActivities.markViewed(
              PresentationActivities.recordFor(const [], lesson, 3), 2,
              at: at));
      final revised = {...lesson, 'updatedAt': '2026-12-09T00:00:00.000Z'};
      final fresh = PresentationActivities.recordFor(records, revised, 3);
      expect(fresh['viewed'], isEmpty);
      records = PresentationActivities.save(records, fresh);
      expect(records, hasLength(2));
    });

    late Directory dir;
    WidgetHive.register();
    setUp(() => dir = WidgetHive.tempDir('presentation_acceptance_'));

    testWidgets(
        'on screen: answering a slide activity is stored apart from viewing, and lesson progress is untouched',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        final box = await Hive.openBox<String>(
            'pres_${DateTime.now().microsecondsSinceEpoch}');
        final store = LocalStore.fromBox(box);
        await store.writeRecords(AcademyCurriculum.nodesKey, nodes);
        await store.writeRecords(AcademyCurriculum.linksKey, links);
        await store.writeRecords(ObjectiveQuiz.questionsKey, [question('q1')]);
        return store;
      }))!;
      await tester.pumpWidget(
          MaterialApp(home: LessonPresentationScreen(store: store)));
      await settleStorage(tester);

      expect(find.text('نشاط هذه الشريحة'), findsOneWidget);
      var rows = store.readRecords(PresentationActivities.key);
      expect(rows.single['viewed'], [0]);
      expect(rows.single['results'], isEmpty);

      await tester.tap(find.text('تحقق من الإجابة'));
      await tester.pumpAndSettle();
      expect(find.text('اختر إجابة قبل التحقق.'), findsOneWidget);
      await tester.tap(find.text('62'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تحقق من الإجابة'));
      await settleStorage(tester);

      rows = store.readRecords(PresentationActivities.key);
      expect((rows.single['results'] as List).single['correct'], isTrue);
      expect(find.textContaining('إجابتك صحيحة'), findsOneWidget);
      expect(find.textContaining('الصحيح منها 1'), findsOneWidget);

      await tester.tap(find.text('التالي'));
      await settleStorage(tester);
      rows = store.readRecords(PresentationActivities.key);
      expect(rows.single['viewed'], [0, 1]);
      expect((rows.single['results'] as List), hasLength(1));
      expect(find.text('نشاط هذه الشريحة'), findsNothing,
          reason: 'only one activity exists, on the first slide');
      expect(store.readRecords(LessonProgress.key), isEmpty);
      expect(store.readRecords(ObjectiveQuiz.attemptsKey), isEmpty,
          reason: 'a slide activity is not an objective attempt');
    });
  });

  group(
      'section_03_item_08 التعلم دون اتصال: يظهر ما هو متاح دون إنترنت وما يحتاج اتصالاً',
      () {
    late Directory dir;
    WidgetHive.register();
    setUp(() => dir = WidgetHive.tempDir('offline_acceptance_'));

    testWidgets(
        'the offline screen lists what works offline and what needs a connection',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = (await tester.runAsync(() async {
        Hive.init(dir.path);
        final box = await Hive.openBox<String>(
            'offline_${DateTime.now().microsecondsSinceEpoch}');
        return LocalStore.fromBox(box);
      }))!;
      await tester
          .pumpWidget(MaterialApp(home: OfflineStudyScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('يعمل دون اتصال'), findsOneWidget);
      expect(find.text('يحتاج اتصالًا بالإنترنت'), findsOneWidget);
      for (final line in [
        ...OfflineStudyPacks.worksOffline,
        ...OfflineStudyPacks.needsConnection,
      ]) {
        expect(find.text(line), findsOneWidget);
      }
      // Each line is marked by an icon, never by a text glyph the bundled
      // Arabic font may lack.
      expect(find.byIcon(Icons.check_circle_outline),
          findsAtLeastNWidgets(OfflineStudyPacks.worksOffline.length));
      expect(find.byIcon(Icons.cloud_off_outlined),
          findsNWidgets(OfflineStudyPacks.needsConnection.length));
      expect(find.textContaining('⨯'), findsNothing);
    });

    test('the export says how many attachments a pack leaves out', () {
      final lesson = curriculum().firstWhere((n) => n['id'] == 'lesson');
      final rows = [
        {'lessonId': 'lesson', 'archived': false, 'license': 'owned'},
        {'lessonId': 'lesson', 'archived': false, 'license': 'unknown'},
        {
          'lessonId': 'lesson',
          'archived': false,
          'license': 'owned',
          'allowDownload': false
        },
        {'lessonId': 'lesson', 'archived': true, 'license': 'unknown'},
      ];
      expect(lesson['id'], 'lesson');
      expect(OfflineStudyPacks.excludedAttachments({'lesson'}, rows), 2);
    });
  });
}
