import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/knowledge/widgets/document_preview_panel.dart';

void main() {
  testWidgets('preview pages hide later content until navigation',
      (tester) async {
    final source = List.generate(12, (i) => '# عنوان $i').join('\n');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DocumentPreviewPanel(source: source, pageSize: 10)))));
    expect(find.text('صفحة 1 من 2'), findsOneWidget);
    await tester.tap(find.byTooltip('التالي'));
    await tester.pumpAndSettle();
    expect(find.text('صفحة 2 من 2'), findsOneWidget);
  });
}
