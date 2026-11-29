import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/core/knowledge/sync_run_monitor.dart';

void main() {
  late Directory dir;
  late LocalStore store;
  String? uid;
  const key = 'knowledge_document_sync_history_v1';
  final e =
      SyncRunEvent(at: DateTime.utc(2026), status: 'success', revision: 1);
  setUp(() async {
    uid = 'a';
    dir = await Directory.systemTemp.createTemp('shca_sync_history');
    Hive.init(dir.path);
    store = LocalStore.fromBox(await Hive.openBox<String>('history'),
        account: () => uid);
  });
  tearDown(() async {
    await store.close();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('persisted history survives reopening and is isolated per account',
      () async {
    final m = SyncRunMonitor(store: store, storageKey: key);
    await m.recordDurable('a', e, stillValid: () => uid == 'a');
    expect(m.events('a'), hasLength(1));
    m.dispose();
    await store.close();
    store = LocalStore.fromBox(await Hive.openBox<String>('history'),
        account: () => uid);
    final n = SyncRunMonitor(store: store, storageKey: key);
    expect(n.events('a'), hasLength(1));
    uid = 'b';
    expect(n.events('a'), isEmpty);
    expect(n.events('b'), isEmpty);
    n.dispose();
  });
  test('clear is account scoped and stale guard cannot write', () async {
    final m = SyncRunMonitor(store: store, storageKey: key);
    await m.recordDurable('a', e, stillValid: () => true);
    uid = 'b';
    await m.recordDurable('b', e, stillValid: () => true);
    await m.clearDurable('b', stillValid: () => true);
    expect(m.events('b'), isEmpty);
    uid = 'a';
    expect(m.events('a'), hasLength(1));
    await m.recordDurable('a', e, stillValid: () => false);
    expect(m.events('a'), hasLength(1));
    m.dispose();
  });
}
