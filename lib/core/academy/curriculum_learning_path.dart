import 'academy_curriculum.dart';
import 'academy_duration.dart';
import 'curriculum_skill_evidence.dart';
import '../learning/lesson_progress.dart';

/// A source-backed local study itinerary. A lesson is ready only when its
/// transitive lesson prerequisites have been marked studied. A prerequisite
/// skill never counts as mastered solely because a lesson was viewed.
/// This does not issue competence evidence or shared institution progress.
class CurriculumLearningPath {
  const CurriculumLearningPath._();

  static const ready = 'ready';
  static const blocked = 'blocked';
  static const active = 'active';
  static const studied = 'studied';

  static List<LessonAvailability> build({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required List<Map<String, dynamic>> progress,
    List<Map<String, dynamic>> questions = const [],
    List<Map<String, dynamic>> attempts = const [],
  }) {
    final issues = <String>[
      ...AcademyCurriculum.validateAll(nodes, links),
      ...LessonProgress.validate(progress),
    ];
    if (issues.isNotEmpty) throw FormatException(issues.first);
    final masteredSkills = CurriculumSkillEvidence.passedSkillIds(
        nodes: nodes, questions: questions, attempts: attempts);
    final byId = {for (final row in nodes) row['id'].toString(): row};
    // Memoize published ancestor reachability once for the whole screen.
    // Rebuilding an ID index for every lesson would be quadratic on large
    // curriculum imports.
    final visibleMemo = <String, bool>{};
    bool visible(String id) {
      final path = <String>[];
      final seen = <String>{};
      var cursor = id;
      var answer = false;
      while (true) {
        final known = visibleMemo[cursor];
        if (known != null) {
          answer = known;
          break;
        }
        final row = byId[cursor];
        if (row == null ||
            row['status'] != 'published' ||
            row['archived'] == true ||
            !seen.add(cursor)) {
          break;
        }
        path.add(cursor);
        final parent = row['parentId'];
        if (parent == null) {
          answer = true;
          break;
        }
        cursor = parent.toString();
      }
      for (final checked in path) {
        visibleMemo[checked] = answer;
      }
      return answer;
    }

    final byAfter = <String, List<String>>{};
    for (final link in links) {
      byAfter
          .putIfAbsent(link['afterId'].toString(), () => <String>[])
          .add(link['beforeId'].toString());
    }
    final statuses = <String, int>{
      for (final record in progress)
        record['id'].toString(): record['status'] as int,
    };
    final results = <LessonAvailability>[];
    for (final lesson in nodes) {
      if (lesson['type'] != 'lesson' || !visible(lesson['id'].toString())) {
        continue;
      }
      final id = lesson['id'].toString();
      final needed = <String>{};
      final visited = <String>{id};
      final pending = <String>[id];
      while (pending.isNotEmpty) {
        final next = pending.removeLast();
        for (final prerequisiteId in byAfter[next] ?? const <String>[]) {
          if (!visited.add(prerequisiteId)) continue;
          final prerequisite = byId[prerequisiteId];
          // A skill has no verified competence store at this stage.
          final completedLesson = prerequisite?['type'] == 'lesson' &&
              visible(prerequisiteId) &&
              statuses[prerequisiteId] == 2;
          final skillPracticePassed = prerequisite?['type'] == 'skill' &&
              visible(prerequisiteId) &&
              masteredSkills.contains(prerequisiteId);
          if (!completedLesson && !skillPracticePassed) {
            needed.add(prerequisiteId);
          }
          pending.add(prerequisiteId);
        }
      }
      final status = statuses[id] ?? 0;
      // A previously studied lesson can become blocked when new requirements
      // are published or the linked skill/question revisions change.
      final state = needed.isNotEmpty
          ? blocked
          : status == 2
              ? studied
              : status == 1
                  ? active
                  : ready;
      final requiredNames = [
        for (final missing in needed)
          byId[missing]?['title']?.toString() ?? missing
      ];
      results.add(LessonAvailability(
        id: id,
        title: lesson['title'].toString(),
        durationMinutes:
            AcademyDuration.legacyMinutes(AcademyDuration.seconds(lesson)),
        durationSeconds: AcademyDuration.seconds(lesson),
        status: state,
        missingNames: List.unmodifiable(requiredNames),
        missingIds: List.unmodifiable(needed),
      ));
    }
    // Deterministic order: ready first, then active, blocked, studied.
    const priority = <String, int>{ready: 0, active: 1, blocked: 2, studied: 3};
    results.sort((a, b) {
      final p = priority[a.status]!.compareTo(priority[b.status]!);
      return p != 0 ? p : a.title.compareTo(b.title);
    });
    return List.unmodifiable(results);
  }
}

class LessonAvailability {
  const LessonAvailability(
      {required this.id,
      required this.title,
      required this.durationMinutes,
      required this.durationSeconds,
      required this.status,
      required this.missingNames,
      required this.missingIds});
  final String id;
  final String title;
  final int durationMinutes;
  final int durationSeconds;
  final String status;
  final List<String> missingNames;
  final List<String> missingIds;
}
