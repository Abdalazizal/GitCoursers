import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_resume.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final stamp = DateTime.utc(2026, 11, 15, 12);
  test('PDF checkpoints keep stable file identity and co-exist with books', () {
    final book = HomeResume.upsert([],
        kind: 'book',
        contentId: 'book-1',
        title: 'كتاب محلي',
        position: 3,
        total: 12,
        now: stamp);
    final first = HomeResume.upsert(book,
        kind: 'pdf',
        contentId: 'file-1',
        title: 'ملف PDF',
        position: 1,
        total: 9,
        now: stamp);
    final next = HomeResume.upsert(first,
        kind: 'pdf',
        contentId: 'file-1',
        title: 'ملف PDF',
        position: 8,
        total: 9,
        now: stamp.add(const Duration(minutes: 1)));
    expect(next, hasLength(2));
    expect(next.singleWhere((r) => r['id'] == 'book::book-1')['position'], 3);
    expect(next.singleWhere((r) => r['id'] == 'pdf::file-1')['position'], 8);
    expect(HomeResume.validate(next), isEmpty);
    expect(HomeResume.remove(next, 'pdf::file-1'), hasLength(1));
  });

  test('reject invalid PDF bookmark bounds and malformed restore', () {
    expect(
        () => HomeResume.upsert([],
            kind: 'pdf',
            contentId: 'file',
            title: 'ملف',
            position: 12,
            total: 11,
            now: stamp),
        throwsFormatException);
    expect(
        () => HomeResume.upsert([],
            kind: 'pdf',
            contentId: '',
            title: 'ملف',
            position: 1,
            total: 1,
            now: stamp),
        throwsFormatException);
    final valid = HomeResume.upsert([],
        kind: 'pdf',
        contentId: 'safe',
        title: 'ملف',
        position: 4,
        total: 7,
        now: stamp);
    final exported = WorkspaceBackupCodec.encode({HomeResume.key: valid});
    expect(
        WorkspaceBackupCodec.decode(exported, [HomeResume.key])[HomeResume.key]!
            .single['position'],
        4);
    final corrupted = [
      <String, dynamic>{...valid.single, 'total': 2}
    ];
    final input = WorkspaceBackupCodec.encode({HomeResume.key: corrupted});
    expect(() => WorkspaceBackupCodec.decode(input, [HomeResume.key]),
        throwsFormatException);
    expect(HomeResume.validate([...valid, ...valid]), isNotEmpty);
  });
}
