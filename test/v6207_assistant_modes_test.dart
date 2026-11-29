import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/academy/assistant/assistant_result_model.dart';
import 'package:smart_horizons_academy/features/academy/assistant/assistant_result_panel.dart';

const _source = {
  'id': 'B1P1',
  'title': 'المبدأ الأساسي',
  'paragraph': 1,
  'excerpt': 'المبدأ الأساسي يستخدم الأمثلة.'
};
const _quota = {'used': 1, 'limit': 8, 'dayUtc': '2026-11-22'};

void main() {
  test('local summary keeps its extract lines and mode', () {
    final r = AssistantResultModel.fromMap({
      'scope': 'published_lesson_source_search',
      'mode': 'summarize',
      'sources': [_source],
      'quota': _quota,
      'extract': ['المبدأ الأساسي يستخدم الأمثلة. [B1P1]'],
    }, local: true);
    expect(r.mode, 'summarize');
    expect(r.extract, hasLength(1));
    expect(r.prompts, isEmpty);
  });

  test('older servers without a mode are read as a question', () {
    final r = AssistantResultModel.fromMap({
      'scope': 'generated_assistance_not_verified_academic_evidence',
      'answer': 'نص [B1P1]',
      'sources': [_source],
      'quota': _quota,
    }, local: false);
    expect(r.mode, 'ask');
  });

  test('unknown modes and malformed lines are rejected', () {
    Map<String, Object> base(Map<String, Object> extra) => {
          'scope': 'published_lesson_source_search',
          'sources': [_source],
          'quota': _quota,
          ...extra
        };
    expect(
        () =>
            AssistantResultModel.fromMap(base({'mode': 'grade'}), local: true),
        throwsFormatException);
    expect(
        () => AssistantResultModel.fromMap(
            base({
              'mode': 'practice',
              'prompts': [1, 2]
            }),
            local: true),
        throwsFormatException);
  });

  testWidgets('practice prompts and generated summary headings render',
      (tester) async {
    final local = AssistantResultModel.fromMap({
      'scope': 'published_lesson_source_search',
      'mode': 'practice',
      'sources': [_source],
      'quota': _quota,
      'prompts': ['ما الفكرة الأساسية في «المبدأ الأساسي»؟'],
    }, local: true);
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
                body: SingleChildScrollView(
                    child: AssistantResultPanel(result: local))))));
    expect(find.textContaining('أسئلة مراجعة ذاتية'), findsOneWidget);
    expect(find.textContaining('1. ما الفكرة الأساسية'), findsOneWidget);

    final generated = AssistantResultModel.fromMap({
      'scope': 'generated_assistance_not_verified_academic_evidence',
      'mode': 'summarize',
      'answer': 'النقطة الأولى [B1P1]',
      'sources': [_source],
      'quota': _quota,
    }, local: false);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: AssistantResultPanel(result: generated)))));
    expect(find.text('ملخص مولد للدرس — يحتاج مراجعة'), findsOneWidget);
  });
}
