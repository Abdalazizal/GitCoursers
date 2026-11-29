/// Keeps the navigation catalogue stable across shell rebuilds. The repository
/// supplies a new list when edited/reloaded, which invalidates this cache.
/// This class does not own or modify user data.
class HomeCatalogCache {
  List<Map<String, dynamic>>? _source;
  List<Map<String, dynamic>> _visible = const [];

  List<Map<String, dynamic>> visible(List<Map<String, dynamic>> raw) {
    if (identical(raw, _source)) return _visible;
    _source = raw;
    _visible = raw.where((e) => e['enabled'] != false).toList()
      ..sort((a, b) => ((a['order'] as num?)?.toInt() ?? 0)
          .compareTo((b['order'] as num?)?.toInt() ?? 0));
    return _visible;
  }
}
