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

void main() {
  // Same fixture as academy_track_filter_test.dart, expected values worked out by hand:
  // T has L1 (30 min, beginner) and L2 (45 min, advanced) active, and L3 (60 min, intermediate) archived.
  // T2 is an empty active track, and T3 is an archived track.
  final nodes = [
    node('T', 'track', 'مسار الشبكات'),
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

  test('no filter gives every active track id', () {
    expect(AcademyTrack.matchingIds(nodes), {'T', 'T2'});
  });

  test('level filter gives only tracks with an active lesson of that level',
      () {
    expect(AcademyTrack.matchingIds(nodes, level: 'beginner'), {'T'});
    expect(AcademyTrack.matchingIds(nodes, level: 'intermediate'), isEmpty);
  });

  test('band filter uses active lessons only', () {
    expect(AcademyTrack.matchingIds(nodes, band: 'medium'), {'T'});
    expect(AcademyTrack.matchingIds(nodes, band: 'short'), isEmpty);
    expect(AcademyTrack.matchingIds(nodes, band: 'long'), isEmpty);
  });

  test('level and band together must both match', () {
    expect(AcademyTrack.matchingIds(nodes, level: 'beginner', band: 'medium'),
        {'T'});
    expect(AcademyTrack.matchingIds(nodes, level: 'beginner', band: 'long'),
        isEmpty);
  });

  test('an unknown level or band gives no ids', () {
    expect(AcademyTrack.matchingIds(nodes, level: 'expert'), isEmpty);
    expect(AcademyTrack.matchingIds(nodes, band: 'tiny'), isEmpty);
  });
}
