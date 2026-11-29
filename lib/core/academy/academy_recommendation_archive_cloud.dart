import 'academy_recommendation_student_cloud.dart';
import 'academy_recommendation_archive_entry.dart';
import 'academy_recommendation_archive_comparison.dart';
import 'academy_saved_recommendation_snapshot.dart';

class AcademyRecommendationArchiveCloud {
  final AcademyRecommendationStudentCloud cloud;
  const AcademyRecommendationArchiveCloud(this.cloud);
  Future<Map<String, dynamic>> _request(
      String action, Map<String, dynamic> fields) async {
    final r = await cloud
        .call('academyRecommendationArchive', {'action': action, ...fields});
    if (r['scope'] != 'own_recommendation_archive' ||
        r['institutionId'] != cloud.institutionId) {
      throw const FormatException('archive scope');
    }
    return r;
  }

  Future<List<AcademyRecommendationArchiveEntry>> list() async {
    final r = await _request('list', {}),
        rows = r['items'],
        stored = r['stored'];
    if (rows is! List ||
        stored is! int ||
        r['limit'] != 10 ||
        stored < rows.length ||
        stored > 10) {
      throw const FormatException('archive list');
    }
    final items = rows
        .map((x) => AcademyRecommendationArchiveEntry.parse(x as Map))
        .toList();
    if (items.map((x) => x.jobId).toSet().length != items.length) {
      throw const FormatException('archive duplicates');
    }
    return List.unmodifiable(items);
  }

  Future<AcademyRecommendationArchiveEntry> save(
      AcademySavedRecommendationSnapshot s) async {
    final r = await _request(
            'save', {'jobId': s.jobId, 'expectedRevision': s.revision}),
        entry = AcademyRecommendationArchiveEntry.parse(r['entry'] as Map);
    if (entry.jobId != s.jobId ||
        entry.expiresAtMs != s.expiresAtMs ||
        entry.items != s.items.length ||
        entry.omitted != s.omitted ||
        r['alreadySaved'] is! bool) {
      throw const FormatException('archive save');
    }
    return entry;
  }

  Future<AcademySavedRecommendationSnapshot> get(
      AcademyRecommendationArchiveEntry entry) async {
    final r = await _request('get', {'jobId': entry.jobId});
    if (r['entry'] == null || r['snapshot'] == null) {
      throw StateError('expired');
    }
    final current = AcademyRecommendationArchiveEntry.parse(r['entry'] as Map),
        s = AcademySavedRecommendationSnapshot.parse(r['snapshot'] as Map);
    if (current.digest != entry.digest ||
        s.jobId != entry.jobId ||
        s.expiresAtMs != entry.expiresAtMs ||
        s.items.length != entry.items ||
        s.omitted != entry.omitted) {
      throw const FormatException('archive snapshot');
    }
    return s;
  }

  Future<void> remove(AcademyRecommendationArchiveEntry entry) async {
    final r = await _request(
        'remove', {'jobId': entry.jobId, 'expectedDigest': entry.digest});
    if (r['removed'] is! bool) throw const FormatException('archive removal');
  }

  Future<int> removeMany(
      List<AcademyRecommendationArchiveEntry> entries) async {
    final r = await _request('removeMany', {
          'entries': entries
              .map((e) => {'jobId': e.jobId, 'expectedDigest': e.digest})
              .toList()
        }),
        n = r['removedCount'];
    if (n is! int || n < 0 || n > entries.length) {
      throw const FormatException('archive removal count');
    }
    return n;
  }

  Future<AcademyRecommendationArchiveComparison> compare(
      String before, String after) async {
    final r =
        await _request('compare', {'beforeJobId': before, 'afterJobId': after});
    return AcademyRecommendationArchiveComparison.parse(
        r['comparison'] as Map, before, after);
  }
}
