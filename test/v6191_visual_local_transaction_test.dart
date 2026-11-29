import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

void main() {
  late Directory dir;
  late LocalStore store;
  String? uid;
  setUp(() async {
    uid = 'a';
    dir = await Directory.systemTemp.createTemp('visual-profile');
    Hive.init(dir.path);
    store = LocalStore.fromBox(await Hive.openBox<String>('visual'),
        account: () => uid);
  });
  tearDown(() async {
    await store.close();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  Future<void> apply(
          {String account = 'a',
          String? expectedMode,
          String? expectedOptions}) =>
      store.writeInstitutionVisualProfile(
          uid: account,
          mode: 'snow',
          options: 'options',
          expectedMode: expectedMode,
          expectedOptions: expectedOptions);
  test('visual settings save together and notify once', () async {
    var n = 0;
    store.revision.addListener(() => n++);
    await apply();
    expect(store.read('institution_visual_mode_v1'), 'snow');
    expect(store.read('institution_visual_options_v1'), 'options');
    expect(n, 1);
  });
  test('stale profile does not overwrite newer device options', () async {
    await store.write('institution_visual_options_v1', 'new');
    await expectLater(apply(), throwsStateError);
    expect(store.read('institution_visual_mode_v1'), isNull);
    expect(store.read('institution_visual_options_v1'), 'new');
  });
  test('wrong account cannot apply cloud profile', () async {
    await expectLater(apply(account: 'b'), throwsStateError);
    expect(store.read('institution_visual_mode_v1'), isNull);
  });
  test('obsolete sync attempt is rejected by serialized write', () async {
    var valid = true;
    final p = store.writeAccountValue('knowledge_documents_autosync_v1', 'true',
        uid: 'a', expectedRaw: null, stillValid: () => valid);
    valid = false;
    await expectLater(p, throwsStateError);
    expect(store.read('knowledge_documents_autosync_v1'), isNull);
  });
}
