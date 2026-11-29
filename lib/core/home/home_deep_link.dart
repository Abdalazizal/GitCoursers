/// Stable, intentionally small deep-link surface for the first phase.
/// No arbitrary widget/routes or user-provided external URLs are executed.
class HomeDeepLink {
  static String? section(Map<String, String> params) {
    final id = params['section'];
    if (id == null || !RegExp(r'^section_(0[1-9]|1[0-5])$').hasMatch(id)) {
      return null;
    }
    return id;
  }

  /// Only the eight stable Home submodules are authorized by this router.
  /// The UI must additionally check that the catalog entry is enabled.
  static String? homeChild(Map<String, String> params) {
    if (section(params) != 'section_01') return null;
    final id = params['child'];
    return id != null && RegExp(r'^section_01_item_0[1-8]$').hasMatch(id)
        ? id
        : null;
  }
}
