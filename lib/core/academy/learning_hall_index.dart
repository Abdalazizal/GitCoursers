import 'academy_curriculum.dart';
import 'lesson_reading.dart';
import '../learning/lesson_progress.dart';

/// Advisory local reading-room index. It never grants official course access,
/// records attendance, or turns a playback checkpoint into completion evidence.
class LearningHallIndex {
  static List<Map<String, dynamic>> build({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> readings,
    Set<String> locallyAssessedSkillIds = const <String>{},
  }) {
    final issues = <String>[
      ...AcademyCurriculum.validateNodes(nodes),
      ...AcademyCurriculum.validateLinks(links, nodes),
      ...LessonProgress.validate(progress),
      ...LessonReading.validate(readings),
    ];
    if (issues.isNotEmpty) throw FormatException(issues.first);
    final progressById = {
      for (final row in progress) row['id'].toString(): row
    };
    final readingById = {for (final row in readings) row['id'].toString(): row};
    final lessons = AcademyCurriculum.filter(nodes, type: 'lesson');
    return lessons.map((lesson) {
      final id = lesson['id'].toString();
      final blockedBy = LessonReading.incompletePrerequisites(
        id,
        nodes,
        links,
        progress,
        locallyAssessedSkillIds: locallyAssessedSkillIds,
      );
      final state = progressById[id]?['status'] as int? ?? 0;
      final checkpoint = readingById[id];
      final sourceFresh = checkpoint?['sourceVersion'] == lesson['updatedAt'];
      final paragraphCount = LessonReading.paragraphs(lesson).length;
      final paragraph = sourceFresh && checkpoint?['paragraph'] is int
          ? (checkpoint!['paragraph'] as int)
              .clamp(0, paragraphCount > 0 ? paragraphCount - 1 : 0)
          : 0;
      return <String, dynamic>{
        'id': id,
        'title': lesson['title']?.toString() ?? '',
        'outcome': lesson['outcome']?.toString() ?? '',
        'status': state,
        'blockedBy': blockedBy,
        'ready': blockedBy.isEmpty,
        'hasCheckpoint': checkpoint != null && sourceFresh,
        'checkpointStale': checkpoint != null && !sourceFresh,
        'paragraph': paragraph,
        'paragraphCount': paragraphCount,
        'notesCount': checkpoint?['notes'] is List
            ? (checkpoint!['notes'] as List)
                .where((note) => note is Map && note['archived'] != true)
                .length
            : 0,
      };
    }).toList(growable: false);
  }

  static Map<String, int> counts(List<Map<String, dynamic>> rows) => {
        'total': rows.length,
        'blocked': rows.where((r) => r['ready'] != true).length,
        'ready':
            rows.where((r) => r['ready'] == true && r['status'] == 0).length,
        'studying': rows.where((r) => r['status'] == 1).length,
        'completedLocal': rows.where((r) => r['status'] == 2).length,
        'staleCheckpoints':
            rows.where((r) => r['checkpointStale'] == true).length,
      };
}
