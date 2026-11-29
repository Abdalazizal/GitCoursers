import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_resume.dart';

void main() {
  test('bookmark update keeps one unique reference and sorts recent first', () {
    final before = HomeResume.upsert([],
        kind: 'book',
        contentId: 'b1',
        title: 'كتاب',
        position: 10,
        total: 100,
        now: DateTime(2026, 11, 12));
    final lesson = HomeResume.upsert(before,
        kind: 'lesson',
        contentId: 'n2',
        title: 'درس',
        position: 1,
        total: 10,
        now: DateTime(2026, 11, 13));
    final after = HomeResume.upsert(lesson,
        kind: 'book',
        contentId: 'b1',
        title: 'كتاب',
        position: 40,
        total: 100,
        now: DateTime(2026, 11, 14));
    expect(after.length, 2);
    expect(HomeResume.recent(after).first['position'], 40);
    expect(before.single['position'], 10);
    expect(HomeResume.remove(after, 'book::b1').length, 1);
  });
  test('bookmarks reject invalid offsets and duplicate ids', () {
    expect(
        () => HomeResume.upsert([],
            kind: 'lecture',
            contentId: 'a',
            title: 'محاضرة',
            position: 12,
            total: 5,
            now: DateTime.now()),
        throwsFormatException);
    final one = HomeResume.upsert([],
        kind: 'book',
        contentId: 'a',
        title: 'كتاب',
        position: 0,
        total: 100,
        now: DateTime.now());
    expect(HomeResume.validate([...one, ...one]), isNotEmpty);
  });
}
