import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_overview.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_video_observation.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_learning_path.dart';

final fixtureDate = DateTime.utc(2026, 11, 22);
const sourceVersion = '2026-11-22T00:00:00.000Z';

Map<String, dynamic> node(String id, String type, String? parent,
        {String body = '', String outcome = ''}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          parentId: parent,
          title: id,
          body: body,
          outcome: outcome,
          now: fixtureDate),
      'status': 'published'
    };

List<Map<String, dynamic>> hierarchy() => [
      node('f', 'field', null),
      node('d', 'discipline', 'f'),
      node('t', 'track', 'd'),
      node('p', 'program', 't'),
      node('c', 'course', 'p'),
      node('u', 'unit', 'c'),
      node('w', 'week', 'u'),
      node('a', 'lesson', 'w', body: 'أول درس', outcome: 'أول مخرج'),
      node('b', 'lesson', 'w', body: 'الدرس الثاني', outcome: 'مخرج ثانٍ'),
    ];

LearningHallSnapshot summary({
  List<Map<String, dynamic>>? nodes,
  List<Map<String, dynamic>> links = const [],
  List<Map<String, dynamic>> progress = const [],
  List<Map<String, dynamic>> readings = const [],
  List<Map<String, dynamic>> videos = const [],
}) =>
    LearningHallOverview.build(
      nodes: nodes ?? hierarchy(),
      links: links,
      progress: progress,
      readings: readings,
      videoObservations: videos,
      audio: const [],
      attachments: const [],
      offlinePacks: const [],
    );

void main() {
  group('V6.61 learning hall governance', () {
    test('published lessons only, no fabricated completion', () {
      final data = summary();
      expect(data.lessons.length, 2);
      expect(data.ready, 2);
      expect(data.studied, 0);
      expect(data.blocked, 0);
    });
    test('draft lesson not shown in learner hall', () {
      final nodes = hierarchy();
      nodes.last['status'] = 'draft';
      final data = summary(nodes: nodes);
      expect(data.lessons.map((e) => e.id), contains('a'));
      expect(data.lessons.map((e) => e.id), isNot(contains('b')));
    });
    test('unmet prerequisite is blocked, not silently opened', () {
      final data = summary(links: [
        {'id': 'link_1', 'beforeId': 'a', 'afterId': 'b'},
      ]);
      expect(data.blocked, 1);
      expect(data.lessons.firstWhere((e) => e.id == 'b').status,
          CurriculumLearningPath.blocked);
    });
    test('locally studied prerequisite unlocks only local itinerary', () {
      final data = summary(links: [
        {'id': 'link_1', 'beforeId': 'a', 'afterId': 'b'}
      ], progress: [
        {
          'id': 'a',
          'status': 2,
          'updatedAt': sourceVersion,
          'completedAt': sourceVersion
        }
      ]);
      expect(data.blocked, 0);
      expect(data.studied, 1);
      expect(data.ready, 1);
    });
    test('search and filter never count hidden results', () {
      final data = summary();
      expect(LearningHallOverview.filter(data, query: 'a').length, 1);
      expect(LearningHallOverview.filter(data, status: 'blocked'), isEmpty);
      expect(() => LearningHallOverview.filter(data, status: 'fake'),
          throwsFormatException);
    });
    test('corrupted note history fails closed', () {
      expect(
          () => summary(readings: [
                {'id': 'a', 'paragraph': -1, 'notes': []},
              ]),
          throwsFormatException);
    });
  });
  group('V6.61 observed video playback', () {
    final now = DateTime.utc(2026, 11, 22);
    final url = 'https://example.edu/video.mp4?signature=private-token';
    test('identity never includes signed URL token', () {
      final row = LearningHallVideoObservation.initial(
          lessonId: 'a',
          title: 'درس فيديو',
          url: url,
          sourceVersion: sourceVersion,
          now: now);
      expect(row.toString(), isNot(contains('private-token')));
      expect(row['id'], startsWith('lesson_video_'));
      expect(LearningHallVideoObservation.validate([row]), isEmpty);
    });
    test('HTTPS only and credential-bearing URLs refused', () {
      expect(
          () =>
              LearningHallVideoObservation.fingerprint('http://example.org/x'),
          throwsFormatException);
      expect(
          () =>
              LearningHallVideoObservation.fingerprint('https://me:pw@host/x'),
          throwsFormatException);
    });
    test('seek and pause do not accrue viewing time', () {
      expect(
          LearningHallVideoObservation.observation(
              beforeMs: 1000,
              afterMs: 500000,
              elapsedMs: 4000,
              speed: 1,
              continuous: true),
          0);
      expect(
          LearningHallVideoObservation.observation(
              beforeMs: 1000,
              afterMs: 5000,
              elapsedMs: 4000,
              speed: 1,
              continuous: false),
          0);
    });
    test('playing interval is bounded by actual elapsed wall time', () {
      expect(
          LearningHallVideoObservation.observation(
              beforeMs: 1000,
              afterMs: 5000,
              elapsedMs: 4000,
              speed: 1,
              continuous: true),
          4000);
    });
    test('checkpoint is idempotent with zero observed time', () {
      final row = LearningHallVideoObservation.initial(
          lessonId: 'a',
          title: 'درس',
          url: url,
          sourceVersion: sourceVersion,
          now: now);
      var records = LearningHallVideoObservation.record(
          current: [],
          identity: row,
          positionMs: 20000,
          durationMs: 120000,
          watchedIncrementMs: 4000,
          now: now);
      records = LearningHallVideoObservation.record(
          current: records,
          identity: row,
          positionMs: 20000,
          durationMs: 120000,
          watchedIncrementMs: 0,
          now: now);
      expect(records.single['watchedMs'], 4000);
      expect(
          LearningHallVideoObservation.resumeMs(records.single, 120000), 20000);
    });
    test('tampered record and changed source version are rejected', () {
      final row = LearningHallVideoObservation.initial(
          lessonId: 'a',
          title: 'درس',
          url: url,
          sourceVersion: sourceVersion,
          now: now);
      final invalid = {...row, 'durationMs': 1000, 'positionMs': 2000};
      expect(LearningHallVideoObservation.validate([invalid]), isNotEmpty);
      final existing = LearningHallVideoObservation.record(
          current: [],
          identity: row,
          positionMs: 15000,
          durationMs: 100000,
          watchedIncrementMs: 1000,
          now: now);
      final changed = {...row, 'sourceVersion': '2026-11-23T00:00:00.000Z'};
      expect(
          () => LearningHallVideoObservation.record(
              current: existing,
              identity: changed,
              positionMs: 16000,
              durationMs: 100000,
              watchedIncrementMs: 0),
          throwsStateError);
    });
    test('bookmark persists and does not change watched time', () {
      final row = LearningHallVideoObservation.initial(
          lessonId: 'a',
          title: 'درس',
          url: url,
          sourceVersion: sourceVersion,
          now: now);
      final records = LearningHallVideoObservation.record(
          current: [],
          identity: row,
          positionMs: 4000,
          durationMs: 100000,
          watchedIncrementMs: 2000,
          now: now);
      final next = LearningHallVideoObservation.bookmark(
          current: records,
          recordId: row['id'] as String,
          positionMs: 4000,
          label: 'تعريف',
          now: now);
      expect(next.single['watchedMs'], 2000);
      expect((next.single['bookmarks'] as List).length, 1);
    });
  });
}
