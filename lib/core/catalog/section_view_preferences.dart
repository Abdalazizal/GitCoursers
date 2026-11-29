/// Personal presentation settings for all 32 catalog sections and any local
/// custom section. Unlike SectionStyle in the catalog, these preferences do
/// not modify shared names, access rules, permissions or curriculum records.
class SectionViewOptions {
  const SectionViewOptions(
      {this.layout = 'inherit',
      this.density = 'inherit',
      this.columns = 0,
      this.showDetails = true,
      this.showSearch = true,
      this.showMap = true,
      this.animateCards = false,
      this.cardShape = 'rounded',
      this.sortOrder = 'catalog',
      this.showHero = true});

  final String layout;
  final String density;

  /// 0 follows the section catalog; values 1..4 are responsive maxima.
  final int columns;
  final bool showHero;
  final bool showDetails;

  /// Cosmetic, backwards-compatible preferences for the section workspace.
  final bool showSearch, showMap, animateCards;
  final String cardShape, sortOrder;

  bool sameAs(SectionViewOptions other) =>
      layout == other.layout &&
      density == other.density &&
      columns == other.columns &&
      showDetails == other.showDetails &&
      showSearch == other.showSearch &&
      showMap == other.showMap &&
      showHero == other.showHero &&
      animateCards == other.animateCards &&
      cardShape == other.cardShape &&
      sortOrder == other.sortOrder;

  SectionViewOptions copyWith(
          {String? layout,
          String? density,
          int? columns,
          bool? showDetails,
          bool? showSearch,
          bool? showMap,
          bool? animateCards,
          bool? showHero,
          String? cardShape,
          String? sortOrder}) =>
      SectionViewOptions(
          layout: layout ?? this.layout,
          density: density ?? this.density,
          columns: columns ?? this.columns,
          showDetails: showDetails ?? this.showDetails,
          showSearch: showSearch ?? this.showSearch,
          showMap: showMap ?? this.showMap,
          animateCards: animateCards ?? this.animateCards,
          showHero: showHero ?? this.showHero,
          cardShape: cardShape ?? this.cardShape,
          sortOrder: sortOrder ?? this.sortOrder);
}

class SectionViewPreferences {
  const SectionViewPreferences._();
  static const key = 'section_view_preferences_v1';
  static const layoutModes = {'inherit', 'grid', 'list'};
  static const densities = {'inherit', 'airy', 'balanced', 'compact', 'ultra'};
  static const shapes = {'rounded', 'soft', 'square'};
  static const sorts = {'catalog', 'title', 'reverse'};
  static const maxSections = 256;
  static final RegExp _sectionId = RegExp(r'^section_\d{2}$');
  static final RegExp _customId = RegExp(r'^custom_\d{1,24}$');

  static bool validId(String value) =>
      _sectionId.hasMatch(value) || _customId.hasMatch(value);

  static List<String> validate(List<Map<String, dynamic>> rows) {
    final errors = <String>[];
    final seen = <String>{};
    if (rows.length > maxSections) errors.add('عدد تخصيصات الأقسام تجاوز الحد');
    for (final row in rows) {
      final id = row['id'];
      if (id is! String ||
          !validId(id) ||
          !seen.add(id) ||
          row.keys.any((key) => !{
                'id',
                'layout',
                'density',
                'columns',
                'showDetails',
                'showSearch',
                'showMap',
                'showHero',
                'animateCards',
                'cardShape',
                'sortOrder'
              }.contains(key)) ||
          !layoutModes.contains(row['layout']) ||
          !densities.contains(row['density']) ||
          row['columns'] is! int ||
          (row['columns'] as int) < 0 ||
          (row['columns'] as int) > 4 ||
          row['showDetails'] is! bool ||
          (row.containsKey('showSearch') && row['showSearch'] is! bool) ||
          (row.containsKey('showMap') && row['showMap'] is! bool) ||
          (row.containsKey('showHero') && row['showHero'] is! bool) ||
          (row.containsKey('animateCards') && row['animateCards'] is! bool) ||
          (row.containsKey('cardShape') &&
              !shapes.contains(row['cardShape'])) ||
          (row.containsKey('sortOrder') && !sorts.contains(row['sortOrder']))) {
        errors.add('تخصيص قسم غير صالح: $id');
      }
    }
    return errors;
  }

  static SectionViewOptions read(List<Map<String, dynamic>> rows, String id) {
    if (!validId(id)) throw const FormatException('معرّف قسم غير صالح');
    final issues = validate(rows);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    for (final row in rows) {
      if (row['id'] == id) {
        return SectionViewOptions(
            layout: row['layout'] as String,
            density: row['density'] as String,
            columns: row['columns'] as int,
            showDetails: row['showDetails'] as bool,
            showSearch: row['showSearch'] as bool? ?? true,
            showMap: row['showMap'] as bool? ?? true,
            showHero: row['showHero'] as bool? ?? true,
            animateCards: row['animateCards'] as bool? ?? false,
            cardShape: row['cardShape'] as String? ?? 'rounded',
            sortOrder: row['sortOrder'] as String? ?? 'catalog');
      }
    }
    return const SectionViewOptions();
  }

  static List<Map<String, dynamic>> upsert(
      List<Map<String, dynamic>> rows, String id, SectionViewOptions options) {
    read(rows, id);
    final next = <Map<String, dynamic>>[
      for (final row in rows)
        if (row['id'] != id) row,
      {
        'id': id,
        'layout': options.layout,
        'density': options.density,
        'columns': options.columns,
        'showDetails': options.showDetails,
        'showSearch': options.showSearch,
        'showMap': options.showMap,
        'showHero': options.showHero,
        'animateCards': options.animateCards,
        'cardShape': options.cardShape,
        'sortOrder': options.sortOrder
      },
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  static List<Map<String, dynamic>> without(
      List<Map<String, dynamic>> rows, String id) {
    read(rows, id);
    return [
      for (final row in rows)
        if (row['id'] != id) row
    ];
  }
}
