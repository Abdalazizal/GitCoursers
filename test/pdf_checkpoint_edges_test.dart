import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_resume.dart';

final stamp = DateTime.utc(2026, 11, 15, 12);

List<Map<String, dynamic>> pdf(
        {String id = 'f',
        String title = 'ملف',
        int position = 1,
        int total = 9}) =>
    HomeResume.upsert([],
        kind: 'pdf',
        contentId: id,
        title: title,
        position: position,
        total: total,
        now: stamp);

void main() {
  test('the first page and the last page are both valid checkpoints', () {
    expect(pdf(position: 0).single['position'], 0);
    expect(pdf(position: 9, total: 9).single['position'], 9);
  });

  test('a page count below 1 or a position outside the document is refused',
      () {
    expect(() => pdf(position: 0, total: 0), throwsFormatException);
    expect(() => pdf(position: -1, total: 5), throwsFormatException);
    expect(() => pdf(position: 6, total: 5), throwsFormatException);
  });

  test('a document of 10,000,000 pages is the upper bound', () {
    expect(pdf(position: 0, total: 10000000).single['total'], 10000000);
    expect(() => pdf(position: 0, total: 10000001), throwsFormatException);
  });

  test('an unknown kind or a blank content id is refused', () {
    expect(
        () => HomeResume.upsert([],
            kind: 'video',
            contentId: 'f',
            title: 'ملف',
            position: 1,
            total: 2,
            now: stamp),
        throwsFormatException);
    expect(
        () => HomeResume.upsert([],
            kind: 'pdf',
            contentId: '  ',
            title: 'ملف',
            position: 1,
            total: 2,
            now: stamp),
        throwsFormatException);
  });

  test(
      'a title of 160 characters is kept; 161 is refused; a blank title is refused',
      () {
    expect(pdf(title: 'ع' * 160).single['title'], 'ع' * 160);
    expect(() => pdf(title: 'ع' * 161), throwsFormatException);
    expect(() => pdf(title: '   '), throwsFormatException);
  });

  test('a row whose id does not match its kind and content id is reported', () {
    final row = {...pdf().single, 'id': 'pdf::other'};
    expect(HomeResume.validate([row]), ['مرجع محتوى غير صالح أو مكرر']);
  });

  test('an unreadable save time is reported by validation', () {
    final row = {...pdf().single, 'updatedAt': 'غير معروف'};
    expect(HomeResume.validate([row]), ['وقت حفظ المرجع غير صالح']);
  });

  test(
      'recent: newest first, an unreadable time sorts last, and the limit is respected',
      () {
    final rows = [
      {'id': 'a', 'updatedAt': '2026-11-15T09:00:00Z'},
      {'id': 'b', 'updatedAt': '2026-11-15T11:00:00Z'},
      {'id': 'c', 'updatedAt': 'غير معروف'},
      {'id': 'd', 'updatedAt': '2026-11-15T10:00:00Z'},
    ];
    expect(
        [for (final r in HomeResume.recent(rows, max: 2)) r['id']], ['b', 'd']);
    expect([for (final r in HomeResume.recent(rows)) r['id']],
        ['b', 'd', 'a', 'c']);
    expect(HomeResume.recent(rows, max: -1), isEmpty);
  });
}
