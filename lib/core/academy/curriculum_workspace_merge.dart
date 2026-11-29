import 'dart:convert';
import 'academy_curriculum.dart';

/// Three-way reconciliation for PRIVATE AUTHORING WORKSPACES, never the
/// reviewed/published institutional catalog. Explicit conflict choices are
/// required when both sides edited or removed the same record differently.
class CurriculumMergeResult {
  const CurriculumMergeResult(this.bundle, this.conflicts, this.issues);
  final AcademyImport bundle;
  final List<String> conflicts;
  final List<String> issues;
  bool get safe => conflicts.isEmpty && issues.isEmpty;
}

class CurriculumWorkspaceMerge {
  static Object? stable(Object? obj) {
    if (obj is List) return obj.map(stable).toList();
    if (obj is Map) {
      final keys = obj.keys.map((k) => k.toString()).toList()..sort();
      return <String, dynamic>{for (final k in keys) k: stable(obj[k])};
    }
    return obj;
  }

  static bool equal(Object? a, Object? b) =>
      jsonEncode(stable(a)) == jsonEncode(stable(b));
  static CurriculumMergeResult merge(
      AcademyImport base, AcademyImport local, AcademyImport remote,
      {Map<String, String> choices = const {}}) {
    final conflicts = <String>[], issues = <String>[];
    List<Map<String, dynamic>> combine(
        String scope,
        List<Map<String, dynamic>> b,
        List<Map<String, dynamic>> l,
        List<Map<String, dynamic>> r) {
      final bm = {for (final x in b) x['id'].toString(): x};
      final lm = {for (final x in l) x['id'].toString(): x};
      final rm = {for (final x in r) x['id'].toString(): x};
      final keys = {...bm.keys, ...lm.keys, ...rm.keys}.toList()..sort();
      final out = <Map<String, dynamic>>[];
      for (final id in keys) {
        final before = bm[id], ours = lm[id], theirs = rm[id];
        final oursChanged = !equal(ours, before),
            theirsChanged = !equal(theirs, before);
        Map<String, dynamic>? chosen;
        if (!oursChanged) {
          chosen = theirs;
        } else if (!theirsChanged || equal(ours, theirs)) {
          chosen = ours;
        } else {
          final key = '$scope:$id', selection = choices[key];
          if (selection == 'local') {
            chosen = ours;
          } else if (selection == 'cloud') {
            chosen = theirs;
          } else {
            conflicts.add(key);
            chosen = ours;
          }
        }
        if (chosen != null) out.add(Map<String, dynamic>.from(chosen));
      }
      return out;
    }

    final result = AcademyImport(
        nodes: combine('node', base.nodes, local.nodes, remote.nodes),
        links: combine('link', base.links, local.links, remote.links));
    if (conflicts.isEmpty) {
      issues.addAll(AcademyCurriculum.validateAll(result.nodes, result.links));
    }
    return CurriculumMergeResult(result, conflicts, issues);
  }
}
