import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/labs/institution_lab_screen.dart';

/// labEditTemplate had no caller in the app: private lab templates could be
/// renamed or deleted but their content could not be edited.
// The screen shows an indeterminate progress bar while a dialog flow runs,
// so pumpAndSettle would never return; advance time explicitly.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final template = <String, dynamic>{
    'id': 'tpl_1',
    'title': 'معايرة الميزان',
    'description': 'تجربة قياس',
    'steps': ['صفّر الميزان', 'قِس الكتلة'],
    'criteria': [
      {'title': 'دقة القياس', 'points': 60},
      {'title': 'التقرير', 'points': 40},
    ],
    'timeSeconds': 600,
    'attemptLimit': 3,
    'answerKey': ['نموذج الدقة', 'نموذج التقرير'],
    'revision': 2,
  };

  Future<List<(String, Map<String, dynamic>)>> openEditor(
      WidgetTester tester) async {
    final calls = <(String, Map<String, dynamic>)>[];
    Future<Map<String, dynamic>> server(String name,
        [Map<String, dynamic> data = const {}]) async {
      calls.add((name, data));
      return switch (name) {
        'labList' => {'items': <Object>[]},
        'labListTemplates' => {
            'items': [
              {
                'id': 'tpl_1',
                'title': template['title'],
                'description': template['description']
              }
            ],
            'next': null
          },
        'labGetTemplate' => template,
        'labEditTemplate' => {'revision': 3},
        _ => throw UnimplementedError(name),
      };
    }

    await tester.binding.setSurfaceSize(const Size(1000, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester
        .pumpWidget(MaterialApp(home: InstitutionLabScreen(caller: server)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('القوالب الخاصة (للمعلم)'));
    await settle(tester);
    await tester.tap(find.byTooltip('تعديل المحتوى'));
    await settle(tester);
    return calls;
  }

  Future<void> confirm(WidgetTester tester, {String? replaceWith}) async {
    if (replaceWith != null) {
      await tester.enterText(
          find.descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextFormField)),
          replaceWith);
    }
    await tester.tap(find.text('تأكيد'));
    await settle(tester);
  }

  testWidgets('edits a template with the expected revision and answer key',
      (tester) async {
    final calls = await openEditor(tester);
    // Prefilled from labGetTemplate.
    expect(find.text('معايرة الميزان'), findsWidgets);
    await confirm(tester, replaceWith: 'معايرة الميزان الرقمي'); // title
    await confirm(tester); // description
    await confirm(tester); // steps
    await confirm(tester); // criteria
    await confirm(tester, replaceWith: '900'); // time
    await confirm(tester); // attempts
    await confirm(tester); // answer key (kept)
    final edit = calls.lastWhere((c) => c.$1 == 'labEditTemplate').$2;
    expect(edit['id'], 'tpl_1');
    expect(edit['expectedRevision'], 2);
    expect(edit['title'], 'معايرة الميزان الرقمي');
    expect(edit['timeSeconds'], 900);
    expect(edit['answerKey'], ['نموذج الدقة', 'نموذج التقرير']);
    expect((edit['criteria'] as List).length, 2);
  });

  testWidgets('an answer key that does not match the criteria is refused',
      (tester) async {
    final calls = await openEditor(tester);
    for (var i = 0; i < 6; i++) {
      await confirm(tester);
    }
    await confirm(tester, replaceWith: 'سطر واحد فقط');
    expect(calls.where((c) => c.$1 == 'labEditTemplate'), isEmpty);
    // The library dialog is shown again; close it to see the message.
    await tester.tap(find.text('إغلاق'));
    await settle(tester);
    expect(find.textContaining('نموذج الإجابة يحتاج 2 سطرًا'), findsOneWidget);
  });
}
