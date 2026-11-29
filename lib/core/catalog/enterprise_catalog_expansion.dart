/// Deterministic, non-destructive upgrade of the catalog from 15/134 to 32/270.
/// The 17 new groups were derived from EXT-01..EXT-17 in the approved
/// encyclopedic specification. The original 134 IDs are immutable.
class EnterpriseCatalogExpansion {
  static const markerKey = 'catalog_extension_v369_applied';
  static const version = '1';

  static List<Map<String, dynamic>> merge(
    List<Map<String, dynamic>> existing,
    List<Map<String, dynamic>> extension,
  ) {
    // Deep clones protect the source catalog and caller-owned maps.
    final result = existing
        .map((section) => {
              ...section,
              'children': (section['children'] as List)
                  .map((child) => Map<String, dynamic>.from(child as Map))
                  .toList(),
            })
        .toList();
    final ids = result.map((section) => section['id'].toString()).toSet();
    for (final candidate in extension) {
      final sectionId = candidate['id'].toString();
      if (ids.add(sectionId)) {
        result.add({
          ...candidate,
          'children': (candidate['children'] as List)
              .map((child) => Map<String, dynamic>.from(child as Map))
              .toList(),
        });
        continue;
      }
      // A previously imported proposal section may have user changes.
      // Add only missing children, never replace any persisted preferences,
      // visibility, colors, descriptions, custom children or user ordering.
      final section = result.firstWhere((entry) => entry['id'] == sectionId);
      final children =
          (section['children'] as List).cast<Map<String, dynamic>>();
      final knownChildren =
          children.map((child) => child['id'].toString()).toSet();
      for (final child in (candidate['children'] as List)) {
        final map = Map<String, dynamic>.from(child as Map);
        if (knownChildren.add(map['id'].toString())) children.add(map);
      }
    }
    return result;
  }
}
