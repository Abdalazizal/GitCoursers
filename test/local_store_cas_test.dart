import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

/// Real Hive-backed checks for LocalStore.writeRecordsBatch compare-and-set.
/// Uses a temporary directory and a unique box name per test.
void main() {
  late Directory dir;
  late Box<String> box;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hive_cas_');
    Hive.init(dir.path);
    box = await Hive.openBox<String>(
        'cas_${DateTime.now().microsecondsSinceEpoch}');
    store = LocalStore.fromBox(box);
  });

  tearDown(() async {
    await box.deleteFromDisk();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('batch writes every key when expected raw values still match', () async {
    await store.write('a', '[]');
    await store.writeRecordsBatch(
      {
        'a': [
          {'id': '1'}
        ],
        'b': [
          {'id': '2'}
        ]
      },
      expectedRaw: {'a': '[]', 'b': null},
    );
    expect(store.readRecords('a').single['id'], '1');
    expect(store.readRecords('b').single['id'], '2');
  });

  test('stale expected value rejects the whole batch with no partial write',
      () async {
    await store.write('a', '[]');
    await expectLater(
      store.writeRecordsBatch(
        {
          'a': [
            {'id': '1'}
          ],
          'b': [
            {'id': '2'}
          ]
        },
        expectedRaw: {'a': 'OLD', 'b': null},
      ),
      throwsStateError,
    );
    expect(store.read('a'), '[]');
    expect(store.read('b'), isNull);
  });

  test('a key that appeared after the snapshot counts as a conflict', () async {
    // Snapshot says key is absent (null), but another view wrote it since.
    await store.write('b', '[]');
    await expectLater(
      store.writeRecordsBatch(
        {
          'a': [
            {'id': '1'}
          ]
        },
        expectedRaw: {'b': null},
      ),
      throwsStateError,
    );
    expect(store.read('a'), isNull);
  });

  test('one batch notifies listeners exactly once', () async {
    var notifications = 0;
    store.revision.addListener(() => notifications++);
    await store.writeRecordsBatch({'a': [], 'b': []});
    expect(notifications, 1);
  });

  test('empty batch is a no-op and does not notify', () async {
    var notifications = 0;
    store.revision.addListener(() => notifications++);
    await store.writeRecordsBatch({});
    expect(notifications, 0);
  });
  test('configuration write detects stale raw snapshot without overwriting',
      () async {
    await store.write('config', '{"schema":[]}');
    await expectLater(
        store.writeIfUnchanged('config', '{"schema":[1]}', expectedRaw: null),
        throwsStateError);
    expect(store.read('config'), '{"schema":[]}');
    await store.writeIfUnchanged('config', '{"schema":[1]}',
        expectedRaw: '{"schema":[]}');
    expect(store.read('config'), '{"schema":[1]}');
  });
  test('configuration compare-and-set also guards related curriculum changes',
      () async {
    await store.write('nodes', '[{"id":"a"}]');
    await expectLater(
        store.writeIfUnchanged('config', '{}',
            expectedRaw: null, additionalExpected: {'nodes': null}),
        throwsStateError);
    expect(store.read('config'), isNull);
  });
}
