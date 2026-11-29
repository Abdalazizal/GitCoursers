import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_track.dart';

Map<String, dynamic> node(String id, String type, String title,
        {String? parentId,
        int minutes = 30,
        bool archived = false,
        String? level}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          title: title,
          parentId: parentId,
          durationMinutes: minutes,
          now: DateTime.utc(2026, 11, 1)),
      'archived': archived,
      if (level != null) 'level': level
    };

List<String> ids(List<Map<String, dynamic>> list) =>
    [for (final n in list) n['id'].toString()];

void main() {
  // T: L1 30 min beginner, L2 45 min advanced, L3 60 min intermediate but archived.
  // T2: a track with no lessons. T3: an archived track.
  final nodes = [
    {
      ...node('T', 'track', 'مسار الشبكات'),
      'translations': {'en': 'Networking track'}
    },
    node('U1', 'unit', 'وحدة', parentId: 'T'),
    node('L1', 'lesson', 'درس أ',
        parentId: 'U1', minutes: 30, level: 'beginner'),
    node('L2', 'lesson', 'درس ب',
        parentId: 'U1', minutes: 45, level: 'advanced'),
    node('L3', 'lesson', 'درس مؤرشف',
        parentId: 'U1', minutes: 60, archived: true, level: 'intermediate'),
    node('T2', 'track', 'مسار فارغ'),
    node('T3', 'track', 'مسار مؤرشف', archived: true),
  ];

  test('no filter returns every active track and nothing else', () {
    expect(ids(AcademyTrack.filter(nodes)), ['T', 'T2']);
  });

  test('level matches a track only through an active lesson of that level', () {
    expect(ids(AcademyTrack.filter(nodes, level: 'advanced')), ['T']);
    expect(ids(AcademyTrack.filter(nodes, level: 'beginner')), ['T']);
    // L3 is archived, so intermediate matches nothing.
    expect(ids(AcademyTrack.filter(nodes, level: 'intermediate')), isEmpty);
  });

  test(
      'duration band uses the same bands as lessons and ignores archived lessons',
      () {
    // L1 30 min and L2 45 min both sit in medium (16 to 45).
    expect(ids(AcademyTrack.filter(nodes, band: 'medium')), ['T']);
    expect(ids(AcademyTrack.filter(nodes, band: 'short')), isEmpty);
    // The only long lesson is archived.
    expect(ids(AcademyTrack.filter(nodes, band: 'long')), isEmpty);
  });

  test('language matches a translated title; Arabic always matches', () {
    expect(ids(AcademyTrack.filter(nodes, language: 'en')), ['T']);
    expect(ids(AcademyTrack.filter(nodes, language: 'ar')), ['T', 'T2']);
  });

  test('filters combine with AND', () {
    expect(
        ids(AcademyTrack.filter(nodes,
            level: 'beginner', band: 'medium', language: 'en')),
        ['T']);
    expect(ids(AcademyTrack.filter(nodes, level: 'beginner', band: 'short')),
        isEmpty);
    expect(
        ids(AcademyTrack.filter(nodes,
            level: 'advanced', language: 'en', band: 'medium')),
        ['T']);
  });

  test('an unknown level, band or language matches no track', () {
    expect(AcademyTrack.filter(nodes, level: 'expert'), isEmpty);
    expect(AcademyTrack.filter(nodes, band: 'tiny'), isEmpty);
    expect(AcademyTrack.filter(nodes, language: 'fr'), isEmpty);
  });

  test('a track without lessons never matches a level or band filter', () {
    expect(ids(AcademyTrack.filter(nodes, level: 'beginner', band: 'medium')),
        ['T']);
    expect(AcademyTrack.filter([nodes[5]], band: 'medium'), isEmpty);
  });
}
