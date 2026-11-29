class AcademyBackfillCleanupPreview {
  final int previewAtMs, skipped;
  final String digest;
  final List<Map<String, dynamic>> items;
  final Map<String, dynamic>? nextCursor;
  const AcademyBackfillCleanupPreview(
      this.previewAtMs, this.skipped, this.digest, this.items, this.nextCursor);
  static bool hash(Object? v) =>
      v is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(v);
  static AcademyBackfillCleanupPreview parse(
      Map<String, dynamic> data, String inst) {
    final at = data['previewAtMs'],
        skip = data['skipped'],
        d = data['digest'],
        rows = data['items'],
        cursor = data['nextCursor'];
    if (data['scope'] != 'institution_backfill_plan_cleanup' ||
        data['institutionId'] != inst ||
        at is! int ||
        at < 1 ||
        skip is! int ||
        skip < 0 ||
        !hash(d) ||
        rows is! List ||
        rows.length + skip > 20 ||
        cursor != null &&
            (cursor is! Map ||
                cursor['id'] is! String ||
                (cursor['id'] as String).isEmpty ||
                (cursor['id'] as String).contains('/') ||
                cursor['expiresAtMs'] is! num)) {
      throw const FormatException('cleanup');
    }
    final items = <Map<String, dynamic>>[];
    for (final x in rows) {
      if (x is! Map ||
          !hash(x['id']) ||
          !hash(x['digest']) ||
          !['ready', 'pending', 'executing', 'complete', 'cancelled', 'capped']
              .contains(x['status']) ||
          x['expiresAtMs'] is! int ||
          x['pages'] is! int) {
        throw const FormatException('cleanup row');
      }
      items
          .add(Map<String, dynamic>.unmodifiable(Map<String, dynamic>.from(x)));
    }
    if (items.map((x) => x['id']).toSet().length != items.length) {
      throw const FormatException('cleanup duplicate');
    }
    return AcademyBackfillCleanupPreview(
        at,
        skip,
        d as String,
        List.unmodifiable(items),
        cursor == null
            ? null
            : Map<String, dynamic>.unmodifiable(
                Map<String, dynamic>.from(cursor as Map)));
  }

  Map<String, dynamic> confirmation(String reason) => {
        'previewAtMs': previewAtMs,
        'digest': digest,
        'reason': reason,
        'items': [
          for (final x in items) {'id': x['id'], 'digest': x['digest']}
        ]
      };
}
