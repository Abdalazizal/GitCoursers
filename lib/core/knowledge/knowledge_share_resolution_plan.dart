import 'dart:convert';

class ShareResolutionConflict {
  const ShareResolutionConflict(this.id, this.kind, this.start, this.end,
      this.base, this.local, this.cloud, this.choice);
  final String id, kind, base, local, cloud;
  final int start, end;
  final String? choice;
  static const choices = ['base', 'local', 'cloud'];
  factory ShareResolutionConflict.parse(Object? raw) {
    if (raw is! Map ||
        raw['id'] is! String ||
        !RegExp(r'^(title|body_[0-9]{1,3})$').hasMatch(raw['id'] as String) ||
        !const ['title', 'body'].contains(raw['kind']) ||
        raw['start'] is! int ||
        raw['end'] is! int ||
        raw['start'] < 0 ||
        raw['end'] < raw['start'] ||
        raw['end'] > 300001 ||
        (raw['choice'] != null && !choices.contains(raw['choice']))) {
      throw const FormatException('Invalid resolution region');
    }
    if ((raw['kind'] == 'title') != (raw['id'] == 'title')) {
      throw const FormatException('Invalid conflict identity');
    }
    for (final key in ['base', 'local', 'cloud']) {
      if (raw[key] is! String ||
          utf8.encode(raw[key] as String).length > 300000) {
        throw const FormatException('Invalid conflict content');
      }
    }
    return ShareResolutionConflict(
        raw['id'] as String,
        raw['kind'] as String,
        raw['start'] as int,
        raw['end'] as int,
        raw['base'] as String,
        raw['local'] as String,
        raw['cloud'] as String,
        raw['choice'] as String?);
  }
  String content(String side) => switch (side) {
        'base' => base,
        'local' => local,
        'cloud' => cloud,
        _ => throw ArgumentError.value(side)
      };
}

class KnowledgeShareResolutionPlan {
  const KnowledgeShareResolutionPlan(this.baseRevision, this.currentRevision,
      this.conflicts, this.title, this.markdown, this.approval);
  final int baseRevision, currentRevision;
  final List<ShareResolutionConflict> conflicts;
  final String? title, markdown, approval;
  bool get ready => approval != null;
  factory KnowledgeShareResolutionPlan.parse(Object? raw,
      {required int base,
      required int current,
      required Map<String, String> choices}) {
    if (raw is! Map ||
        raw['baseRevision'] != base ||
        raw['currentRevision'] != current ||
        !const ['ready', 'needs_choices'].contains(raw['status']) ||
        raw['conflicts'] is! List ||
        (raw['conflicts'] as List).length > 256) {
      throw const FormatException('Invalid resolution plan');
    }
    final rows = (raw['conflicts'] as List)
        .map(ShareResolutionConflict.parse)
        .toList(growable: false);
    final ids = rows.map((r) => r.id).toSet();
    if (ids.length != rows.length ||
        choices.keys.any((k) => !ids.contains(k)) ||
        rows.any((r) => r.choice != choices[r.id])) {
      throw const FormatException('Invalid choices');
    }
    final bytes = rows.fold<int>(
        0,
        (n, r) =>
            n +
            utf8.encode(r.base).length +
            utf8.encode(r.local).length +
            utf8.encode(r.cloud).length);
    if (bytes > 910000) {
      throw const FormatException('Resolution regions too large');
    }
    if (raw['status'] == 'needs_choices') {
      if (raw['approval'] != null ||
          raw['proposed'] != null ||
          rows.every((r) => r.choice != null)) {
        throw const FormatException('Unexpected resolution state');
      }
      return KnowledgeShareResolutionPlan(
          base, current, List.unmodifiable(rows), null, null, null);
    }
    final p = raw['proposed'], a = raw['approval'];
    if (rows.any((r) => r.choice == null) ||
        a is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(a) ||
        p is! Map ||
        p['title'] is! String ||
        (p['title'] as String).trim().isEmpty ||
        (p['title'] as String).length > 180 ||
        p['markdown'] is! String ||
        utf8.encode(p['markdown'] as String).length > 300000) {
      throw const FormatException('Invalid approval');
    }
    return KnowledgeShareResolutionPlan(base, current, List.unmodifiable(rows),
        p['title'] as String, p['markdown'] as String, a);
  }
}
