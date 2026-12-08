// Acceptance tests for portfolio system section_03_item_05 «مرفقات الدروس».
// Acceptance line: «لا يفتح الطالب مرفقاً محجوباً أو غير مرخص».
// The refusal is tested on the rules layer that every reader of the bytes
// goes through (screen preview, export and offline study packs), and on the
// screen itself for learner and editor.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/lesson_attachments.dart';
import 'package:smart_horizons_academy/core/academy/offline_study_packs.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/academy/lesson_attachments_hub_screen.dart';
import 'package:smart_horizons_academy/features/academy/lesson_attachments_screen.dart';

import '../support/widget_hive.dart';

final at = DateTime.utc(2026, 12, 8, 9);
final lesson = <String, dynamic>{
  'id': 'lesson',
  'type': 'lesson',
  'status': 'published',
  'archived': false,
  'updatedAt': at.toIso8601String(),
};
Uint8List text(String s) => Uint8List.fromList(utf8.encode(s));

Map<String, dynamic> file(
        {String id = 'a1',
        String license = 'owned',
        String note = '',
        bool allowDownload = true}) =>
    LessonAttachments.create(
        id: id,
        lesson: lesson,
        fileName: 'notes.txt',
        data: text('ملاحظات الدرس'),
        now: at,
        description: 'ملخص الوحدة',
        license: license,
        licenseNote: note,
        allowDownload: allowDownload);

Matcher refusedWith(String part) => throwsA(
    isA<StateError>().having((e) => e.message, 'message', contains(part)));

void main() {
  group(
      'section_03_item_05 مرفقات الدروس: لا يفتح الطالب مرفقاً محجوباً أو غير مرخص',
      () {
    test('an attachment without a declared licence is refused to learners', () {
      final unknown = file(license: 'unknown');
      expect(
          () => LessonAttachments.open(unknown,
              editor: false, action: LessonAttachments.preview),
          refusedWith('لم يُحدد ترخيص'));
      // Older records carry no licence field at all: same refusal.
      final legacy = Map<String, dynamic>.from(unknown)
        ..remove('license')
        ..remove('licenseNote')
        ..remove('description')
        ..remove('allowDownload')
        ..remove('blocked')
        ..remove('version');
      expect(LessonAttachments.validate([legacy]), isEmpty);
      expect(
          LessonAttachments.accessIssue(legacy,
              editor: false, action: LessonAttachments.preview),
          contains('لم يُحدد ترخيص'));
      // The editor may still preview it to review it.
      expect(
          LessonAttachments.open(unknown,
              editor: true, action: LessonAttachments.preview),
          text('ملاحظات الدرس'));
    });

    test('a blocked attachment is refused to learners and exported by no one',
        () {
      expect(() => LessonAttachments.block(file(), reason: '  '),
          throwsFormatException,
          reason: 'a block needs a written reason');
      final blocked = LessonAttachments.block(file(),
          reason: 'حقوق نشر قيد المراجعة', now: at);
      expect(
          () => LessonAttachments.open(blocked,
              editor: false, action: LessonAttachments.preview),
          refusedWith('حقوق نشر قيد المراجعة'));
      expect(
          () => LessonAttachments.open(blocked,
              editor: true, action: LessonAttachments.download),
          refusedWith('محجوب'));
      expect(
          LessonAttachments.open(blocked,
              editor: true, action: LessonAttachments.preview),
          isNotEmpty);
      final lifted = LessonAttachments.unblock(blocked, now: at);
      expect(
          LessonAttachments.open(lifted,
              editor: false, action: LessonAttachments.preview),
          text('ملاحظات الدرس'));
      expect((lifted['history'] as List).map((h) => h['action']),
          ['blocked', 'unblocked']);
      expect(lifted.containsKey('blockReason'), isFalse);
    });

    test('a blocked record without a reason is refused as data', () {
      final bad = {...file(), 'blocked': true};
      expect(LessonAttachments.validate([bad]), isNotEmpty);
      expect(
          LessonAttachments.validate([
            {...file(), 'license': 'stolen'}
          ]),
          isNotEmpty);
    });

    test('preview only: the learner can preview but not export', () {
      final previewOnly = file(allowDownload: false);
      expect(
          LessonAttachments.open(previewOnly,
              editor: false, action: LessonAttachments.preview),
          isNotEmpty);
      expect(
          () => LessonAttachments.open(previewOnly,
              editor: false, action: LessonAttachments.download),
          refusedWith('دون تصديره'));
    });

    test('archived attachments and replaced versions are refused to learners',
        () {
      final archived = LessonAttachments.setArchived(file(), true, now: at);
      expect(
          LessonAttachments.accessIssue(archived,
              editor: false, action: LessonAttachments.preview),
          contains('مؤرشف'));
    });

    test(
        'a description and licence are required data; permission needs its holder',
        () {
      expect(
          () => LessonAttachments.withDetails(file(),
              description: 'وصف',
              license: 'permission',
              allowDownload: true,
              now: at),
          throwsFormatException);
      final updated = LessonAttachments.withDetails(file(license: 'unknown'),
          description: 'ملخص مصور للوحدة',
          license: 'permission',
          licenseNote: 'إذن الناشر رقم 14',
          allowDownload: false,
          now: at);
      expect(updated['description'], 'ملخص مصور للوحدة');
      expect(
          LessonAttachments.accessIssue(updated,
              editor: false, action: LessonAttachments.preview),
          isNull);
      expect(
          () => LessonAttachments.withDetails(file(),
              description: List.filled(501, 'x').join(),
              license: 'owned',
              allowDownload: true),
          throwsFormatException);
    });

    test(
        'replacing a file keeps the previous version, its licence and any block',
        () {
      final first = LessonAttachments.block(file(), reason: 'قيد المراجعة');
      final r = LessonAttachments.replace(first,
          id: 'a2',
          lesson: lesson,
          fileName: 'notes_v2.txt',
          data: text('ملاحظات محدثة'),
          now: at.add(const Duration(days: 1)));
      expect(r.current['version'], 2);
      expect(r.current['previousId'], 'a1');
      expect(r.current['license'], 'owned');
      expect(r.current['description'], 'ملخص الوحدة');
      expect(LessonAttachments.isBlocked(r.current), isTrue,
          reason: 'a block is lifted only by a person');
      expect(r.archived['archived'], isTrue);
      expect(r.archived['supersededBy'], 'a2');
      expect(LessonAttachments.contents(r.archived), text('ملاحظات الدرس'));
      expect(
          LessonAttachments.accessIssue(r.archived,
              editor: false, action: LessonAttachments.preview),
          contains('نسخة سابقة'));
      expect(() => LessonAttachments.setArchived(r.archived, false),
          throwsStateError,
          reason: 'an old version is not restored beside its successor');
      expect(LessonAttachments.validate([r.archived, r.current]), isEmpty);
      expect(
          () => LessonAttachments.replace(r.archived,
              id: 'a3', lesson: lesson, fileName: 'x.txt', data: text('x')),
          throwsStateError);
    });

    test('the new fields survive a local backup round-trip', () {
      final row =
          LessonAttachments.block(file(allowDownload: false), reason: 'مراجعة');
      final decoded = WorkspaceBackupCodec.decode(
          WorkspaceBackupCodec.encode({
            LessonAttachments.key: [row]
          }, exportedAt: at),
          [LessonAttachments.key]);
      final back = decoded[LessonAttachments.key]!.single;
      expect(back['blockReason'], 'مراجعة');
      expect(back['allowDownload'], isFalse);
    });

    test(
        'offline study packs carry only attachments a learner may export, without the new fields',
        () {
      final nodes = <Map<String, dynamic>>[];
      String? parent;
      for (final type in AcademyCurriculum.types.take(8)) {
        final n = AcademyCurriculum.create(
            id: type,
            type: type,
            title: type,
            parentId: parent,
            body: 'نص الدرس',
            outcome: 'هدف',
            sourceRef: 'مرجع',
            now: at);
        n['status'] = 'published';
        nodes.add(n);
        parent = type;
      }
      final lessonNode = nodes.last;
      Map<String, dynamic> attach(String id,
              {String license = 'owned', bool allowDownload = true}) =>
          LessonAttachments.create(
              id: id,
              lesson: lessonNode,
              fileName: '$id.txt',
              data: text(id),
              now: at,
              license: license,
              allowDownload: allowDownload);
      final pack = OfflineStudyPacks.create(
          id: 'pack',
          title: 'حزمة',
          lessonIds: {'lesson'},
          nodes: nodes,
          links: const [],
          progress: const [],
          attachments: [
            attach('ok'),
            attach('unlicensed', license: 'unknown'),
            attach('preview_only', allowDownload: false),
            LessonAttachments.block(attach('blocked'), reason: 'حقوق'),
          ],
          now: at);
      final files = pack['attachments'] as List;
      expect(files.map((f) => f['id']), ['ok']);
      expect((files.single as Map).keys.toSet(),
          OfflineStudyPacks.packAttachmentKeys);
      expect(
          OfflineStudyPacks.decode(OfflineStudyPacks.encode(pack)), isNotNull);
    });
  });

  group('section_03_item_05 الواجهة: الطالب والمحرر', () {
    late Directory dir;
    WidgetHive.register();
    setUp(() => dir = WidgetHive.tempDir('attachments_acceptance_'));

    Future<LocalStore> openStore(
        WidgetTester tester, List<Map<String, dynamic>> attachments) async {
      await tester.binding.setSurfaceSize(const Size(900, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      return (await tester.runAsync(() async {
        Hive.init(dir.path);
        final box = await Hive.openBox<String>(
            'attach_acc_${DateTime.now().microsecondsSinceEpoch}');
        final store = LocalStore.fromBox(box);
        final nodes = <Map<String, dynamic>>[];
        String? parent;
        for (final type in AcademyCurriculum.types.take(8)) {
          final n = AcademyCurriculum.create(
              id: type,
              type: type,
              title: type == 'lesson' ? 'درس الشبكات' : type,
              parentId: parent,
              body: 'نص',
              outcome: 'هدف',
              now: at);
          n['status'] = 'published';
          nodes.add(n);
          parent = type;
        }
        await store.writeRecords(AcademyCurriculum.nodesKey, nodes);
        await store.writeRecords(LessonAttachments.key, attachments);
        return store;
      }))!;
    }

    testWidgets(
        'the portfolio entry lists each lesson with how many attachments learners can open',
        (tester) async {
      final store = await openStore(tester, [
        file(id: 'open'),
        file(id: 'unlicensed', license: 'unknown'),
        LessonAttachments.block(file(id: 'blocked'), reason: 'حقوق نشر'),
      ]);
      await tester.pumpWidget(MaterialApp(
          home: LessonAttachmentsHubScreen(store: store, canManage: true)));
      await tester.pumpAndSettle();
      expect(find.text('المرفقات: 3 · يفتحها الطلاب: 1'), findsOneWidget);

      await tester.tap(find.text('درس الشبكات'));
      await tester.pumpAndSettle();
      expect(find.byType(LessonAttachmentsScreen), findsOneWidget);
      expect(find.textContaining('يفتحها الطلاب: 1 من 3'), findsOneWidget);

      await tester.pumpWidget(MaterialApp(
          home: LessonAttachmentsHubScreen(store: store),
          key: const ValueKey('learner')));
      await tester.pumpAndSettle();
      expect(find.text('مرفقات يمكنك فتحها: 1'), findsOneWidget);
    });

    testWidgets(
        'a learner sees why a blocked or unlicensed file is closed and gets no open button for it',
        (tester) async {
      final store = await openStore(tester, [
        file(id: 'open'),
        file(id: 'unlicensed', license: 'unknown'),
        LessonAttachments.block(file(id: 'blocked'), reason: 'حقوق نشر'),
      ]);
      await tester.pumpWidget(MaterialApp(
          home: LessonAttachmentsScreen(store: store, lessonId: 'lesson')));
      await tester.pumpAndSettle();

      expect(find.byTooltip('معاينة المرفق'), findsOneWidget);
      expect(find.byTooltip('تصدير الملف'), findsOneWidget);
      expect(find.textContaining('لم يُحدد ترخيص هذا المرفق'), findsOneWidget);
      expect(find.textContaining('المرفق محجوب عن الطلاب: حقوق نشر'),
          findsOneWidget);
      expect(find.byTooltip('إجراءات المرفق'), findsNothing);
      expect(find.text('عرض المرفقات المؤرشفة والنسخ السابقة'), findsNothing);

      await tester.tap(find.byTooltip('معاينة المرفق'));
      await tester.pumpAndSettle();
      expect(find.text('ملاحظات الدرس'), findsOneWidget);
    });

    testWidgets(
        'an editor declares the licence and blocks a file; the records change accordingly',
        (tester) async {
      final store =
          await openStore(tester, [file(id: 'a1', license: 'unknown')]);
      await tester.pumpWidget(MaterialApp(
          home: LessonAttachmentsScreen(
              store: store, lessonId: 'lesson', canManage: true)));
      await tester.pumpAndSettle();
      expect(find.textContaining('يفتحها الطلاب: 0 من 1'), findsOneWidget);
      expect(find.textContaining('لا يراه الطلاب'), findsOneWidget);

      await tester.tap(find.byTooltip('إجراءات المرفق'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الوصف والترخيص'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('بإذن مكتوب من صاحب الحق').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ البيانات'));
      await tester.pumpAndSettle();
      expect(find.text('اذكر صاحب الإذن ومرجعه'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextField, 'المصدر أو صاحب الإذن ومرجعه'),
          'إذن الناشر رقم 14');
      await tester.tap(find.text('حفظ البيانات'));
      await settleStorage(tester);

      var row = store.readRecords(LessonAttachments.key).single;
      expect(row['license'], 'permission');
      expect(row['licenseNote'], 'إذن الناشر رقم 14');
      expect(find.textContaining('يفتحها الطلاب: 1 من 1'), findsOneWidget);

      await tester.tap(find.byTooltip('إجراءات المرفق'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حجب عن الطلاب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حجب'));
      await tester.pumpAndSettle();
      expect(find.text('اكتب سبب الحجب (حتى 300 حرف)'), findsOneWidget);
      await tester.enterText(
          find.widgetWithText(TextField, 'سبب الحجب *'), 'انتهى الإذن');
      await tester.tap(find.text('حجب'));
      await settleStorage(tester);

      row = store.readRecords(LessonAttachments.key).single;
      expect(row['blocked'], isTrue);
      expect(row['blockReason'], 'انتهى الإذن');
      expect(find.textContaining('يفتحها الطلاب: 0 من 1'), findsOneWidget);
      expect(find.byTooltip('تصدير الملف'), findsNothing,
          reason: 'a blocked file is not exported, even by an editor');
      expect(find.byTooltip('معاينة المرفق'), findsOneWidget);
    });
  });
}
