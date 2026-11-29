/// Portable, validated preferences for catalog navigation.
class CatalogPreferences {
  static const key = 'catalog_nav_preferences_v359';
  static const id = 'nav_preferences';

  static List<String> validate(List<Map<String, dynamic>> records) {
    if (records.isEmpty) return const [];
    if (records.length != 1 ||
        records.first['id'] != id ||
        records.first['title'] is! String ||
        records.first['favorites'] is! List) {
      return ['تفضيلات التنقل غير صالحة'];
    }
    final favorites = records.first['favorites'] as List;
    if (favorites.length > 200 ||
        favorites.any(
            (item) => item is! String || item.isEmpty || item.length > 90)) {
      return ['قائمة الأقسام المفضلة غير صالحة'];
    }
    if (favorites.toSet().length != favorites.length) return ['مفضلات مكررة'];
    return const [];
  }

  static Set<String> favorites(List<Map<String, dynamic>> records) =>
      validate(records).isEmpty && records.isNotEmpty
          ? (records.first['favorites'] as List).cast<String>().toSet()
          : <String>{};
  static List<Map<String, dynamic>> encode(Set<String> favorites) => [
        {
          'id': id,
          'title': 'اختصارات التنقل المفضلة',
          'favorites': (favorites.toList()..sort())
        },
      ];
}
