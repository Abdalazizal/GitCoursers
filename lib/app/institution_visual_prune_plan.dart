class InstitutionVisualPrunePlan {
  const InstitutionVisualPrunePlan(
      this.currentRevision, this.revisions, this.approval, this.deleted);
  final int currentRevision, deleted;
  final List<int> revisions;
  final String approval;
  factory InstitutionVisualPrunePlan.parse(Object? raw,
      {required int current,
      required Set<int> selected,
      required bool committed}) {
    if (raw is! Map ||
        raw.length != 4 ||
        raw['currentRevision'] != current ||
        raw['revisions'] is! List ||
        raw['approval'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(raw['approval'] as String) ||
        raw['deleted'] != (committed ? selected.length : 0)) {
      throw const FormatException('Invalid pruning report');
    }
    final list = raw['revisions'] as List;
    if (list.isEmpty ||
        list.length > 20 ||
        list.length != selected.length ||
        list.any((v) =>
            v is! int || v < 1 || v >= current || !selected.contains(v)) ||
        list.toSet().length != list.length) {
      throw const FormatException('Invalid revision selection');
    }
    final ids = list.cast<int>();
    for (var i = 1; i < ids.length; i++) {
      if (ids[i] <= ids[i - 1]) {
        throw const FormatException('Invalid revision order');
      }
    }
    return InstitutionVisualPrunePlan(current, List.unmodifiable(ids),
        raw['approval'] as String, raw['deleted'] as int);
  }
}
