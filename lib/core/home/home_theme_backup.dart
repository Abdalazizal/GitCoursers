/// Portable theme snapshots are records (not raw strings), so they can travel
/// with the existing workspace backup and optional cloud synchronization.
class HomeThemeBackup {
  static const key = 'home_theme_snapshot_v1';
  static List<String> validate(List<Map<String, dynamic>> records) {
    if (records.length > 1) return ['يمكن حفظ سمة واحدة فقط'];
    if (records.isEmpty) return const [];
    final r = records.first;
    if (r['id'] != 'appearance' || r['title'] is! String) {
      return ['معرف سمة غير صالح'];
    }
    for (final field in const [
      'seed',
      'accent',
      'background',
      'surface',
      'textColor',
      'headingColor',
      'buttonColor',
      'borderColor',
      'iconColor',
      'progressColor',
      'navigationColor',
      'navigationTextColor',
      'headerColor',
      'headerTextColor',
    ]) {
      final value = r[field];
      if (value != null && (value is! int || value < 0 || value > 0xFFFFFFFF)) {
        return ['قيمة لون غير صالحة: $field'];
      }
    }
    if (r['mode'] != null && !['light', 'dark', 'system'].contains(r['mode'])) {
      return ['وضع عرض غير صالح'];
    }
    final font = r['fontScale'];
    if (font != null && (font is! num || font < .85 || font > 1.3)) {
      return ['مقياس خط غير صالح'];
    }
    final radius = r['radius'];
    if (radius != null && (radius is! num || radius < 8 || radius > 30)) {
      return ['تدوير البطاقات غير صالح'];
    }
    final named = r['savedThemes'];
    if (named != null) {
      if (named is! Map || named.length > 8) {
        return ['عدد التصميمات الخاصة غير صالح'];
      }
      for (final entry in named.entries) {
        final key = entry.key;
        final value = entry.value;
        if (key is! String ||
            key.trim().isEmpty ||
            key.length > 40 ||
            value is! Map) {
          return ['اسم أو بيانات تصميم خاص غير صالحة'];
        }
        final colors = <String>[
          'seed',
          'accent',
          'background',
          'surface',
          'textColor',
          'headingColor',
          'buttonColor',
          'borderColor',
          'iconColor',
          'progressColor',
          'navigationColor',
          'navigationTextColor',
          'headerColor',
          'headerTextColor'
        ];
        for (final role in colors) {
          final color = value[role];
          if ((role == 'seed' && color is! int) ||
              (color != null &&
                  (color is! int || color < 0 || color > 0xFFFFFFFF))) {
            return ['لون غير صالح في التصميم: $key'];
          }
        }
        final f = value['fontScale'];
        final corner = value['radius'];
        if (f is! num ||
            f < .85 ||
            f > 1.3 ||
            corner is! num ||
            corner < 8 ||
            corner > 30 ||
            !['light', 'dark', 'system'].contains(value['mode']) ||
            value['motion'] is! bool ||
            value['glass'] is! bool) {
          return ['خيارات تصميم خاص غير صالحة: $key'];
        }
      }
    }
    return const [];
  }
}
