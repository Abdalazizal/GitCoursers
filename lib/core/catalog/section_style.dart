/// Backward-compatible per-section design metadata. Stored within catalog
/// records, so normal backups retain it without a new collection.
class SectionStyle {
  static const layouts = ['grid', 'list'];
  static const densities = ['airy', 'balanced', 'compact', 'ultra'];
  static const cards = ['soft', 'outlined', 'tinted'];
  static const headers = ['gradient', 'solid', 'subtle'];
  static const columns = [0, 1, 2, 3, 4];
  static const corners = [8, 12, 16, 20, 24, 28, 32];
  static const iconSizes = [18, 20, 24, 28, 32];
  static const paddings = [8, 12, 16, 20, 24];
  static const textScales = [0.9, 1.0, 1.1, 1.2];
  static String label(String value) =>
      const <String, String>{
        'grid': 'شبكة بطاقات',
        'list': 'قائمة تفصيلية',
        'airy': 'مريح',
        'balanced': 'متوازن',
        'compact': 'مدمج',
        'ultra': 'فائق الكثافة',
        'soft': 'ناعم فاخر',
        'outlined': 'إطارات واضحة',
        'tinted': 'بطاقات ملونة',
        'gradient': 'تدرج أنيق',
        'solid': 'لون موحد',
        'subtle': 'هادئ',
      }[value] ??
      value;

  static String select(Object? raw, List<String> allowed, String fallback) =>
      raw is String && allowed.contains(raw) ? raw : fallback;
  static int columnCount(Object? raw) =>
      raw is int && columns.contains(raw) ? raw : 0;
  static T safeChoice<T>(Object? value, List<T> choices, T defaultValue) =>
      choices.contains(value) ? value as T : defaultValue;

  static String? color(Object? raw) {
    final value = raw?.toString().replaceFirst('#', '').trim();
    return value != null && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)
        ? value.toUpperCase()
        : null;
  }

  static Map<String, dynamic> normalize(Map<String, dynamic> raw) => {
        'layout': select(raw['layout'], layouts, 'grid'),
        'density': select(raw['density'], densities, 'balanced'),
        'cardStyle': select(raw['cardStyle'], cards, 'soft'),
        'headerStyle': select(raw['headerStyle'], headers, 'gradient'),
        'columns': columnCount(raw['columns']),
        'cornerRadius': safeChoice(raw['cornerRadius'], corners, 20),
        'iconSize': safeChoice(raw['iconSize'], iconSizes, 24),
        'cardPadding': safeChoice(raw['cardPadding'], paddings, 16),
        'textScale': safeChoice(
            raw['textScale'] is num
                ? (raw['textScale'] as num).toDouble()
                : null,
            textScales,
            1.0),
        if (color(raw['secondaryColor']) != null)
          'secondaryColor': color(raw['secondaryColor']),
      };
  static Map<String, dynamic> copy(
          Map<String, dynamic> target, Map<String, dynamic> source) =>
      {...target, ...normalize(source)};
  static int effectiveColumns(double width, Object? choice) {
    final requested = columnCount(choice);
    final automatic = width >= 1180
        ? 4
        : width >= 900
            ? 3
            : width >= 580
                ? 2
                : 1;
    final maxFit = width >= 950
        ? 4
        : width >= 680
            ? 3
            : width >= 440
                ? 2
                : 1;
    return requested == 0 ? automatic : requested.clamp(1, maxFit).toInt();
  }

  static double verticalSpace(String density) => switch (density) {
        'airy' => 18,
        'compact' => 9,
        'ultra' => 6,
        _ => 12,
      };
  static double cardHeight(String density) => switch (density) {
        'airy' => 148,
        'compact' => 104,
        'ultra' => 86,
        _ => 126,
      };
}
