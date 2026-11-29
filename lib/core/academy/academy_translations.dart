/// Optional translations of an academy title. The Arabic title stays the
/// primary field; a translation only adds a label in another language.
class AcademyTranslations {
  static const languages = <String>{'ar', 'en'};
  static const maxLength = 180;

  /// Keeps only supported languages with a trimmed, non-empty value of at most 180 characters.
  static Map<String, String> clean(Object? raw) {
    if (raw is! Map) return {};
    final result = <String, String>{};
    raw.forEach((key, value) {
      if (key is! String || !languages.contains(key) || value is! String) {
        return;
      }
      final text = value.trim();
      if (text.isNotEmpty && text.length <= maxLength) result[key] = text;
    });
    return result;
  }

  /// Title in [language] when a translation exists, otherwise the primary title.
  static String displayTitle(Map<String, dynamic> node, String language) {
    final translated = clean(node['translations'])[language];
    return translated ?? node['title']?.toString() ?? '';
  }

  /// Returns the translations with an English label set or removed.
  static Map<String, String> withEnglish(Object? raw, String english) {
    final next = {...clean(raw)};
    final text = english.trim();
    if (text.isEmpty) {
      next.remove('en');
    } else {
      if (text.length > maxLength) {
        throw const FormatException('الترجمة أطول من 180 حرفاً');
      }
      next['en'] = text;
    }
    return next;
  }
}
