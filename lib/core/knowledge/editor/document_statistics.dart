import 'dart:convert';
import 'document_outline.dart';

class DocumentStatistics {
  const DocumentStatistics(
      {required this.words,
      required this.characters,
      required this.bytes,
      required this.lines,
      required this.headings});
  final int words, characters, bytes, lines, headings;
  factory DocumentStatistics.fromText(String text) => DocumentStatistics(
      words: RegExp(r'\S+').allMatches(text).length,
      characters: text.runes.length,
      bytes: utf8.encode(text).length,
      lines: text.isEmpty ? 0 : '\n'.allMatches(text).length + 1,
      headings: DocumentOutline.parse(text).length);
}
