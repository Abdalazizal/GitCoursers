import 'academy_duration.dart';
import 'dart:convert';

import 'academy_translations.dart';
import 'academy_tree.dart';
import 'academy_track.dart';
import 'academy_program.dart';
import 'academy_units.dart';
import 'academy_weeks.dart';
import 'academy_resources.dart';
import 'academy_domains.dart';
import 'academy_specializations.dart';
import 'academy_lessons.dart';
import 'academy_skills.dart';
import 'academy_departments.dart';

/// Offline-first, typed academic hierarchy. All IDs remain stable through edits.
/// This is a local authoring and review workflow, NOT server authorization.
class AcademyCurriculum {
  static const nodesKey = 'academy_curriculum_nodes_v1';
  static const linksKey = 'academy_prerequisite_links_v1';
  static const schemaVersion = 1;
  static const maxNodes = 5000;
  static const maxLinks = 12000;
  static const types = <String>[
    'field',
    'discipline',
    'track',
    'program',
    'course',
    'unit',
    'week',
    'lesson',
    'skill',
  ];
  // Kept separate from the nine legacy tab indices and parent chain.
  // Departments are edited in their own workspace and linked optionally
  // from legacy field-parented specializations.
  static const nodeTypes = <String>[...types, AcademyDepartments.type];
  static const titles = <String, String>{
    'field': 'المجال',
    'department': 'القسم التعليمي',
    'discipline': 'التخصص',
    'track': 'المسار',
    'program': 'البرنامج',
    'course': 'الدورة',
    'unit': 'الوحدة',
    'week': 'الأسبوع',
    'lesson': 'الدرس',
    'skill': 'المهارة',
  };
  static const parentType = <String, String?>{
    'field': null,
    'department': 'field',
    'discipline': 'field',
    'track': 'discipline',
    'program': 'track',
    'course': 'program',
    'unit': 'course',
    'week': 'unit',
    'lesson': 'week',
    'skill': 'lesson',
  };
  // Weeks are optional: a lesson may belong directly to a unit, or be
  // scheduled within a week. Existing week-parented lessons remain unchanged.
  static const parentOptions = <String, Set<String>>{
    'lesson': {'week', 'unit'},
  };
  static const states = <String>['draft', 'in_review', 'approved', 'published'];
  static const stateLabels = <String, String>{
    'draft': 'مسودة',
    'in_review': 'بانتظار المراجعة',
    'approved': 'معتمد محلياً',
    'published': 'منشور محلياً',
  };

  static Map<String, dynamic> create({
    required String id,
    required String type,
    required String title,
    String? parentId,
    String description = '',
    String body = '',
    String outcome = '',
    String sourceRef = '',
    int durationMinutes = 30,
    int? durationSeconds,
    DateTime? now,
  }) {
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    return <String, dynamic>{
      'id': id,
      'schemaVersion': schemaVersion,
      'type': type,
      'title': title.trim(),
      'description': description.trim(),
      'body': body.trim(),
      'outcome': outcome.trim(),
      'sourceRef': sourceRef.trim(),
      'durationMinutes': AcademyDuration.legacyMinutes(
          durationSeconds ?? durationMinutes * 60),
      'durationSeconds': durationSeconds ?? durationMinutes * 60,
      'parentId': parentId,
      'status': 'draft',
      'archived': false,
      'createdAt': time,
      'updatedAt': time,
    };
  }

  static List<String> validateNodes(List<Map<String, dynamic>> nodes) {
    final errors = <String>[];
    if (nodes.length > maxNodes) return ['تجاوز عدد عناصر المنهج الحد الأقصى'];
    final ids = <String>{};
    final byId = <String, Map<String, dynamic>>{};
    for (final item in nodes) {
      final id = item['id'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          !ids.add(id)) {
        errors.add('معرّف مفقود أو مكرر');
        continue;
      }
      byId[id] = item;
      final type = item['type'];
      if (!nodeTypes.contains(type)) errors.add('نوع أكاديمي غير مدعوم: $id');
      final title = item['title'];
      if (title is! String || title.trim().isEmpty || title.length > 180) {
        errors.add('عنوان غير صالح: $id');
      }
      for (final key in const ['description', 'body', 'outcome', 'sourceRef']) {
        final value = item[key];
        if (value != null && (value is! String || value.length > 20000)) {
          errors.add('نص غير صالح ($key): $id');
        }
      }
      if (!states.contains(item['status'])) {
        errors.add('حالة نشر غير صالحة: $id');
      }
      errors.addAll(AcademyProgram.fieldIssues(item));
      errors.addAll(AcademyUnits.fieldIssues(item));
      errors.addAll(AcademyWeeks.fieldIssues(item));
      errors.addAll(AcademyResources.fieldIssues(item));
      errors.addAll(AcademyDomains.fieldIssues(item));
      errors.addAll(AcademySpecializations.validateMetadata(item));
      errors.addAll(AcademyDepartments.fieldIssues(item));
      errors.addAll(AcademyLessons.fieldIssues(item));
      errors.addAll(AcademyLessons.metaIssues(item));
      errors.addAll(AcademySkills.fieldIssues(item));
      errors.addAll(AcademyLessons.linkIssues(item, nodes));
      if (!AcademyTrack.validEntry(item['entryRequirements'])) {
        errors.add('متطلبات الدخول غير صالحة: $id');
      }
      final rawTags = item['tags'];
      if (rawTags != null &&
          (rawTags is! List ||
              AcademyTree.cleanTags(rawTags).length != rawTags.length)) {
        errors.add('وسم تصنيف غير صالح: $id');
      }
      if (item['translations'] != null &&
          AcademyTranslations.clean(item['translations']).length !=
              (item['translations'] as Map?)?.length) {
        errors.add('ترجمة غير صالحة: $id');
      }
      if (item['archived'] is! bool) errors.add('حالة أرشفة غير صالحة: $id');
      final minutes = item['durationMinutes'];
      if ((minutes is! int || minutes < 1 || minutes > 1440) &&
          item['durationSeconds'] == null) {
        errors.add('مدة تعليمية خارج الحدود: $id');
      }
      final exactSeconds = item['durationSeconds'];
      if (exactSeconds != null &&
          (exactSeconds is! int || exactSeconds < 1 || exactSeconds > 86400)) {
        errors.add('مدة بالثواني غير صالحة: $id');
      }
      if (exactSeconds is int &&
          exactSeconds > 0 &&
          exactSeconds <= 86400 &&
          minutes is int &&
          minutes != (exactSeconds + 59) ~/ 60) {
        errors.add('عدم تطابق الدقائق التوافقية مع الثواني: $id');
      }
      if (DateTime.tryParse(item['createdAt']?.toString() ?? '') == null ||
          DateTime.tryParse(item['updatedAt']?.toString() ?? '') == null) {
        errors.add('طابع زمني غير صالح: $id');
      }
    }
    for (final item in nodes) {
      final id = item['id'];
      if (id is! String || !nodeTypes.contains(item['type'])) continue;
      final type = item['type'] as String;
      final expectedParent = parentType[type];
      final parentId = item['parentId'];
      if (expectedParent == null) {
        if (parentId != null) errors.add('المجال ليس له أب: $id');
      } else if (parentId is! String ||
          parentId == id ||
          !(parentOptions[type] ?? {expectedParent})
              .contains(byId[parentId]?['type'])) {
        errors
            .add('ارتباط أب غير صالح: $id (يلزم $expectedParent أو بديل مصرح)');
      }
      if (item['status'] == 'published' && item['archived'] != true) {
        if (expectedParent != null &&
            (byId[parentId]?['status'] != 'published' ||
                byId[parentId]?['archived'] == true)) {
          errors.add('لا ينشر العنصر قبل نشر المستوى الأعلى: $id');
        }
        if (type == 'lesson' &&
            ((item['body']?.toString().trim().isEmpty ?? true) ||
                (item['outcome']?.toString().trim().isEmpty ?? true))) {
          errors.add('نشر الدرس يتطلب محتوى ومخرجات تعلم: $id');
        }
        if (type == 'skill' &&
            (item['outcome']?.toString().trim().isEmpty ?? true)) {
          errors.add('نشر المهارة يتطلب معيار إتقان: $id');
        }
      }
    }
    errors.addAll(AcademyDepartments.relationshipIssues(nodes));
    return errors;
  }

  /// Links describe prerequisite -> dependent, and must be acyclic.
  static List<String> validateLinks(
      List<Map<String, dynamic>> links, List<Map<String, dynamic>> nodes) {
    if (links.length > maxLinks) return ['عدد روابط المتطلبات يتجاوز الحد'];
    final errors = <String>[];
    final nodeById = {for (final row in nodes) row['id'].toString(): row};
    final ids = <String>{};
    final pairs = <String>{};
    final edges = <String, Set<String>>{};
    for (final link in links) {
      final id = link['id'];
      final before = link['beforeId'];
      final after = link['afterId'];
      if (id is! String || id.isEmpty || !ids.add(id)) {
        errors.add('معرّف رابط مكرر أو غير صالح');
        continue;
      }
      if (before is! String ||
          after is! String ||
          before == after ||
          !nodeById.containsKey(before) ||
          !nodeById.containsKey(after) ||
          !{'lesson', 'skill'}.contains(nodeById[before]?['type']) ||
          !{'lesson', 'skill'}.contains(nodeById[after]?['type'])) {
        errors.add('رابط متطلبات غير صالح: $id');
        continue;
      }
      if (!pairs.add('$before::$after')) errors.add('متطلب مكرر: $id');
      edges.putIfAbsent(before, () => <String>{}).add(after);
    }
    final visiting = <String>{};
    final visited = <String>{};
    bool cycle(String id) {
      if (visiting.contains(id)) return true;
      if (visited.contains(id)) return false;
      visiting.add(id);
      for (final next in edges[id] ?? const <String>{}) {
        if (cycle(next)) return true;
      }
      visiting.remove(id);
      visited.add(id);
      return false;
    }

    if (edges.keys.any(cycle)) {
      errors.add('دورة اعتماد دائرية بين الدروس أو المهارات');
    }
    return errors;
  }

  static List<String> validateAll(
          List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links) =>
      [
        ...validateNodes(nodes),
        ...validateLinks(links, nodes),
      ];

  static const allowedTransitions = <String, Set<String>>{
    'draft': {'in_review'},
    'in_review': {'draft', 'approved'},
    'approved': {'draft', 'published'},
    'published': {'approved'},
  };

  static Map<String, dynamic> changeState(Map<String, dynamic> node, String to,
      {DateTime? now, int? revision}) {
    final current = node['status'];
    if (node['archived'] == true ||
        allowedTransitions[current]?.contains(to) != true) {
      throw StateError('انتقال حالة غير مسموح: $current -> $to');
    }
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    return {
      ...node,
      'status': to,
      'updatedAt': time,
      if (to == 'published') 'publishedAt': time,
      if (to == 'published' && revision != null) 'publishedRevision': revision,
    };
  }

  static bool isVisible(String id, List<Map<String, dynamic>> nodes,
      {bool showDrafts = false, bool includeArchived = false}) {
    final byId = {for (final e in nodes) e['id'].toString(): e};
    var current = byId[id];
    final visited = <String>{};
    while (current != null) {
      if ((!includeArchived && current['archived'] == true) ||
          (!showDrafts && current['status'] != 'published')) {
        return false;
      }
      final currentId = current['id']?.toString() ?? '';
      if (!visited.add(currentId)) return false;
      final parent = current['parentId'];
      if (parent == null) return true;
      current = byId[parent.toString()];
    }
    return false;
  }

  /// Build one index and memoized ancestor visibility; O(nodes + ancestors)
  /// instead of scanning all nodes once for every visible card.
  static List<Map<String, dynamic>> filter(
    List<Map<String, dynamic>> nodes, {
    String type = 'all',
    String query = '',
    String status = 'all',
    bool includeArchived = false,
    bool editor = false,
    String language = 'all',
    String fieldId = 'all',
    String duration = 'all',
    String author = '',
    String level = 'all',
    String skillId = 'all',
  }) {
    final needle = _normalize(query);
    final byId = {for (final node in nodes) node['id'].toString(): node};
    final memo = <String, bool>{};
    final allowArchived = includeArchived && editor;
    bool visible(String id, Set<String> route) {
      final cached = memo[id];
      if (cached != null) return cached;
      final node = byId[id];
      if (node == null || !route.add(id)) return false;
      if ((!allowArchived && node['archived'] == true) ||
          (!editor && node['status'] != 'published')) {
        route.remove(id);
        return memo[id] = false;
      }
      final parent = node['parentId'];
      final ok = parent == null || visible(parent.toString(), route);
      route.remove(id);
      return memo[id] = ok;
    }

    return nodes.where((node) {
      if (type != 'all' && node['type'] != type) return false;
      if (!allowArchived && node['archived'] == true) return false;
      if (status != 'all' && node['status'] != status) return false;
      final hasEnglish =
          AcademyTranslations.clean(node['translations']).containsKey('en');
      if (language == 'translated' && !hasEnglish) return false;
      if (language == 'untranslated' && hasEnglish) return false;
      if (fieldId != 'all' &&
          AcademyLessons.fieldOf(node['id'].toString(), byId) != fieldId) {
        return false;
      }
      if (duration != 'all' &&
          !AcademyLessons.inDurationSecondsBand(
              AcademyDuration.seconds(node), duration)) {
        return false;
      }
      if (author.trim().isNotEmpty &&
          !_normalize(node['author']?.toString() ?? '')
              .contains(_normalize(author.trim()))) {
        return false;
      }
      if (level != 'all' && node['level'] != level) return false;
      if (skillId != 'all' && node['linkedSkillId'] != skillId) return false;
      if (!visible(node['id'].toString(), <String>{})) return false;
      return needle.isEmpty ||
          _normalize([
            node['title'],
            node['description'],
            node['author'],
            node['outcome'],
            node['body'],
            ...AcademyTranslations.clean(node['translations']).values,
            ...AcademyTree.pathTitles(node['id'].toString(), byId),
            ...AcademyTree.cleanTags(node['tags']),
          ].join(' '))
              .contains(needle);
    }).toList()
      ..sort(AcademyUnits.compareGrouped);
  }

  /// Sort modes offered by the studio list. 'order' keeps the curriculum order.
  static const sortModes = <String, String>{
    'order': 'ترتيب المنهج',
    'title': 'العنوان (أ-ي)',
    'updated': 'الأحدث تحديثاً أولاً',
    'status': 'حسب الحالة',
  };

  /// Returns a new list sorted by [mode]; unknown modes keep curriculum order.
  /// Ties always fall back to curriculum order so the result is stable.
  static List<Map<String, dynamic>> sortItems(
      List<Map<String, dynamic>> items, String mode) {
    final base = [...items]..sort(AcademyUnits.compareGrouped);
    if (mode == 'title') {
      base.sort((a, b) {
        final byTitle = _normalize(a['title']?.toString() ?? '')
            .compareTo(_normalize(b['title']?.toString() ?? ''));
        return byTitle != 0 ? byTitle : AcademyUnits.compareOrder(a, b);
      });
    } else if (mode == 'updated') {
      DateTime stamp(Map<String, dynamic> n) =>
          DateTime.tryParse(n['updatedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      base.sort((a, b) {
        final byTime = stamp(b).compareTo(stamp(a));
        return byTime != 0 ? byTime : AcademyUnits.compareOrder(a, b);
      });
    } else if (mode == 'status') {
      final rank = {for (var i = 0; i < states.length; i++) states[i]: i};
      int of(Map<String, dynamic> n) =>
          rank[n['status']?.toString()] ?? states.length;
      base.sort((a, b) {
        final byState = of(a).compareTo(of(b));
        return byState != 0 ? byState : AcademyUnits.compareOrder(a, b);
      });
    }
    return base;
  }

  static String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .trim();

  /// Same normalisation used by search: no diacritics, unified alef/ya/ta marbuta.
  static String normalizeText(String value) =>
      _normalize(value).replaceAll(RegExp(r'\s+'), ' ');

  static Map<String, int> countByType(List<Map<String, dynamic>> nodes) => {
        for (final type in nodeTypes)
          type: nodes
              .where((e) => e['type'] == type && e['archived'] != true)
              .length,
      };

  static String exportBundle(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links) {
    final errors = validateAll(nodes, links);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return const JsonEncoder.withIndent('  ').convert({
      'schemaVersion': schemaVersion,
      'kind': 'smart_horizons_academy_curriculum',
      'nodes': nodes.map((node) {
        final copy = Map<String, dynamic>.from(node);
        final seconds = copy['durationSeconds'];
        if (seconds is int && seconds > 0) {
          copy['durationMinutes'] = (seconds + 59) ~/ 60;
        } else if (copy['durationMinutes'] is int &&
            (copy['durationMinutes'] as int) > 0) {
          copy['durationSeconds'] = (copy['durationMinutes'] as int) * 60;
        }
        return copy;
      }).toList(),
      'links': links,
    });
  }

  static AcademyImport readBundle(String source,
      {int maxChars = 4 * 1024 * 1024}) {
    if (source.length > maxChars) {
      throw const FormatException('حجم ملف الاستيراد كبير جداً');
    }
    final raw = jsonDecode(source);
    if (raw is! Map ||
        raw['kind'] != 'smart_horizons_academy_curriculum' ||
        raw['schemaVersion'] != schemaVersion ||
        raw['nodes'] is! List ||
        raw['links'] is! List) {
      throw const FormatException(
          'صيغة منهج غير مدعومة؛ استخدم تصدير الاستوديو');
    }
    final nodes = <Map<String, dynamic>>[];
    final links = <Map<String, dynamic>>[];
    for (final row in raw['nodes'] as List) {
      if (row is! Map) throw const FormatException('سجل منهج غير صالح');
      final node = Map<String, dynamic>.from(row);
      if (node['durationSeconds'] == null &&
          node['durationMinutes'] is int &&
          (node['durationMinutes'] as int) > 0) {
        node['durationSeconds'] = (node['durationMinutes'] as int) * 60;
      }
      if (node['durationSeconds'] is int &&
          (node['durationSeconds'] as int) > 0) {
        node['durationMinutes'] = ((node['durationSeconds'] as int) + 59) ~/ 60;
      }
      nodes.add(node);
    }
    for (final row in raw['links'] as List) {
      if (row is! Map) throw const FormatException('رابط غير صالح');
      links.add(Map<String, dynamic>.from(row));
    }
    final issues = validateAll(nodes, links);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return AcademyImport(nodes: nodes, links: links);
  }

  /// Preview duplicate IDs with differing content before an offline merge.
  /// Existing local records always take precedence; a conflicting ID must
  /// never be presented as a successfully imported new curriculum entry.
  static CurriculumImportPreview previewMerge(
      AcademyImport local, AcademyImport incoming) {
    final localNodeById = {for (final n in local.nodes) n['id']: n};
    final localLinkById = {for (final l in local.links) l['id']: l};
    final changedNodes = <String>[];
    final changedLinks = <String>[];
    var identicalNodes = 0, identicalLinks = 0, newNodes = 0, newLinks = 0;
    for (final n in incoming.nodes) {
      final old = localNodeById[n['id']];
      if (old == null) {
        newNodes++;
        continue;
      }
      // Compare every persisted field (including department links, objectives,
      // capacities and dynamic metadata), not just the original nine-level
      // summary. No nested change may be mislabeled as an identical import.
      final keys = {...old.keys, ...n.keys}..remove('updatedAt');
      if (keys.any((key) => jsonEncode(old[key]) != jsonEncode(n[key]))) {
        changedNodes.add(n['id'].toString());
      } else {
        identicalNodes++;
      }
    }
    for (final l in incoming.links) {
      final old = localLinkById[l['id']];
      if (old == null) {
        newLinks++;
        continue;
      }
      if (old['beforeId'] != l['beforeId'] || old['afterId'] != l['afterId']) {
        changedLinks.add(l['id'].toString());
      } else {
        identicalLinks++;
      }
    }
    return CurriculumImportPreview(
        newNodes: newNodes,
        newLinks: newLinks,
        identicalNodes: identicalNodes,
        identicalLinks: identicalLinks,
        conflictingNodes: List.unmodifiable(changedNodes),
        conflictingLinks: List.unmodifiable(changedLinks));
  }

  /// Add only records with new IDs; never silently replace existing work.
  static AcademyImport merge(AcademyImport local, AcademyImport incoming) {
    final nodeIds = local.nodes.map((e) => e['id']).toSet();
    final linkIds = local.links.map((e) => e['id']).toSet();
    final merged = AcademyImport(nodes: [
      ...local.nodes,
      ...incoming.nodes.where((e) => !nodeIds.contains(e['id'])),
    ], links: [
      ...local.links,
      ...incoming.links.where((e) => !linkIds.contains(e['id'])),
    ]);
    final issues = validateAll(merged.nodes, merged.links);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return merged;
  }
}

class AcademyImport {
  const AcademyImport({required this.nodes, required this.links});
  final List<Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> links;
}

class CurriculumImportPreview {
  const CurriculumImportPreview(
      {required this.newNodes,
      required this.newLinks,
      required this.identicalNodes,
      required this.identicalLinks,
      required this.conflictingNodes,
      required this.conflictingLinks});
  final int newNodes, newLinks, identicalNodes, identicalLinks;
  final List<String> conflictingNodes, conflictingLinks;
}
