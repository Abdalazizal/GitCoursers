import 'learning_graph.dart';
import 'recent_activity.dart';

/// Lesson progress per track, from the learning graph and the recorded lesson states.
/// Track percentage = 80% completed lessons + 20% average of the assessments linked to that track (the lesson share is adjustable).
/// When a track has no linked assessments, its percentage is the lesson percentage alone.
/// Activities do not change it. Optional `prerequisites` on a lesson node gate lessons that are not completed.
class ProgressTracking {
  static const lessonWeight = 0.8;
  static const assessmentWeight = 0.2;

  /// Stored share of lessons in the track percentage, as a whole percent (50 to 100 in steps of 10; default 80).
  static const weightKey = 'progress_tracking_weights_v1';

  static int lessonSharePercent(List<Map<String, dynamic>> records) {
    final raw = records.isEmpty ? null : records.first['lessonPercent'];
    if (raw is! int || raw < 50 || raw > 100 || raw % 10 != 0) return 80;
    return raw;
  }

  static List<Map<String, dynamic>> setLessonSharePercent(int percent) {
    if (percent < 50 || percent > 100 || percent % 10 != 0) {
      throw const FormatException('نسبة الدروس تكون بين 50 و100 بخطوات 10');
    }
    return [
      {'lessonPercent': percent}
    ];
  }

  /// Completion rule for lesson percentages. Manual completion is always required; the position rule is optional.
  static const ruleKey = 'progress_completion_rules_v1';

  static Map<String, dynamic> completionRule(
      List<Map<String, dynamic>> records) {
    final record = records.isEmpty ? const <String, dynamic>{} : records.first;
    final min = record['minPosition'];
    return {
      'requirePosition': record['requirePosition'] == true,
      'minPosition':
          min is int && min >= 50 && min <= 100 && min % 10 == 0 ? min : 90,
    };
  }

  static List<Map<String, dynamic>> setCompletionRule(
      {required bool requirePosition, required int minPosition}) {
    if (minPosition < 50 || minPosition > 100 || minPosition % 10 != 0) {
      throw const FormatException('موضع الإكمال يكون بين 50 و100 بخطوات 10');
    }
    return [
      {'requirePosition': requirePosition, 'minPosition': minPosition}
    ];
  }

  /// A lesson is complete when it was marked done and, if required, it was completed at or past the minimum position.
  static bool isComplete(Map<String, dynamic>? record,
      {bool requirePosition = false, int minPosition = 90}) {
    if (record?['status'] != 2) return false;
    if (!requirePosition) return true;
    final at = record?['positionAtCompletion'];
    return at is int && at >= minPosition;
  }

  static String statusKey(int state) => state == 2
      ? 'done'
      : state == 1
          ? 'active'
          : 'notStarted';

  /// Lesson rows for the filtered list. Track and subject are titles; 'all' keeps every value.
  /// [days] limits rows to lessons updated within that many days including today; 0 keeps all.
  static List<Map<String, dynamic>> lessonRows(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress,
      {String track = 'all',
      String subject = 'all',
      String unit = 'all',
      String status = 'all',
      int days = 0,
      required DateTime now}) {
    final statusById = {for (final p in progress) p['id']?.toString() ?? '': p};
    final today = DateTime(now.year, now.month, now.day);
    final cutoff = days <= 0 ? null : today.subtract(Duration(days: days - 1));
    final rows = <Map<String, dynamic>>[];
    for (final n in nodes) {
      if (n['level'] != 5) continue;
      final id = n['id']?.toString() ?? '';
      final record = statusById[id];
      final state = record?['status'] is int ? record!['status'] as int : 0;
      final laneTrack = RecentActivity.ancestorAtLevel(id, nodes, 2) ?? '';
      final laneSubject = RecentActivity.subjectFor(id, nodes) ?? '';
      if (track != 'all' && laneTrack != track) continue;
      if (subject != 'all' && laneSubject != subject) continue;
      final laneUnit = RecentActivity.ancestorAtLevel(id, nodes, 4) ?? '';
      if (unit != 'all' && laneUnit != unit) continue;
      if (status != 'all' && statusKey(state) != status) continue;
      if (cutoff != null) {
        final updated =
            DateTime.tryParse(record?['updatedAt']?.toString() ?? '')
                ?.toLocal();
        if (updated == null || updated.isBefore(cutoff)) continue;
      }
      rows.add({
        'id': id,
        'title': n['title']?.toString() ?? 'درس',
        'track': laneTrack,
        'subject': laneSubject,
        'unit': laneUnit,
        'status': state,
        'updatedAt': record?['updatedAt']?.toString()
      });
    }
    return rows;
  }

  /// Level-2 nodes as selectable options: stored id and display title.
  static List<Map<String, String>> trackOptions(
      List<Map<String, dynamic>> nodes) {
    final rows = <Map<String, String>>[
      for (final n in nodes)
        if (n['level'] == 2 && (n['title']?.toString().trim() ?? '').isNotEmpty)
          {
            'id': n['id']?.toString() ?? '',
            'title': n['title'].toString().trim()
          },
    ];
    rows.sort((a, b) => a['title']!.compareTo(b['title']!));
    return rows;
  }

  /// Lessons in progress with their saved position (0-100, default 0), most recently updated first.
  static List<Map<String, dynamic>> inProgress(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress) {
    final titles = {
      for (final n in nodes) n['id']?.toString(): n['title']?.toString()
    };
    final rows = <Map<String, dynamic>>[];
    for (final p in progress) {
      if (p['status'] != 1) continue;
      final id = p['id']?.toString() ?? '';
      final title = titles[id];
      if (title == null) continue;
      rows.add({
        'id': id,
        'title': title.isEmpty ? 'عنصر دراسي' : title,
        'track': RecentActivity.ancestorAtLevel(id, nodes, 2) ?? '',
        'position': (p['position'] is int) ? p['position'] as int : 0,
        'updatedAt': p['updatedAt']?.toString() ?? '',
      });
    }
    rows.sort((a, b) =>
        (b['updatedAt'] as String).compareTo(a['updatedAt'] as String));
    return rows;
  }

  /// Returns a new node list where [lessonId]'s prerequisites are [requiredIds].
  /// Rejects a self-reference, an id that is not a lesson, and any entry that would create a cycle.
  static List<Map<String, dynamic>> setPrerequisites(
      List<Map<String, dynamic>> nodes,
      String lessonId,
      List<String> requiredIds) {
    final lessons = {
      for (final n in nodes)
        if (n['level'] == 5) n['id']?.toString() ?? ''
    };
    if (!lessons.contains(lessonId)) {
      throw const FormatException('Lesson not found');
    }
    final unique = <String>{...requiredIds};
    final prereqs = LearningGraph.prerequisiteMap(nodes);
    for (final req in unique) {
      if (req == lessonId) {
        throw const FormatException('A lesson cannot require itself');
      }
      if (!lessons.contains(req)) throw FormatException('Unknown lesson: $req');
      final trial = {...prereqs, lessonId: unique.toList()};
      if (LearningGraph.reachesPrerequisite(trial, req, lessonId)) {
        throw const FormatException('Circular prerequisites');
      }
    }
    return [
      for (final n in nodes)
        if (n['id']?.toString() == lessonId)
          {...n, 'prerequisites': unique.toList()}
        else
          Map<String, dynamic>.from(n),
    ];
  }

  static List<String> tracks(List<Map<String, dynamic>> nodes) {
    final names = <String>{
      for (final n in nodes)
        if (n['level'] == 2 && (n['title']?.toString().trim() ?? '').isNotEmpty)
          n['title'].toString().trim(),
    };
    return names.toList()..sort();
  }

  /// Prerequisite ids of a node that are not completed. An id missing from the graph counts as unmet.
  static List<String> unmetPrerequisites(
      Map<String, dynamic> node,
      List<Map<String, dynamic>> nodes,
      Map<String, Map<String, dynamic>> statusById) {
    final raw = node['prerequisites'];
    if (raw is! List) return const [];
    final known = {for (final n in nodes) n['id']?.toString()};
    return [
      for (final req in raw.map((e) => e.toString()))
        if (!known.contains(req) || statusById[req]?['status'] != 2) req,
    ];
  }

  /// One summary per track. [lastInProgress] is the most recently updated lesson still in progress.
  /// Assessments are linked by the track node id stored in `trackId`; an empty or unknown id is ignored.
  static List<Map<String, dynamic>> summaries(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress,
      {List<Map<String, dynamic>> assessments = const [],
      double lessonShare = lessonWeight,
      bool requirePosition = false,
      int minPosition = 90}) {
    final statusById = {for (final p in progress) p['id']?.toString() ?? '': p};
    final titleById = {
      for (final t in trackOptions(nodes)) t['id']!: t['title']!
    };
    final scores = <String, List<num>>{};
    for (final a in assessments) {
      final title = titleById[a['trackId']?.toString() ?? ''];
      final percent = a['percent'];
      if (title == null || percent is! num) continue;
      scores.putIfAbsent(title, () => []).add(percent);
    }
    final result = <Map<String, dynamic>>[];
    for (final track in tracks(nodes)) {
      var total = 0;
      var done = 0;
      var locked = 0;
      DateTime? lastAt;
      String? lastTitle;
      for (final n in nodes) {
        if (n['level'] != 5) continue;
        final id = n['id']?.toString() ?? '';
        if (RecentActivity.ancestorAtLevel(id, nodes, 2) != track) continue;
        total++;
        final record = statusById[id];
        if (isComplete(record,
            requirePosition: requirePosition, minPosition: minPosition)) {
          done++;
        }
        if (record?['status'] != 2 &&
            unmetPrerequisites(n, nodes, statusById).isNotEmpty) {
          locked++;
        }
        if (record?['status'] == 1) {
          final at = DateTime.tryParse(record?['updatedAt']?.toString() ?? '');
          if (at != null && (lastAt == null || at.isAfter(lastAt))) {
            lastAt = at;
            lastTitle = n['title']?.toString();
          }
        }
      }
      final lessonPercent = total == 0 ? 0 : (100 * done / total).round();
      final linked = scores[track];
      final assessmentPercent = linked == null || linked.isEmpty
          ? null
          : (linked.reduce((a, b) => a + b) / linked.length).round();
      final weighted = total > 0 && assessmentPercent != null
          ? (lessonShare * lessonPercent +
                  (1 - lessonShare) * assessmentPercent)
              .round()
          : lessonPercent;
      result.add({
        'track': track,
        'total': total,
        'done': done,
        'locked': locked,
        'lessonPercent': lessonPercent,
        'assessmentPercent': assessmentPercent,
        'percent': weighted,
        'lastInProgress': lastTitle,
        'lastAt': lastAt?.toIso8601String(),
      });
    }
    return result;
  }

  /// Lessons not completed whose prerequisites are unmet, with the titles of the unmet ones.
  static List<Map<String, String>> locked(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress) {
    final statusById = {for (final p in progress) p['id']?.toString() ?? '': p};
    final titles = {
      for (final n in nodes) n['id']?.toString(): n['title']?.toString()
    };
    final rows = <Map<String, String>>[];
    for (final n in nodes) {
      if (n['level'] != 5) continue;
      final id = n['id']?.toString() ?? '';
      if (statusById[id]?['status'] == 2) continue;
      final unmet = unmetPrerequisites(n, nodes, statusById);
      if (unmet.isEmpty) continue;
      rows.add({
        'title': (n['title']?.toString() ?? '').isEmpty
            ? 'عنصر دراسي'
            : n['title'].toString(),
        'track': RecentActivity.ancestorAtLevel(id, nodes, 2) ?? '',
        'requires': [
          for (final req in unmet) titles[req] ?? 'متطلب غير موجود ($req)'
        ].join('، '),
      });
    }
    return rows;
  }

  /// Completed lessons with their recorded completion time, newest first, as evidence.
  static List<Map<String, String>> evidence(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress) {
    final titles = {
      for (final n in nodes) n['id']?.toString(): n['title']?.toString()
    };
    final rows = <Map<String, String>>[];
    for (final p in progress) {
      if (p['status'] != 2) continue;
      final at = DateTime.tryParse(p['completedAt']?.toString() ?? '');
      if (at == null) continue;
      final id = p['id']?.toString() ?? '';
      final title = titles[id];
      rows.add({
        'title': (title == null || title.isEmpty) ? 'عنصر دراسي' : title,
        'track': RecentActivity.ancestorAtLevel(id, nodes, 2) ?? '',
        'at': at.toIso8601String(),
      });
    }
    rows.sort((a, b) => b['at']!.compareTo(a['at']!));
    return rows;
  }

  /// Assessments with no track, newest first, tagged with their source store ('history' or 'objective').
  static List<Map<String, dynamic>> unlinkedAssessments(
      List<Map<String, dynamic>> history, List<Map<String, dynamic>> attempts,
      {int limit = 30}) {
    bool unlinked(Map<String, dynamic> a) =>
        (a['trackId']?.toString() ?? '').isEmpty;
    final rows = <Map<String, dynamic>>[
      for (final a in history)
        if (unlinked(a)) {...a, 'source': 'history'},
      for (final a in attempts)
        if (unlinked(a)) {...a, 'source': 'objective'},
    ];
    rows.sort((x, y) => (y['completedAt']?.toString() ?? '')
        .compareTo(x['completedAt']?.toString() ?? ''));
    return rows.take(limit).toList();
  }

  /// Sets the track of one assessment record. An empty [trackId] clears it.
  /// Only a level-2 node of the graph is accepted, so an assessment can never point at a lesson or a missing id.
  static List<Map<String, dynamic>> setAssessmentTrack(
      List<Map<String, dynamic>> records,
      String id,
      String trackId,
      List<Map<String, dynamic>> nodes) {
    final validTrack =
        trackId.isEmpty || trackOptions(nodes).any((o) => o['id'] == trackId);
    if (!validTrack) throw const FormatException('Unknown track');
    final index = records.indexWhere((r) => r['id']?.toString() == id);
    if (index < 0) throw const FormatException('Assessment not found');
    final next = records.map((r) => Map<String, dynamic>.from(r)).toList();
    next[index]['trackId'] = trackId;
    return next;
  }

  /// Completed or in-progress lessons that belong to no track.
  static int unassigned(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress) {
    final ids = {
      for (final p in progress)
        if (p['status'] == 1 || p['status'] == 2) p['id']?.toString() ?? ''
    };
    return nodes
        .where((n) =>
            n['level'] == 5 &&
            ids.contains(n['id']?.toString()) &&
            RecentActivity.ancestorAtLevel(
                    n['id']?.toString() ?? '', nodes, 2) ==
                null)
        .length;
  }
}
