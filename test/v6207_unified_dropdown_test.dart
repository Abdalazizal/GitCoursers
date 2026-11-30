import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_dropdown.dart';

Widget host(Widget child) => MaterialApp(
    home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            body: Padding(padding: const EdgeInsets.all(16), child: child))));

List<DropdownMenuItem<String>> items(int n) => [
      for (var i = 0; i < n; i++)
        DropdownMenuItem(value: 'v$i', child: Text('الخيار رقم $i'))
    ];

void main() {
  testWidgets('a value missing from the items shows empty instead of crashing',
      (tester) async {
    await tester.pumpWidget(host(AcademyDropdownFormField<String>(
        initialValue: 'deleted_record',
        items: items(3),
        decoration: const InputDecoration(labelText: 'السجل'),
        onChanged: (_) {})));
    expect(tester.takeException(), isNull);
    expect(find.text('الخيار رقم 0'), findsNothing);
  });

  testWidgets('duplicate values keep the first item instead of asserting',
      (tester) async {
    await tester.pumpWidget(host(AcademyDropdownFormField<String>(
        initialValue: 'a',
        items: const [
          DropdownMenuItem(value: 'a', child: Text('أول')),
          DropdownMenuItem(value: 'a', child: Text('مكرر')),
          DropdownMenuItem(value: 'b', child: Text('ثانٍ')),
        ],
        onChanged: (_) {})));
    expect(tester.takeException(), isNull);
    expect(find.text('أول'), findsOneWidget);
  });

  testWidgets('a short list opens the usual menu and reports the choice',
      (tester) async {
    String? chosen;
    await tester.pumpWidget(host(AcademyDropdownFormField<String>(
        initialValue: 'v0',
        items: items(4),
        decoration: const InputDecoration(labelText: 'المستوى'),
        onChanged: (v) => chosen = v)));
    await tester.tap(find.text('الخيار رقم 0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الخيار رقم 2').last);
    await tester.pumpAndSettle();
    expect(chosen, 'v2');
  });

  testWidgets('a long list opens a search dialog and filters by text',
      (tester) async {
    String? chosen;
    await tester.pumpWidget(host(AcademyDropdownFormField<String>(
        items: items(40),
        decoration: const InputDecoration(labelText: 'الطالب'),
        onChanged: (v) => chosen = v)));
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
    await tester.tap(find.byType(InputDecorator));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '37');
    await tester.pumpAndSettle();
    await tester.tap(find.text('الخيار رقم 37'));
    await tester.pumpAndSettle();
    expect(chosen, 'v37');
    expect(find.text('الخيار رقم 37'), findsOneWidget);
  });

  testWidgets('a long list with a "none" item keeps the normal menu',
      (tester) async {
    await tester.pumpWidget(host(AcademyDropdownFormField<String?>(items: [
      const DropdownMenuItem(value: null, child: Text('الكل')),
      ...items(30)
    ], onChanged: (_) {})));
    expect(find.byIcon(Icons.search_rounded), findsNothing);
    expect(find.byType(DropdownButtonFormField<String?>), findsOneWidget);
  });

  testWidgets('without onChanged the field is locked', (tester) async {
    await tester.pumpWidget(host(AcademyDropdownFormField<String>(
        initialValue: 'v1', items: items(3), onChanged: null)));
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.text('الخيار رقم 1'), findsOneWidget);
  });

  testWidgets('validator messages still show', (tester) async {
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(host(Form(
        key: form,
        child: AcademyDropdownFormField<String>(
            items: items(3),
            validator: (v) => v == null ? 'اختر قيمة' : null,
            onChanged: (_) {}))));
    form.currentState!.validate();
    await tester.pump();
    expect(find.text('اختر قيمة'), findsOneWidget);
  });

  testWidgets('the compact dropdown is safe with a missing value too',
      (tester) async {
    await tester.pumpWidget(host(AcademyDropdown<String>(
        value: 'gone', items: items(3), onChanged: (_) {})));
    expect(tester.takeException(), isNull);
  });
}
