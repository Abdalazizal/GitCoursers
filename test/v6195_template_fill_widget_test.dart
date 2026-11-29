import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_field_rules.dart';
import 'package:smart_horizons_academy/features/knowledge/widgets/template_fill_dialog.dart';

void main() {
  testWidgets('required typed field blocks continuation until valid',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: TemplateFillDialog(
                source: '{{عدد}}',
                account: null,
                limit: 1000,
                rules: [TemplateFieldRule('عدد', 'integer', true, [])]))));
    final button =
        find.widgetWithText(FilledButton, 'متابعة مع الحقول الناقصة');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextFormField), '12');
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'متابعة'))
            .onPressed,
        isNotNull);
  });
}
