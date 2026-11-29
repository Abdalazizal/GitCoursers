/// Encodes untrusted spreadsheet text without dropping any characters. All
/// cells are quoted and formula-like prefixes are neutralized with an apostrophe.
class SafeCsv {
  SafeCsv._();
  static final _formula = RegExp(
      r'^[\s\x00-\x20\x7f\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]*[=+\-@＝＋－＠]');
  static final _control = RegExp(r'^[\x00-\x1f\x7f]');
  static String cell(Object? value, {bool singleLine = false}) {
    var text = (value ?? '').toString();
    if (singleLine) text = text.replaceAll('\r', ' ').replaceAll('\n', ' ');
    if (_formula.hasMatch(text) || _control.hasMatch(text)) text = "'$text";
    return '"${text.replaceAll('"', '""')}"';
  }
}
