import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';

void main() {
  final at = DateTime.utc(2026, 11, 15);
  Map<String, dynamic> entry(String id, String type, String? parent) =>
      AcademyCurriculum.create(
          id: id,
          type: type,
          title: id,
          parentId: parent,
          body: type == 'lesson' ? 'محتوى صحيح' : '',
          outcome: 'مخرج علمي',
          now: at);
  test('يسمح بدرس داخل وحدة مباشرة دون أسبوع ويلتزم بمعرفات المنهج القديمة',
      () {
    final types = ['field', 'discipline', 'track', 'program', 'course', 'unit'];
    final items = <Map<String, dynamic>>[];
    for (var i = 0; i < types.length; i++) {
      items.add(entry('id$i', types[i], i == 0 ? null : 'id${i - 1}'));
    }
    items.add(entry('direct', 'lesson', 'id5'));
    items.add(entry('week', 'week', 'id5'));
    items.add(entry('scheduled', 'lesson', 'week'));
    expect(AcademyCurriculum.validateNodes(items), isEmpty);
    expect(
        items.where((e) => e['id'] == 'scheduled').single['parentId'], 'week');
  });
  test('لا يسمح بالتبعية العشوائية أو بنشر درس قبل نشر الأصل', () {
    final types = ['field', 'discipline', 'track', 'program', 'course', 'unit'];
    final items = <Map<String, dynamic>>[];
    for (var i = 0; i < types.length; i++) {
      items.add(entry('a$i', types[i], i == 0 ? null : 'a${i - 1}'));
    }
    expect(
        AcademyCurriculum.validateNodes(
            [...items, entry('invalid', 'lesson', 'a0')]),
        isNotEmpty);
    expect(
        AcademyCurriculum.validateNodes([
          ...items,
          {...entry('child', 'lesson', 'a5'), 'status': 'published'}
        ]),
        isNotEmpty);
  });
}
