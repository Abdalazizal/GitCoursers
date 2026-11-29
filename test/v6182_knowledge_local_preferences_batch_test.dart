import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';

void main() {
  late Directory dir;
  late LocalStore store;
  String? uid;
  setUp(() async {
    uid = 'a';
    dir = await Directory.systemTemp.createTemp('knowledge_sync');
    Hive.init(dir.path);
    final box = await Hive.openBox<String>(
        'prefs_${DateTime.now().microsecondsSinceEpoch}');
    store = LocalStore.fromBox(box, account: () => uid);
  });
  tearDown(() async {
    await store.close();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  Future<void> apply(
          {String account = 'a',
          String? expectedView,
          String? expectedCatalog,
          String? view = 'cards'}) =>
      store.writeKnowledgePreferences(
          uid: account,
          catalog: '[]',
          view: view,
          expectedCatalog: expectedCatalog,
          expectedView: expectedView);
  test('writes scoped catalog and view, notifies once', () async {
    var n = 0;
    store.revision.addListener(() => n++);
    await apply();
    expect(store.read(KnowledgeTemplates.key), '[]');
    expect(store.read(KnowledgeTemplates.viewKey), 'cards');
    expect(n, 1);
    await apply(expectedCatalog: '[]', expectedView: 'cards');
    expect(n, 1);
    uid = 'b';
    expect(store.read(KnowledgeTemplates.key), isNull);
    expect(store.read(KnowledgeTemplates.viewKey), isNull);
  });
  test('stale view blocks entire catalog write', () async {
    await store.write(KnowledgeTemplates.viewKey, 'changed');
    await expectLater(apply(), throwsStateError);
    expect(store.read(KnowledgeTemplates.key), isNull);
    expect(store.read(KnowledgeTemplates.viewKey), 'changed');
  });
  test('null selected view removes setting without touching other account',
      () async {
    await apply();
    uid = 'b';
    await store.write(KnowledgeTemplates.viewKey, 'b-value');
    uid = 'a';
    await apply(expectedCatalog: '[]', expectedView: 'cards', view: null);
    expect(store.read(KnowledgeTemplates.viewKey), isNull);
    uid = 'b';
    expect(store.read(KnowledgeTemplates.viewKey), 'b-value');
  });
  test('wrong account and account switch in queue reject writes', () async {
    await expectLater(apply(account: 'b'), throwsStateError);
    final pending = apply();
    uid = 'b';
    await expectLater(pending, throwsStateError);
    expect(store.read(KnowledgeTemplates.key), isNull);
    uid = 'a';
    expect(store.read(KnowledgeTemplates.key), isNull);
  });
}
