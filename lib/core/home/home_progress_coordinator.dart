import 'dart:convert';
import '../learning/learning_graph.dart';
import '../academy/academy_curriculum.dart';
import '../learning/lesson_progress.dart';
import '../storage/local_store.dart';

/// Phase-01 lesson-progress writes are conditional on BOTH the source graph
/// and the progress snapshot. Closing a screen while another editor removes
/// a lesson must never create an orphan progress record silently.
class HomeProgressCoordinator {
  static Future<List<Map<String, dynamic>>> commit({
    required LocalStore store,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> before,
    required String nodeId,
    required int status,
    DateTime? now,
  }) async {
    if (nodeId.isEmpty ||
        status < 0 ||
        status > 2 ||
        LearningGraph.validate(nodes).isNotEmpty ||
        LessonProgress.validate(before).isNotEmpty) {
      throw const FormatException('Invalid progress source');
    }
    final matches = nodes.where((node) => node['id'] == nodeId).toList();
    if (matches.length != 1 ||
        (matches.single['level'] != 5 && matches.single['level'] != 6)) {
      throw const FormatException(
          'Only a current lesson or activity can be marked');
    }
    final expectedGraph = store.read(LearningGraph.key);
    final expectedProgress = store.read(LessonProgress.key);
    final liveGraph = store.readRecords(LearningGraph.key);
    final liveProgress = store.readRecords(LessonProgress.key);
    if (jsonEncode(nodes) != jsonEncode(liveGraph) ||
        jsonEncode(before) != jsonEncode(liveProgress)) {
      throw StateError('تغير الدرس أو حالة التقدم في شاشة أخرى؛ أعد التحميل');
    }
    final next = LessonProgress.update(before, nodeId, status, now: now);
    if (LessonProgress.validate(next).isNotEmpty) {
      throw const FormatException('Invalid updated progress');
    }
    await store.writeRecordsBatch({
      LessonProgress.key: next
    }, expectedRaw: {
      LearningGraph.key: expectedGraph,
      LessonProgress.key: expectedProgress,
    });
    return next;
  }

  /// Single academy progress writer: validates the curriculum and performs
  /// compare-and-set over every source that justified the user's decision.
  /// The caller supplies additional evidence keys (quiz/questions) when used
  /// for completion gating; stale evidence aborts the update.
  static Future<List<Map<String, dynamic>>> commitAcademy({
    required LocalStore store,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required List<Map<String, dynamic>> before,
    required String lessonId,
    required int status,
    Map<String, String?> evidenceRaw = const {},
    DateTime? now,
  }) async {
    if (status < 0 ||
        status > 2 ||
        lessonId.trim().isEmpty ||
        AcademyCurriculum.validateAll(nodes, links).isNotEmpty ||
        LessonProgress.validate(before).isNotEmpty) {
      throw const FormatException('Invalid academy progress source');
    }
    final matching = nodes.where((n) => n['id'] == lessonId).toList();
    if (matching.length != 1 ||
        matching.single['type'] != 'lesson' ||
        !AcademyCurriculum.isVisible(lessonId, nodes)) {
      throw const FormatException('Lesson not found or not visible');
    }
    // Capture raw versions before parsing; CAS is enforced under the store's
    // serialized write queue so another editor cannot overwrite this snapshot.
    final rawNodes = store.read(AcademyCurriculum.nodesKey);
    final rawLinks = store.read(AcademyCurriculum.linksKey);
    final rawProgress = store.read(LessonProgress.key);
    final currentNodes = store.readRecords(AcademyCurriculum.nodesKey);
    final currentLinks = store.readRecords(AcademyCurriculum.linksKey);
    final currentProgress = store.readRecords(LessonProgress.key);
    if (jsonEncode(nodes) != jsonEncode(currentNodes) ||
        jsonEncode(links) != jsonEncode(currentLinks) ||
        jsonEncode(before) != jsonEncode(currentProgress) ||
        rawNodes != store.read(AcademyCurriculum.nodesKey) ||
        rawLinks != store.read(AcademyCurriculum.linksKey) ||
        rawProgress != store.read(LessonProgress.key)) {
      throw StateError('تغير المنهج أو التقدم أثناء التحرير؛ أعد التحميل');
    }
    final next = LessonProgress.update(before, lessonId, status, now: now);
    if (LessonProgress.validate(next).isNotEmpty) {
      throw const FormatException('Invalid updated progress');
    }
    // Identical statuses do not fabricate a new write or event.
    if (jsonEncode(before) == jsonEncode(next)) return next;
    await store.writeRecordsBatch({
      LessonProgress.key: next
    }, expectedRaw: {
      AcademyCurriculum.nodesKey: rawNodes,
      AcademyCurriculum.linksKey: rawLinks,
      LessonProgress.key: rawProgress,
      ...evidenceRaw,
    });
    return next;
  }

  /// Position writes are also guarded by the graph and progress snapshot.
  static Future<List<Map<String, dynamic>>> commitPosition({
    required LocalStore store,
    required String lessonId,
    required int percent,
  }) async {
    final graphRaw = store.read(LearningGraph.key);
    final progressRaw = store.read(LessonProgress.key);
    final nodes = store.readRecords(LearningGraph.key);
    final before = store.readRecords(LessonProgress.key);
    if (LearningGraph.validate(nodes).isNotEmpty ||
        LessonProgress.validate(before).isNotEmpty ||
        nodes
                .where((n) =>
                    n['id'] == lessonId && (n['level'] == 5 || n['level'] == 6))
                .length !=
            1) {
      throw const FormatException('Invalid lesson position source');
    }
    final next = LessonProgress.setPosition(before, lessonId, percent);
    if (jsonEncode(next) == jsonEncode(before)) return next;
    await store.writeRecordsBatch({
      LessonProgress.key: next
    }, expectedRaw: {
      LearningGraph.key: graphRaw,
      LessonProgress.key: progressRaw,
    });
    return next;
  }
}
