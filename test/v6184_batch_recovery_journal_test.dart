import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/storage/batch_recovery_journal.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

void main() {
  late Directory dir;
  late Box<String> box;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('shca_recovery');
    Hive.init(dir.path);
    box = await Hive.openBox<String>('recovery');
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('reopen after interrupted write rolls back physical keys', () async {
    await box.put('a', 'old');
    await BatchRecoveryJournal.begin(box, {'a': 'old', 'b': null});
    await box.put('a', 'new');
    await box.put('b', 'new');
    await box.flush();
    await box.close();
    box = await Hive.openBox<String>('recovery');
    expect(await BatchRecoveryJournal.recover(box), isTrue);
    expect(box.get('a'), 'old');
    expect(box.get('b'), isNull);
    expect(await BatchRecoveryJournal.recover(box), isFalse);
  });
  test('committed batch survives recovery', () async {
    await BatchRecoveryJournal.begin(box, {'a': null});
    await box.put('a', 'new');
    await BatchRecoveryJournal.commit(box);
    expect(await BatchRecoveryJournal.recover(box), isFalse);
    expect(box.get('a'), 'new');
  });
  test('corrupt journal fails without changing records', () async {
    await box.put('a', 'old');
    await box.put(BatchRecoveryJournal.key, '{"version":2}');
    await expectLater(BatchRecoveryJournal.recover(box), throwsFormatException);
    expect(box.get('a'), 'old');
  });
  test('ordinary storage writes refuse unresolved journal', () async {
    await BatchRecoveryJournal.begin(box, {'a': null});
    final store = LocalStore.fromBox(box);
    await expectLater(store.write('a', 'new'), throwsStateError);
    expect(store.read('a'), isNull);
    await BatchRecoveryJournal.recover(box);
    await store.write('a', 'new');
    expect(store.read('a'), 'new');
    await store.close();
  });
  test('journal never accepts itself as a recovery destination', () {
    expect(() => BatchRecoveryJournal.encode({BatchRecoveryJournal.key: null}),
        throwsFormatException);
  });
}
