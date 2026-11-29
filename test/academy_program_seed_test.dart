import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_program.dart';
import 'package:smart_horizons_academy/core/academy/academy_program_seed.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';

/// Sample programs: they must pass the shared validation and the program publishing rules.
void main() {
  final now = DateTime.utc(2026, 11, 16);

  test(
      'the sample curriculum passes validation and holds three programs with courses',
      () {
    final nodes = AcademyProgramSeed.nodes(now: now);
    final links = AcademyProgramSeed.links();
    expect(AcademyCurriculum.validateAll(nodes, links), isEmpty);
    final programs = nodes.where((n) => n['type'] == 'program').toList();
    expect(programs.length, 3);
    for (final program in programs) {
      final courses = nodes.where(
          (n) => n['type'] == 'course' && n['parentId'] == program['id']);
      expect(courses.length, 1);
      expect(AcademyProgram.publishIssues(program, nodes), isEmpty);
    }
  });

  test(
      'each program has a six-lesson prerequisite chain across two units and no cycle',
      () {
    final nodes = AcademyProgramSeed.nodes(now: now);
    final links = AcademyProgramSeed.links();
    expect(links.length, 15);
    expect(
        links
            .where((l) => l['beforeId'] == 'seed_program_basics_lesson_1')
            .length,
        1);
    expect(
        links
            .where((l) => l['afterId'] == 'seed_program_basics_lesson_6')
            .length,
        1);
    expect(
        links
            .where((l) =>
                l['beforeId'] == 'seed_program_basics_lesson_3' &&
                l['afterId'] == 'seed_program_basics_lesson_4')
            .length,
        1);
    expect(AcademyCurriculum.validateLinks(links, nodes), isEmpty);
  });

  test(
      'samples are written once into an empty curriculum and never over existing data',
      () async {
    final dir = Directory.systemTemp.createTempSync('program_seed_');
    try {
      Hive.init(dir.path);
      final box = await Hive.openBox<String>(
          'seed_${DateTime.now().microsecondsSinceEpoch}');
      final store = LocalStore.fromBox(box);

      expect(await AcademyProgramSeed.seedIfEmpty(store, now: now), isTrue);
      expect(store.readRecords(AcademyCurriculum.nodesKey).length,
          AcademyProgramSeed.nodes(now: now).length);
      expect(store.readRecords(AcademyCurriculum.linksKey).length, 15);

      // Second open: the curriculum exists, so nothing is written again.
      expect(await AcademyProgramSeed.seedIfEmpty(store, now: now), isFalse);

      await Hive.close();
    } finally {
      await Hive.close();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    }
  });
}
