class KnowledgePrivateDraftItem {
  const KnowledgePrivateDraftItem(
      this.id, this.version, this.baseRevision, this.updatedAtMs);
  final String id;
  final int version, baseRevision, updatedAtMs;
  static bool validId(Object? value) =>
      value is String &&
      value.isNotEmpty &&
      value.length <= 128 &&
      value.trim() == value &&
      !value.contains(RegExp(r'[/\x00-\x1f\x7f]')) &&
      value != '.' &&
      value != '..' &&
      !RegExp(r'^__.*__$').hasMatch(value);
  factory KnowledgePrivateDraftItem.parse(Object? raw) {
    if (raw is! Map ||
        !validId(raw['id']) ||
        raw['version'] is! int ||
        raw['version'] < 1 ||
        raw['baseRevision'] is! int ||
        raw['baseRevision'] < 1 ||
        raw['updatedAtMs'] is! int ||
        raw['updatedAtMs'] < 0 ||
        raw['updatedAtMs'] > 8640000000000000) {
      throw const FormatException('Invalid private draft metadata');
    }
    return KnowledgePrivateDraftItem(raw['id'] as String, raw['version'] as int,
        raw['baseRevision'] as int, raw['updatedAtMs'] as int);
  }
}

class KnowledgePrivateDraftPage {
  const KnowledgePrivateDraftPage(this.items, this.nextCursor);
  final List<KnowledgePrivateDraftItem> items;
  final String? nextCursor;
  factory KnowledgePrivateDraftPage.parse(Object? raw) {
    if (raw is! Map ||
        raw['items'] is! List ||
        !raw.containsKey('nextCursor') ||
        raw['nextCursor'] != null &&
            !KnowledgePrivateDraftItem.validId(raw['nextCursor'])) {
      throw const FormatException('Invalid private draft page');
    }
    final list = raw['items'] as List;
    if (list.length > 25) throw const FormatException('Invalid page size');
    final items = list.map(KnowledgePrivateDraftItem.parse).toList(),
        next = raw['nextCursor'] as String?;
    if (items.map((r) => r.id).toSet().length != items.length ||
        next != null && (items.isEmpty || next != items.last.id)) {
      throw const FormatException('Invalid draft cursor');
    }
    return KnowledgePrivateDraftPage(List.unmodifiable(items), next);
  }
}
