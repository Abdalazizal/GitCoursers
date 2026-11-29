import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/home/home_progress_coordinator.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

void main() {
  late Directory dir;
  late Box<String> box;
  late LocalStore store;
  late List<Map<String, dynamic>> nodes;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('progress_v516_');
    Hive.init(dir.path);
    box = await Hive.openBox<String>(
        'v516_${DateTime.now().microsecondsSinceEpoch}');
    store = LocalStore.fromBox(box);
    nodes = [
      AcademyCurriculum.create(id: 'field', type: 'field', title: 'مجال'),
      AcademyCurriculum.create(
          id: 'discipline',
          type: 'discipline',
          title: 'تخصص',
          parentId: 'field'),
      AcademyCurriculum.create(
          id: 'track', type: 'track', title: 'مسار', parentId: 'discipline'),
      AcademyCurriculum.create(
          id: 'program', type: 'program', title: 'برنامج', parentId: 'track'),
      AcademyCurriculum.create(
          id: 'course', type: 'course', title: 'دورة', parentId: 'program'),
      AcademyCurriculum.create(
          id: 'unit', type: 'unit', title: 'وحدة', parentId: 'course'),
      // A published lesson must state content and a learning outcome.
      AcademyCurriculum.create(
          id: 'lesson',
          type: 'lesson',
          title: 'درس',
          parentId: 'unit',
          body: 'محتوى الدرس',
          outcome: 'يشرح الطالب المفهوم'),
    ];
    for (final node in nodes) {
      node['status'] = 'published';
    }
    await store.writeRecords(AcademyCurriculum.nodesKey, nodes);
    await store.writeRecords(AcademyCurriculum.linksKey, []);
    await store.writeRecords(LessonProgress.key, []);
  });
  tearDown(() async {
    await store.close();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('Academy coordinator saves history and repeated status is idempotent',
      () async {
    final first = await HomeProgressCoordinator.commitAcademy(
        store: store,
        nodes: nodes,
        links: [],
        before: [],
        lessonId: 'lesson',
        status: 1,
        now: DateTime.utc(2026, 11, 19));
    expect(first.single['status'], 1);
    expect((first.single['transitions'] as List).length, 1);
    final again = await HomeProgressCoordinator.commitAcademy(
        store: store,
        nodes: nodes,
        links: [],
        before: first,
        lessonId: 'lesson',
        status: 1);
    expect(again, first);
    expect(store.readRecords(LessonProgress.key), first);
  });
  test('Concurrent updates from the same snapshot cannot both commit',
      () async {
    final results = await Future.wait([
      HomeProgressCoordinator.commitAcademy(
              store: store,
              nodes: nodes,
              links: [],
              before: [],
              lessonId: 'lesson',
              status: 1)
          .then((_) => true)
          .catchError((_) => false),
      HomeProgressCoordinator.commitAcademy(
              store: store,
              nodes: nodes,
              links: [],
              before: [],
              lessonId: 'lesson',
              status: 2)
          .then((_) => true)
          .catchError((_) => false),
    ]);
    expect(results.where((ok) => ok).length, 1);
    expect(store.readRecords(LessonProgress.key).length, 1);
  });
  test('Stale curriculum or evidence rejects without writing progress',
      () async {
    await expectLater(
        HomeProgressCoordinator.commitAcademy(
            store: store,
            nodes: nodes,
            links: [],
            before: [],
            lessonId: 'lesson',
            status: 2,
            evidenceRaw: {'quiz-evidence': 'stale'}),
        throwsStateError);
    expect(store.readRecords(LessonProgress.key), isEmpty);
  });
}
