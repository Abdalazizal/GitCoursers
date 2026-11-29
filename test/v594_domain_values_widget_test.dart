import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/academy/domain_values_editor.dart';

void main() {
  testWidgets('typed visual values validate before returning a local edit',
      (tester) async {
    Map<String, dynamic>? saved;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: Builder(
          builder: (context) => TextButton(
                onPressed: () async {
                  saved = await showDialog<Map<String, dynamic>>(
                      context: context,
                      builder: (_) => const DomainValuesEditor(
                            schema: [
                              {
                                'key': 'credits',
                                'label': 'ساعات',
                                'type': 'number',
                                'required': true,
                                'min': 1
                              },
                            ],
                            initial: {},
                          ));
                },
                child: const Text('فتح المحرر'),
              )),
    )));
    await tester.tap(find.text('فتح المحرر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحقق واعتمد التعديل المحلي'));
    await tester.pumpAndSettle();
    expect(find.textContaining('credits:required'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '3');
    await tester.tap(find.text('تحقق واعتمد التعديل المحلي'));
    await tester.pumpAndSettle();
    expect(saved?['credits'], 3);
  });
}
