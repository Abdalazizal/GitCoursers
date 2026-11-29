/// Upper bounds for free-text input (V6.207 screen review).
///
/// Every text field is bounded so a paste cannot write megabytes into a
/// record or freeze a list. The bounds sit above every model and server limit
/// (titles 120–300, discussion 1500, notes 8000), so they never block valid
/// input; specific limits keep their own `maxLength` where they show a counter.
abstract final class TextLimits {
  /// Single-line fields: titles, names, identifiers, search, email.
  static const short = 500;

  /// Multi-line fields: descriptions, notes, answers, messages.
  static const long = 20000;

  /// Bulk data pasted on purpose: JSON/CSV/ICS imports and backups.
  static const bulk = 2000000;
}
