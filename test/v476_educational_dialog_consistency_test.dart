import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/home/widgets/educational_tools_header.dart';

void main() {
  testWidgets('shared educational dialog supports RTL and responsive actions',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
              body: Builder(
                  builder: (context) => Center(
                        child: FilledButton(
                          onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => EducationalToolsDialog(
                                    title: const Text('تعديل الهدف'),
                                    content: const TextField(
                                        decoration: InputDecoration(
                                            labelText: 'الاسم')),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context),
                                          child: const Text('إلغاء')),
                                      const FilledButton(
                                          onPressed: null, child: Text('حفظ')),
                                    ],
                                  )),
                          child: const Text('فتح'),
                        ),
                      )))),
    ));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    expect(find.byType(EducationalToolsDialog), findsOneWidget);
    expect(find.text('تعديل الهدف'), findsOneWidget);
    expect(find.text('حفظ'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);
  });

  testWidgets(
      'shared educational toolbar renders all actions on narrow screens',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
      body: EducationalToolsToolbar(children: [
        OutlinedButton(onPressed: null, child: Text('بحث')),
        OutlinedButton(onPressed: null, child: Text('تصفية')),
        OutlinedButton(onPressed: null, child: Text('إعادة الفحص')),
      ]),
    )));
    expect(find.text('بحث'), findsOneWidget);
    expect(find.text('تصفية'), findsOneWidget);
    expect(find.text('إعادة الفحص'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
