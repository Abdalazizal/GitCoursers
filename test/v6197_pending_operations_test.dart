import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/core/knowledge/share_pending_operations.dart';

void main() {
  late Directory dir;
  late LocalStore store;
  String? uid;
  final operation = List.filled(32, 'a').join(),
      other = List.filled(32, 'b').join();
  setUp(() async {
    uid = 'a';
    dir = await Directory.systemTemp.createTemp('shca_pending');
    Hive.init(dir.path);
    store = LocalStore.fromBox(await Hive.openBox<String>('pending'),
        account: () => uid);
  });
  tearDown(() async {
    await store.close();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('pending survives reopen, isolated by account', () async {
    await SharePendingOperations(store, 'a').begin('s', operation, () => true);
    await store.close();
    store = LocalStore.fromBox(await Hive.openBox<String>('pending'),
        account: () => uid);
    expect(SharePendingOperations(store, 'a').read('s'), operation);
    uid = 'b';
    expect(SharePendingOperations(store, 'b').list(), isEmpty);
    expect(() => SharePendingOperations(store, 'a').list(), throwsStateError);
  });
  test('cannot overwrite or clear mismatching marker', () async {
    final p = SharePendingOperations(store, 'a');
    await p.begin('s', operation, () => true);
    await expectLater(p.begin('s', other, () => true), throwsStateError);
    await expectLater(p.clear('s', other, () => true), throwsStateError);
    expect(p.read('s'), operation);
    await p.clear('s', operation, () => true);
    expect(p.list(), isEmpty);
  });
  test('stale guard refuses change', () async {
    final p = SharePendingOperations(store, 'a');
    await expectLater(p.begin('s', operation, () => false), throwsStateError);
    expect(p.list(), isEmpty);
  });
  test('malformed metadata is rejected', () {
    expect(() => SharePendingOperations.decode('{"a/b":"$operation"}'),
        throwsFormatException);
    expect(() => SharePendingOperations.decode('{"s":"bad"}'),
        throwsFormatException);
  });
}
