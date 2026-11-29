import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_share.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

Map<String, dynamic> doc() => {
      ...KnowledgeStudio.create(
          id: 'd1',
          title: 'ملخص',
          markdown: 'نص',
          folder: 'عام/رياضيات',
          tags: ['جبر'],
          sourceRef: 'كتاب',
          now: DateTime.utc(2026, 1, 1)),
      'version': 2,
    };

void main() {
  test('terms are split on commas, trimmed, and checked for length and count',
      () {
    expect(
        KnowledgeShare.parseTerms('رياضيات، فيزياء , '), ['رياضيات', 'فيزياء']);
    expect(() => KnowledgeShare.parseTerms('أ'), throwsFormatException);
    expect(() => KnowledgeShare.parseTerms(List.filled(11, 'ab').join(',')),
        throwsFormatException);
    expect(KnowledgeShare.parseTerms(''), isEmpty);
  });

  test('redaction replaces every exact occurrence, ignoring diacritics', () {
    expect(KnowledgeShare.redactText('مدرسة الرياضيات والمدرسة', ['مدرسه']),
        '[مُنقَّح] الرياضيات وال[مُنقَّح]');
  });

  test('overlapping occurrences are merged into one marker', () {
    // Matching is by substring (like search): 'كتاب' and the overlapping 'تاب'
    // merge into one marker; the article 'ال' is outside the term.
    expect(KnowledgeShare.redactText('كتاب الكتاب', ['كتاب', 'تاب']),
        '[مُنقَّح] ال[مُنقَّح]');
    expect(KnowledgeShare.redactText('كتاب', ['كتاب', 'تاب']), '[مُنقَّح]');
    expect(KnowledgeShare.redactText('نص', []), 'نص');
  });

  test('the Markdown copy keeps every field unless it is redacted', () {
    final full = KnowledgeShare.viewMarkdown(doc());
    expect(full, contains('كتاب'));
    expect(full, contains('جبر'));
    expect(full, contains('المجلد: عام/رياضيات'));
    expect(full, contains('الإصدار: 2'));
    final hidden = KnowledgeShare.viewMarkdown(doc(),
        redact: {'source', 'tags', 'folder', 'dates', 'history'});
    expect(hidden, isNot(contains('كتاب')));
    expect(hidden, isNot(contains('جبر')));
    expect(hidden, isNot(contains('عام')));
    expect(hidden, isNot(contains('2026-01-01')));
    expect(hidden, isNot(contains('الإصدار')));
    expect(hidden, contains('نص'));
    expect(hidden, contains(KnowledgeShare.notice));
  });

  test('terms are hidden in the title and the body of the Markdown copy', () {
    final out = KnowledgeShare.viewMarkdown(doc(), terms: ['نص']);
    expect(out, contains('\n[مُنقَّح]\n'));
    expect(out, isNot(contains('\nنص\n')));
    expect(out, contains('# ملخص'));
  });

  test(
      'the JSON copy is read-only, omits the internal id, and applies the same redaction',
      () {
    final map = jsonDecode(KnowledgeShare.viewJson(doc(),
        redact: {'source', 'folder'}, terms: ['نص'])) as Map<String, dynamic>;
    expect(map['format'], KnowledgeShare.format);
    expect(map['readOnly'], isTrue);
    expect(map.containsKey('id'), isFalse);
    expect(map.containsKey('source'), isFalse);
    expect(map.containsKey('folder'), isFalse);
    expect(map['markdown'], '[مُنقَّح]');
    expect(map['tags'], ['جبر']);
  });

  test('unknown redaction keys are reported', () {
    expect(KnowledgeShare.validateRedact({'source', 'مجهول'}), isNotEmpty);
    expect(KnowledgeShare.validateRedact({'source'}), isEmpty);
  });

  test('a newline in the summary counts as a space for multi-word matches', () {
    expect(KnowledgeShare.redactText('كتاب\nالمدرسة', ['كتاب المدرسة']),
        '[مُنقَّح]');
  });
}
