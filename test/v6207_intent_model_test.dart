import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/ai/intent_model.dart';
import 'package:smart_horizons_academy/features/home/global_command_palette.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final model = IntentModel.fromJson(
      jsonDecode(File(IntentModel.asset).readAsStringSync())
          as Map<String, dynamic>);

  test('normalisation and hashing match the Python trainer exactly', () {
    final probes = (jsonDecode(
            File('test/fixtures/intent_hash_probes.json').readAsStringSync())
        as Map)['probes'] as List;
    for (final p in probes) {
      expect(IntentModel.normalize(p['text'] as String), p['normalized']);
      expect(model.features(p['text'] as String), List<int>.from(p['buckets']),
          reason: p['text'] as String);
    }
  });

  test('top-3 guesses match the trainer on every held-out sentence', () {
    final rows = (jsonDecode(File('tool/ai/evaluation.json').readAsStringSync())
        as Map)['rows'] as List;
    expect(rows, isNotEmpty);
    for (final r in rows) {
      final p = model.probabilities(r['text'] as String);
      final order = List<int>.generate(p.length, (i) => i)
        ..sort((a, b) => p[b].compareTo(p[a]));
      expect([
        for (final i in order.take(3)) model.classes[i]
      ], List<String>.from(r['top3']), reason: r['text'] as String);
    }
  });

  test('reported accuracy comes from sentences it was not trained on', () {
    expect(model.metrics['top3_accuracy'], greaterThanOrEqualTo(.9));
    expect(model.metrics['out_of_scope_rejected'], 1.0);
  });

  test('typical requests and out-of-scope chatter', () {
    expect(model.answer('لخص لي الدرس')?.id, 'section_10_item_03');
    expect(model.answer('ابي اغير كلمة السر')?.id, 'section_14_item_04');
    expect(model.answer('كيف الجو اليوم'), isNull);
    expect(model.answer('   '), isNull);
    expect(model.rank('درجاتي').first.id, 'section_06_item_06');
  });

  testWidgets('the command palette suggests the understood entry',
      (tester) async {
    final sections = <Map<String, dynamic>>[
      {
        'id': 'section_06',
        'title': 'الاختبارات',
        'children': [
          {'id': 'section_06_item_06', 'title': 'النتائج'},
          {'id': 'section_06_item_01', 'title': 'بنك الأسئلة'},
        ]
      },
      {
        'id': 'section_14',
        'title': 'الملف الشخصي',
        // Hidden for this user: the model must never suggest it.
        'children': [
          {'id': 'section_14_item_04', 'title': 'الأمان', 'enabled': false},
        ]
      },
    ];
    Object? chosen;
    IntentModel.preload(model);
    Future<void> open(ValueChanged<String?> onSelect) async {
      await tester.pumpWidget(MaterialApp(
          // A fresh app each time, so a sheet left open is gone.
          key: UniqueKey(),
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => GlobalCommandPalette(
                              sections: sections,
                              onSelect: (m) => onSelect(m.childId))),
                      child: const Text('بحث'))))));
      await tester.tap(find.text('بحث'));
      await tester.pumpAndSettle();
    }

    await open((id) => chosen = id);
    await tester.enterText(find.byType(TextField), 'بدي أشوف علاماتي');
    await tester.pumpAndSettle();
    expect(find.textContaining('فهمتُ أنك تقصد هذا'), findsWidgets);
    await tester.tap(find.text('النتائج'));
    await tester.pumpAndSettle();
    expect(chosen, 'section_06_item_06');

    // An exact title stays the ordinary first result, never duplicated.
    await open((_) {});
    await tester.enterText(find.byType(TextField), 'النتائج');
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(ListView), matching: find.text('النتائج')),
        findsOneWidget);
    expect(find.text('الاختبارات'), findsOneWidget);
    expect(
        find.textContaining('فهمتُ أنك تقصد هذا · الاختبارات'), findsNothing);

    // A hidden entry is never suggested, even when the model is sure.
    await open((_) {});
    await tester.enterText(find.byType(TextField), 'ابي اغير كلمة السر');
    await tester.pumpAndSettle();
    expect(find.text('الأمان'), findsNothing);
  });
}
