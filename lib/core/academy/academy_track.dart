import 'academy_lessons.dart';
import 'academy_duration.dart';
import 'academy_translations.dart';

/// Track (مسار) facts derived from saved records: units, lessons, checkpoints
/// (skills) and the total time of active lessons. Pure; nothing is stored.
class AcademyTrack {
  static const maxEntryLength = 2000;
  static const durationBands = {'short', 'medium', 'long'};

  /// Tracks that match every filter given. A null filter is not applied.
  /// level: some active lesson under the track has that level.
  /// band: some active lesson under the track falls in that duration band.
  /// language: the track has a title in that language; Arabic is the primary title, so it always matches.
  /// An unknown level, band or language matches no track.
  static List<Map<String, dynamic>> filter(List<Map<String, dynamic>> nodes,
      {String? level, String? band, String? language}) {
    if (level != null && !AcademyLessons.levels.contains(level)) {
      return const [];
    }
    if (band != null && !durationBands.contains(band)) return const [];
    if (language != null && !AcademyTranslations.languages.contains(language)) {
      return const [];
    }
    return [
      for (final track in nodes)
        if (track['type'] == 'track' &&
            track['archived'] != true &&
            _matchesFilters(track, nodes, level, band, language))
          track,
    ];
  }

  /// Ids of the tracks that match the level and band given; a null filter is not applied.
  static Set<String> matchingIds(List<Map<String, dynamic>> nodes,
          {String? level, String? band}) =>
      {
        for (final track in filter(nodes, level: level, band: band))
          track['id'].toString()
      };

  static bool _matchesFilters(
      Map<String, dynamic> track,
      List<Map<String, dynamic>> nodes,
      String? level,
      String? band,
      String? language) {
    final lessons = _activeLessons(track['id'].toString(), nodes);
    if (level != null && !lessons.any((l) => l['level'] == level)) return false;
    if (band != null &&
        !lessons.any((l) => AcademyLessons.inDurationSecondsBand(
            AcademyDuration.seconds(l), band))) {
      return false;
    }
    if (language != null &&
        language != 'ar' &&
        !AcademyTranslations.clean(track['translations'])
            .containsKey(language)) {
      return false;
    }
    return true;
  }

  /// Active lessons below a track; archived items and their subtrees are skipped.
  static List<Map<String, dynamic>> _activeLessons(
      String trackId, List<Map<String, dynamic>> nodes) {
    final children = <String, List<Map<String, dynamic>>>{};
    for (final node in nodes) {
      if (node['archived'] == true || node['parentId'] == null) continue;
      children.putIfAbsent(node['parentId'].toString(), () => []).add(node);
    }
    final lessons = <Map<String, dynamic>>[];
    final queue = <String>[trackId];
    final seen = <String>{};
    while (queue.isNotEmpty) {
      final id = queue.removeLast();
      if (!seen.add(id)) continue;
      for (final child in children[id] ?? const <Map<String, dynamic>>[]) {
        if (child['type'] == 'lesson') lessons.add(child);
        queue.add(child['id'].toString());
      }
    }
    return lessons;
  }

  /// Counts under one track. Archived items are skipped; minutes come from the lessons only.
  static Map<String, int> summary(
      String trackId, List<Map<String, dynamic>> nodes) {
    final children = <String, List<Map<String, dynamic>>>{};
    for (final node in nodes) {
      if (node['archived'] == true || node['parentId'] == null) continue;
      children.putIfAbsent(node['parentId'].toString(), () => []).add(node);
    }
    var units = 0, lessons = 0, skills = 0, seconds = 0;
    final queue = <String>[trackId];
    final seen = <String>{};
    while (queue.isNotEmpty) {
      final id = queue.removeLast();
      if (!seen.add(id)) continue;
      for (final child in children[id] ?? const <Map<String, dynamic>>[]) {
        final type = child['type'];
        if (type == 'unit') units++;
        if (type == 'lesson') {
          lessons++;
          seconds += AcademyDuration.seconds(child);
        }
        if (type == 'skill') skills++;
        queue.add(child['id'].toString());
      }
    }
    return {
      'units': units,
      'lessons': lessons,
      'skills': skills,
      'minutes': AcademyDuration.legacyMinutes(seconds),
      'seconds': seconds
    };
  }

  /// Issues that block publishing a track: entry requirements and at least one lesson.
  static List<String> publishIssues(
      Map<String, dynamic> track, List<Map<String, dynamic>> nodes) {
    if (track['type'] != 'track') return const [];
    final issues = <String>[];
    final entry = (track['entryRequirements']?.toString() ?? '').trim();
    if (entry.isEmpty) issues.add('حدد متطلبات الدخول للمسار قبل النشر');
    final counts = summary(track['id'].toString(), nodes);
    if ((counts['lessons'] ?? 0) == 0) {
      issues.add('أضف درساً واحداً على الأقل قبل نشر المسار');
    }
    return issues;
  }

  /// Entry requirements are plain text up to 2000 characters; null means none stated.
  static bool validEntry(Object? raw) =>
      raw == null || (raw is String && raw.length <= maxEntryLength);
}
