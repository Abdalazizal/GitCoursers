import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';

Map<String, dynamic> row(String id, String type) =>
    {'id': id, 'type': type, 'title': id};

Map<String, dynamic> link(String id, String before, String after) =>
    {'id': id, 'beforeId': before, 'afterId': after};

const cycleMessage = 'دورة اعتماد دائرية بين الدروس أو المهارات';

void main() {
  final nodes = [
    row('L1', 'lesson'),
    row('L2', 'lesson'),
    row('L3', 'lesson'),
    row('L4', 'lesson'),
    row('S1', 'skill'),
    row('U1', 'unit'),
  ];

  test('a self link and a link to an unknown node are refused by id', () {
    expect(AcademyCurriculum.validateLinks([link('k1', 'L1', 'L1')], nodes),
        ['رابط متطلبات غير صالح: k1']);
    expect(AcademyCurriculum.validateLinks([link('k2', 'L1', 'X')], nodes),
        ['رابط متطلبات غير صالح: k2']);
  });

  test('only lessons and skills take part in prerequisites; a unit is refused',
      () {
    expect(AcademyCurriculum.validateLinks([link('k1', 'U1', 'L2')], nodes),
        ['رابط متطلبات غير صالح: k1']);
    expect(AcademyCurriculum.validateLinks([link('k2', 'L1', 'U1')], nodes),
        ['رابط متطلبات غير صالح: k2']);
  });

  test('a skill can be a prerequisite of a lesson', () {
    expect(AcademyCurriculum.validateLinks([link('k1', 'S1', 'L2')], nodes),
        isEmpty);
  });

  test(
      'the same pair under another id is a duplicate; the reverse pair is a cycle',
      () {
    expect(
        AcademyCurriculum.validateLinks([
          link('k1', 'L1', 'L2'),
          link('k2', 'L1', 'L2'),
        ], nodes),
        ['متطلب مكرر: k2']);
    expect(
        AcademyCurriculum.validateLinks([
          link('k1', 'L1', 'L2'),
          link('k2', 'L2', 'L1'),
        ], nodes),
        [cycleMessage]);
  });

  test('a repeated or empty link id is refused once and its link is not kept',
      () {
    expect(
        AcademyCurriculum.validateLinks([
          link('k1', 'L1', 'L2'),
          link('k1', 'L3', 'L4'),
        ], nodes),
        ['معرّف رابط مكرر أو غير صالح']);
    expect(AcademyCurriculum.validateLinks([link('', 'L1', 'L2')], nodes),
        ['معرّف رابط مكرر أو غير صالح']);
  });

  test('a three step loop is a cycle; a chain is not', () {
    expect(
        AcademyCurriculum.validateLinks([
          link('k1', 'L1', 'L2'),
          link('k2', 'L2', 'L3'),
          link('k3', 'L3', 'L1'),
        ], nodes),
        [cycleMessage]);
    expect(
        AcademyCurriculum.validateLinks([
          link('k1', 'L1', 'L2'),
          link('k2', 'L2', 'L3'),
          link('k3', 'L3', 'L4'),
        ], nodes),
        isEmpty);
  });

  test('a diamond with a shared prerequisite is valid and not a cycle', () {
    expect(
        AcademyCurriculum.validateLinks([
          link('k1', 'L1', 'L2'),
          link('k2', 'L1', 'L3'),
          link('k3', 'L2', 'L4'),
          link('k4', 'L3', 'L4'),
        ], nodes),
        isEmpty);
  });

  test('more links than the limit are refused before any other check', () {
    final many = [
      for (var i = 0; i <= AcademyCurriculum.maxLinks; i++)
        link('k$i', 'L1', 'L2')
    ];
    expect(AcademyCurriculum.validateLinks(many, nodes),
        ['عدد روابط المتطلبات يتجاوز الحد']);
  });
}
