import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/core/knowledge/local_share_draft/vault.dart';
import 'package:smart_horizons_academy/core/knowledge/local_share_draft/cipher.dart';
import 'package:smart_horizons_academy/core/knowledge/local_share_draft/snapshot.dart';

void main() {
  late Directory dir;
  late LocalStore store;
  String? uid;
  const snapshot = LocalShareDraftSnapshot(
      baseRevision: 1,
      baseTitle: 'base',
      baseMarkdown: 'base',
      title: 'draft',
      markdown: 'secret',
      updatedAtMs: 1);
  setUp(() async {
    uid = 'a';
    dir = await Directory.systemTemp.createTemp('shca_local_draft');
    Hive.init(dir.path);
    store = LocalStore.fromBox(await Hive.openBox<String>('vault'),
        account: () => uid);
  });
  tearDown(() async {
    await store.close();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('encrypted metadata remains after reopen and is isolated', () async {
    final cipher =
        await LocalShareDraftCipher.derive('long-test-password', 'a', 's');
    final raw = await cipher.seal(snapshot);
    await LocalShareDraftVault(store, 'a').replace('s', null, raw, () => true);
    await store.close();
    store = LocalStore.fromBox(await Hive.openBox<String>('vault'),
        account: () => uid);
    final vault = LocalShareDraftVault(store, 'a');
    expect(vault.list(() => true)['s'], raw.length);
    expect(vault.read('s', () => true), raw);
    uid = 'b';
    expect(LocalShareDraftVault(store, 'b').list(() => true), isEmpty);
    expect(() => vault.list(() => true), throwsStateError);
  });
  test('compare and swap protects newer ciphertext from deletion', () async {
    final cipher =
            await LocalShareDraftCipher.derive('long-test-password', 'a', 's'),
        vault = LocalShareDraftVault(store, 'a');
    final first = await cipher.seal(snapshot),
        second = await cipher.seal(snapshot);
    await vault.replace('s', null, first, () => true);
    await vault.replace('s', first, second, () => true);
    await expectLater(
        vault.replace('s', first, null, () => true), throwsStateError);
    expect(vault.read('s', () => true), second);
    await vault.replace('s', second, null, () => true);
    expect(vault.list(() => true), isEmpty);
  });
  test('invalid lease cannot mutate vault', () async {
    await expectLater(
        LocalShareDraftVault(store, 'a').replace('s', null, null, () => false),
        throwsStateError);
  });
}
