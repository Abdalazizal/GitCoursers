import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/knowledge/widgets/document_tools_dialog.dart';

void main() {
  testWidgets('search can find a heading beyond the first page',
      (tester) async {
    final source = List.generate(170, (i) => '# عنوان $i').join('\n');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DocumentToolsDialog(
                source: source, editable: false, limit: 100000))));
    final search = find.widgetWithText(TextField, 'بحث في العناوين');
    await tester.ensureVisible(search);
    await tester.enterText(search, '169');
    await tester.pump();
    expect(find.text('عنوان 169'), findsOneWidget);
    expect(find.text('استبدال الموضع المحدد'), findsNothing);
  });
}
