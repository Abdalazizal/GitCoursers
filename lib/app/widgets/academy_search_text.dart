/// Search-only normalization; the original label and stored identifier never
/// change. Arabic accents, tatweel, alef variants, taa marbuta and digit
/// forms are folded. This is the shared normalizer for academy search.
abstract final class AcademySearchText {
  static final _marks = RegExp(r'[\u0640\u064B-\u065F\u0670]');
  static final _alef = RegExp('[أإآٱ]');
  static final _spaces = RegExp(r'\s+');
  static String normalize(String value) {
    var text = value
        .toLowerCase()
        .replaceAll(_marks, '')
        .replaceAll(_alef, 'ا')
        .replaceAll('ى', 'ي')
        // Taa marbuta is commonly typed as haa: 'البرمجه' finds 'البرمجة'.
        .replaceAll('ة', 'ه');
    for (var i = 0; i < 10; i++) {
      text = text
          .replaceAll(String.fromCharCode(0x660 + i), '$i')
          .replaceAll(String.fromCharCode(0x6F0 + i), '$i');
    }
    return text.trim().replaceAll(_spaces, ' ');
  }

  static bool matches(String normalizedLabel, String normalizedQuery) =>
      normalizedQuery.isEmpty ||
      normalizedQuery.split(' ').every(normalizedLabel.contains);
}
