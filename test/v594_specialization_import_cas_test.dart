import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_specialization_import_service.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_revisions.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

void main() {
  late Directory directory;
  late Box<String> box;
  late LocalStore store;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('shca_v594_import_');
    Hive.init(directory.path);
    box = await Hive.openBox<String>(
        'specialization_${DateTime.now().microsecondsSinceEpoch}');
    store = LocalStore.fromBox(box);
    await store.writeRecords(AcademyCurriculum.nodesKey, [
      AcademyCurriculum.create(id: 'field', type: 'field', title: 'العلوم'),
    ]);
    await store.writeRecords(AcademyCurriculum.linksKey, []);
  });
  tearDown(() async {
    await box.deleteFromDisk();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  final data = jsonEncode({
    'format': 'shca-specializations-v1',
    'specializations': [
      {'id': 'specialization', 'title': 'فيزياء', 'parentId': 'field'},
    ]
  });

  test('committed batch preserves an actual restorable revision', () async {
    final count = await AcademySpecializationImportService.commit(store, data,
        canEdit: true,
        expectedNodesRaw: store.read(AcademyCurriculum.nodesKey),
        expectedLinksRaw: store.read(AcademyCurriculum.linksKey),
        expectedRevisionsRaw: store.read(CurriculumRevisions.key));
    expect(count, 1);
    expect(
        store.readRecords(AcademyCurriculum.nodesKey).last['status'], 'draft');
    final revision = store.readRecords(CurriculumRevisions.key).single;
    final restored = CurriculumRevisions.restore(revision);
    expect(restored.nodes.length, 1);
    expect(restored.nodes.single['id'], 'field');
  });

  test('newer link changes block the import without writing any specialization',
      () async {
    final expectedNodes = store.read(AcademyCurriculum.nodesKey);
    final expectedLinks = store.read(AcademyCurriculum.linksKey);
    await store.write(
        AcademyCurriculum.linksKey, '[{"beforeId":"later","afterId":"later"}]');
    await expectLater(
        AcademySpecializationImportService.commit(store, data,
            canEdit: true,
            expectedNodesRaw: expectedNodes,
            expectedLinksRaw: expectedLinks,
            expectedRevisionsRaw: store.read(CurriculumRevisions.key)),
        throwsStateError);
    expect(store.readRecords(AcademyCurriculum.nodesKey).length, 1);
    expect(store.read(CurriculumRevisions.key), isNull);
  });
}
