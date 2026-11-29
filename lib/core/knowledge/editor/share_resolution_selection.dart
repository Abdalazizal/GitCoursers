import '../knowledge_share_resolution_plan.dart';

/// Local choices only. Never generates an approval or performs a server write.
class ShareResolutionSelection {
  static List<ShareResolutionConflict> filtered(
          List<ShareResolutionConflict> rows,
          Map<String, String> choices,
          String filter) =>
      rows
          .where((r) => switch (filter) {
                'unresolved' => !choices.containsKey(r.id),
                'resolved' => choices.containsKey(r.id),
                'title' => r.kind == 'title',
                'body' => r.kind == 'body',
                _ => true
              })
          .toList();
  static Map<String, String> chooseMissing(List<ShareResolutionConflict> rows,
      Map<String, String> choices, String side) {
    if (!ShareResolutionConflict.choices.contains(side)) {
      throw const FormatException('Invalid side');
    }
    final ids = rows.map((r) => r.id).toSet();
    if (ids.length != rows.length ||
        choices.entries.any((e) =>
            !ids.contains(e.key) ||
            !ShareResolutionConflict.choices.contains(e.value))) {
      throw const FormatException('Invalid selection');
    }
    return {
      ...choices,
      for (final r in rows)
        if (!choices.containsKey(r.id)) r.id: side
    };
  }
}
