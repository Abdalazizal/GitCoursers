import 'curriculum_learning_path.dart';
import 'lesson_reading.dart';
import 'offline_study_packs.dart';
import 'learning_hall_video_observation.dart';
import 'learning_hall_pdf_notes.dart';
import 'audio_listening.dart';
import 'lesson_attachments.dart';

import '../errors/academy_error_text.dart';

/// One read-only projection over locally committed learner data.
///
/// This is a personal study dashboard, NOT institutional enrollment, attendance,
/// a verified grade, a competency award, or evidence that a stream was watched.
class LearningHallOverview {
  const LearningHallOverview._();

  static LearningHallSnapshot build({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> readings,
    required List<Map<String, dynamic>> videoObservations,
    required List<Map<String, dynamic>> audio,
    required List<Map<String, dynamic>> attachments,
    required List<Map<String, dynamic>> offlinePacks,
    List<Map<String, dynamic>> pdfNotes = const [],
    List<Map<String, dynamic>> questions = const [],
    List<Map<String, dynamic>> attempts = const [],
  }) {
    final errors = <String>[
      ...LessonReading.validate(readings),
      ...LearningHallVideoObservation.validate(videoObservations),
      ...LearningHallPdfNotes.validate(pdfNotes),
      ...LessonAttachments.validate(attachments),
    ];
    for (final row in audio) {
      errors.addAll(AudioListening.validate(row));
    }
    final audioKeys = <String>{};
    if (audio.length > AudioListening.maxRecords ||
        audio.any((r) => !audioKeys.add(r['key'].toString()))) {
      errors.add('السجلات الصوتية مكررة أو تجاوزت الحد');
    }
    try {
      OfflineStudyPacks.validateLibrary(offlinePacks);
    } catch (e) {
      errors.add('حزم الدراسة غير صالحة: ${describeError(e)}');
    }
    if (errors.isNotEmpty) throw FormatException(errors.first);

    final availability = CurriculumLearningPath.build(
        nodes: nodes,
        links: links,
        progress: progress,
        questions: questions,
        attempts: attempts);
    final byId = <String, Map<String, dynamic>>{
      for (final row in nodes) row['id'].toString(): row,
    };
    final readingById = <String, Map<String, dynamic>>{
      for (final row in readings) row['id'].toString(): row,
    };
    final progressById = <String, Map<String, dynamic>>{
      for (final row in progress) row['id'].toString(): row,
    };
    final pdfByLesson = <String, List<Map<String, dynamic>>>{};
    for (final row in pdfNotes) {
      pdfByLesson
          .putIfAbsent(
              row['lessonId'].toString(), () => <Map<String, dynamic>>[])
          .add(row);
    }
    final videoByLesson = <String, List<Map<String, dynamic>>>{};
    for (final row in videoObservations) {
      videoByLesson
          .putIfAbsent(
              row['lessonId'].toString(), () => <Map<String, dynamic>>[])
          .add(row);
    }
    final audioLessons = <String>{
      for (final row in audio) row['lessonId'].toString()
    };
    final attachmentsByLesson = <String, int>{};
    for (final row in attachments.where((r) => r['archived'] != true)) {
      final id = row['lessonId'].toString();
      attachmentsByLesson[id] = (attachmentsByLesson[id] ?? 0) + 1;
    }
    var notes = 0, staleNotes = 0;
    final lessons = <LearningHallLesson>[];
    for (final item in availability) {
      final node = byId[item.id]!;
      final reading = readingById[item.id];
      final notesList = (reading?['notes'] as List?) ?? const [];
      final currentNotes =
          notesList.where((n) => n is Map && n['archived'] != true).toList();
      notes += currentNotes.length;
      staleNotes += currentNotes
          .where((n) => (n as Map)['sourceVersion'] != node['updatedAt'])
          .length;

      final pdfRecords = pdfByLesson[item.id] ?? const <Map<String, dynamic>>[];
      final pdfNoteCount = pdfRecords.fold<int>(
          0,
          (sum, row) =>
              sum +
              (row['notes'] as List)
                  .where((n) => n is Map && n['archived'] == false)
                  .length);
      notes += pdfNoteCount;
      staleNotes += pdfRecords
          .where((row) => row['sourceVersion'] != node['updatedAt'])
          .fold<int>(
              0,
              (sum, row) =>
                  sum +
                  (row['notes'] as List)
                      .where((n) => n is Map && n['archived'] == false)
                      .length);
      final videoRecords =
          videoByLesson[item.id] ?? const <Map<String, dynamic>>[];
      final watchedMs =
          videoRecords.fold<int>(0, (sum, r) => sum + (r['watchedMs'] as int));
      final readingValid = reading?['sourceVersion'] == node['updatedAt'];
      final totalParagraphs = LessonReading.paragraphs(node).length;
      final readingParagraph = readingValid &&
              reading?['paragraph'] is int &&
              totalParagraphs > 0
          ? ((reading!['paragraph'] as int).clamp(0, totalParagraphs - 1) + 1)
          : 0;
      lessons.add(LearningHallLesson(
        id: item.id,
        title: item.title,
        outcome: node['outcome']?.toString() ?? '',
        status: item.status,
        blockedBy: List.unmodifiable(item.missingNames),
        durationSeconds: item.durationSeconds,
        readingParagraph: readingParagraph,
        readingParagraphs: totalParagraphs,
        noteCount: currentNotes.length,
        videoWatchedMs: watchedMs,
        pdfFileCount: pdfRecords.length,
        pdfNoteCount: pdfNoteCount,
        hasAudioHistory: audioLessons.contains(item.id),
        localAttachmentCount: attachmentsByLesson[item.id] ?? 0,
        lastVisitAt: reading?['updatedAt']?.toString() ??
            progressById[item.id]?['updatedAt']?.toString() ??
            '',
      ));
    }
    final ready =
        lessons.where((x) => x.status == CurriculumLearningPath.ready).length;
    final active =
        lessons.where((x) => x.status == CurriculumLearningPath.active).length;
    final studied =
        lessons.where((x) => x.status == CurriculumLearningPath.studied).length;
    final blocked =
        lessons.where((x) => x.status == CurriculumLearningPath.blocked).length;
    if (ready + active + studied + blocked != lessons.length) {
      throw StateError('حالة تعلم غير معروفة');
    }
    return LearningHallSnapshot(
      lessons: List.unmodifiable(lessons),
      ready: ready,
      active: active,
      studied: studied,
      blocked: blocked,
      notes: notes,
      outdatedNotes: staleNotes,
      offlinePacks: offlinePacks.where((p) => p['archived'] != true).length,
    );
  }

  static List<LearningHallLesson> filter(LearningHallSnapshot snapshot,
      {String query = '', String status = 'all'}) {
    if (!const ['all', 'ready', 'active', 'studied', 'blocked']
        .contains(status)) {
      throw const FormatException('مرشح حالة غير صالح');
    }
    final needle = query.trim().toLowerCase();
    final filtered = snapshot.lessons
        .where((lesson) =>
            (status == 'all' || lesson.status == status) &&
            ('${lesson.title} ${lesson.outcome}')
                .toLowerCase()
                .contains(needle))
        .toList();
    const priority = {'active': 0, 'ready': 1, 'studied': 2, 'blocked': 3};
    filtered.sort((a, b) {
      final statusCompare =
          (priority[a.status] ?? 4).compareTo(priority[b.status] ?? 4);
      if (statusCompare != 0) return statusCompare;
      final recent = b.lastVisitAt.compareTo(a.lastVisitAt);
      return recent != 0 ? recent : a.title.compareTo(b.title);
    });
    return List.unmodifiable(filtered);
  }
}

class LearningHallSnapshot {
  const LearningHallSnapshot(
      {required this.lessons,
      required this.ready,
      required this.active,
      required this.studied,
      required this.blocked,
      required this.notes,
      required this.outdatedNotes,
      required this.offlinePacks});
  final List<LearningHallLesson> lessons;
  final int ready, active, studied, blocked, notes, outdatedNotes, offlinePacks;
}

class LearningHallLesson {
  const LearningHallLesson(
      {required this.id,
      required this.title,
      required this.outcome,
      required this.status,
      required this.blockedBy,
      required this.durationSeconds,
      required this.readingParagraph,
      required this.readingParagraphs,
      required this.noteCount,
      required this.videoWatchedMs,
      required this.pdfFileCount,
      required this.pdfNoteCount,
      required this.hasAudioHistory,
      required this.localAttachmentCount,
      required this.lastVisitAt});
  final String id, title, outcome, status, lastVisitAt;
  final List<String> blockedBy;
  final int durationSeconds,
      readingParagraph,
      readingParagraphs,
      noteCount,
      videoWatchedMs,
      localAttachmentCount,
      pdfFileCount,
      pdfNoteCount;
  final bool hasAudioHistory;
}
