import 'academy_curriculum.dart';
import 'academy_translations.dart';

/// Rules for managing fields (المجالات): finding near-identical names and
/// merging them. Pure functions; the caller commits the result through the
/// normal checked, revisioned path.
class AcademyDomains {
  /// Groups of ids whose normalised titles match within one type and parent.
  /// Each group is ordered oldest first, then by id, so the first id is kept.
  static List<List<String>> duplicateGroups(List<Map<String, dynamic>> nodes,
      {String type = 'field'}) {
    final buckets = <String, List<Map<String, dynamic>>>{};
    for (final node in nodes) {
      if (node['type'] != type || node['archived'] == true) continue;
      final key = '${node['parentId'] ?? ''}::'
          '${AcademyCurriculum.normalizeText(node['title']?.toString() ?? '')}';
      if (key.endsWith('::')) continue;
      buckets.putIfAbsent(key, () => []).add(node);
    }
    final groups = <List<String>>[];
    final keys = buckets.keys.toList()..sort();
    for (final key in keys) {
      final rows = buckets[key]!;
      if (rows.length < 2) continue;
      rows.sort((a, b) {
        final byTime =
            a['createdAt'].toString().compareTo(b['createdAt'].toString());
        return byTime != 0
            ? byTime
            : a['id'].toString().compareTo(b['id'].toString());
      });
      groups.add([for (final row in rows) row['id'].toString()]);
    }
    return groups;
  }

  /// The scientific owner is the person who answers for a field's content.
  static const maxOwner = 80;

  static String cleanOwner(Object? raw) => raw is String ? raw.trim() : '';

  static List<String> fieldIssues(Map<String, dynamic> node) {
    if (node['type'] != 'field' || node['scientificOwner'] == null) {
      return const [];
    }
    final raw = node['scientificOwner'];
    if (raw is! String || raw.trim().length > maxOwner) {
      return ['المالك العلمي غير صالح: ${node['id']}'];
    }
    return const [];
  }

  /// A field cannot be published without a named scientific owner.
  static List<String> publishIssues(Map<String, dynamic> node) =>
      node['type'] == 'field' && cleanOwner(node['scientificOwner']).isEmpty
          ? const ['المالك العلمي مطلوب قبل نشر المجال']
          : const [];

  /// The live field with the same normalised title under the same parent, if any.
  /// Used to refuse a new duplicate field, or a rename onto an existing name.
  static Map<String, dynamic>? createConflict(
    List<Map<String, dynamic>> nodes, {
    required String title,
    String? parentId,
    String? exceptId,
  }) {
    final key = AcademyCurriculum.normalizeText(title);
    if (key.isEmpty) return null;
    for (final n in nodes) {
      if (n['type'] != 'field' ||
          n['archived'] == true ||
          n['id'] == exceptId) {
        continue;
      }
      if (n['parentId']?.toString() != parentId) continue;
      if (AcademyCurriculum.normalizeText(n['title']?.toString() ?? '') ==
          key) {
        return n;
      }
    }
    return null;
  }

  /// Records behind one indicator, so the user can see what is counted.
  /// Keys match the indicator names: unreviewed, noOutcome, publishedTracks,
  /// orphans, circularLinks. Unknown keys return an empty list.
  static List<Map<String, String>> sources(String key,
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links) {
    final live = nodes.where((n) => n['archived'] != true);
    Iterable<Map<String, dynamic>> rows = const [];
    switch (key) {
      case 'unreviewed':
        rows = live
            .where((n) => n['status'] == 'draft' || n['status'] == 'in_review');
        break;
      case 'noOutcome':
        rows = live.where((n) =>
            (n['type'] == 'lesson' || n['type'] == 'skill') &&
            (n['outcome']?.toString().trim() ?? '').isEmpty);
        break;
      case 'publishedTracks':
        rows = live
            .where((n) => n['type'] == 'track' && n['status'] == 'published');
        break;
      case 'orphans':
        final ids = {for (final n in nodes) n['id'].toString()};
        rows = nodes.where((n) =>
            n['parentId'] != null && !ids.contains(n['parentId'].toString()));
        break;
      case 'circularLinks':
        return _circularLinkSources(nodes, links);
      default:
        return const [];
    }
    return [
      for (final n in rows)
        {'id': n['id'].toString(), 'title': n['title']?.toString() ?? ''}
    ];
  }

  /// A link is circular when its after-node can reach its before-node again.
  static List<Map<String, String>> _circularLinkSources(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links) {
    final titles = {
      for (final n in nodes) n['id'].toString(): n['title']?.toString() ?? ''
    };
    final next = <String, Set<String>>{};
    for (final l in links) {
      next
          .putIfAbsent(l['beforeId'].toString(), () => <String>{})
          .add(l['afterId'].toString());
    }
    bool reaches(String from, String to) {
      final seen = <String>{};
      final stack = <String>[from];
      while (stack.isNotEmpty) {
        final cur = stack.removeLast();
        if (cur == to) return true;
        if (!seen.add(cur)) continue;
        stack.addAll(next[cur] ?? const <String>{});
      }
      return false;
    }

    return [
      for (final l in links)
        if (reaches(l['afterId'].toString(), l['beforeId'].toString()))
          {
            'id': '${l['beforeId']}>${l['afterId']}',
            'title': '${titles[l['beforeId'].toString()] ?? l['beforeId']} ← '
                '${titles[l['afterId'].toString()] ?? l['afterId']}',
          },
    ];
  }

  /// Live counts for the fields screen, all computed from saved records.
  /// reviewedPercent: approved or published share of live items.
  /// outcomePercent: lessons and skills that state an outcome.
  /// orphans: items whose parent id no longer exists. circularLinks: links that close a prerequisite cycle.
  static Map<String, int> indicators(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links) {
    final live = nodes.where((n) => n['archived'] != true).toList();
    final total = live.length;
    final reviewed = live
        .where((n) => n['status'] == 'approved' || n['status'] == 'published')
        .length;
    final teachable = live
        .where((n) => n['type'] == 'lesson' || n['type'] == 'skill')
        .toList();
    final withOutcome = teachable
        .where((n) => (n['outcome']?.toString().trim() ?? '').isNotEmpty)
        .length;
    final ids = {for (final n in nodes) n['id'].toString()};
    final orphans = nodes
        .where((n) =>
            n['parentId'] != null && !ids.contains(n['parentId'].toString()))
        .length;
    final circular = sources('circularLinks', nodes, links).length;
    return {
      'total': total,
      'reviewedPercent': total == 0 ? 0 : reviewed * 100 ~/ total,
      'outcomePercent':
          teachable.isEmpty ? 0 : withOutcome * 100 ~/ teachable.length,
      'publishedTracks': live
          .where((n) => n['type'] == 'track' && n['status'] == 'published')
          .length,
      'orphans': orphans,
      'circularLinks': circular,
    };
  }

  /// Merges a group into its first id. Children move to the kept node, links are
  /// redirected and de-duplicated, translations fill gaps, and the others are archived.
  /// Returns the new nodes and links; throws if the result is not valid.
  static ({List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links})
      mergeGroup({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required List<String> group,
    DateTime? now,
  }) {
    if (group.length < 2) throw const FormatException('لا يوجد ما يُدمج');
    final byId = {for (final n in nodes) n['id'].toString(): n};
    final members = [for (final id in group) byId[id]];
    if (members.any((m) => m == null)) {
      throw const FormatException('عنصر غير موجود للدمج');
    }
    final keep = members.first!;
    if (members.any((m) =>
        m!['type'] != keep['type'] || m['parentId'] != keep['parentId'])) {
      throw const FormatException(
          'لا يُدمج إلا عناصر من النوع نفسه تحت الأب نفسه');
    }
    final dropped = group.skip(1).toSet();
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();

    var translations = AcademyTranslations.clean(keep['translations']);
    for (final m in members.skip(1)) {
      for (final e in AcademyTranslations.clean(m!['translations']).entries) {
        translations.putIfAbsent(e.key, () => e.value);
      }
    }

    final nextNodes = <Map<String, dynamic>>[];
    for (final n in nodes) {
      final id = n['id'].toString();
      if (id == keep['id']) {
        nextNodes.add({...n, 'translations': translations, 'updatedAt': time});
      } else if (dropped.contains(id)) {
        nextNodes.add({...n, 'archived': true, 'updatedAt': time});
      } else if (dropped.contains(n['parentId']?.toString())) {
        nextNodes.add({...n, 'parentId': keep['id'], 'updatedAt': time});
      } else {
        nextNodes.add(n);
      }
    }

    final seen = <String>{};
    final nextLinks = <Map<String, dynamic>>[];
    for (final link in links) {
      final before =
          dropped.contains(link['beforeId']) ? keep['id'] : link['beforeId'];
      final after =
          dropped.contains(link['afterId']) ? keep['id'] : link['afterId'];
      if (before == after || !seen.add('$before::$after')) continue;
      nextLinks.add({...link, 'beforeId': before, 'afterId': after});
    }

    final issues = AcademyCurriculum.validateAll(nextNodes, nextLinks);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return (nodes: nextNodes, links: nextLinks);
  }
}
