import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/discard_changes_guard.dart';

void main() {
  late TextEditingController controller;
  setUp(() => controller = TextEditingController(text: 'قبل'));
  tearDown(() => controller.dispose());

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: Center(
                    child: TextButton(
                        onPressed: () => showDialog<bool>(
                            context: context,
                            builder: (dialog) => DiscardChangesGuard(
                                controllers: [controller],
                                child: AlertDialog(
                                    content: TextField(controller: controller),
                                    actions: [
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(dialog, true),
                                          child: const Text('حفظ'))
                                    ]))),
                        child: const Text('فتح')))))));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
  }

  testWidgets('an untouched form closes on an outside tap', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('typed text asks before an outside tap discards it',
      (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'بعد التعديل');
    await tester.pump();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('تجاهل التغييرات؟'), findsOneWidget);
    await tester.tap(find.text('متابعة التحرير'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(controller.text, 'بعد التعديل');

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجاهل والخروج'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('restoring the original text makes the form clean again',
      (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'مؤقت');
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'قبل');
    await tester.pump();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('تجاهل التغييرات؟'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('the save button is never intercepted', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'محفوظ');
    await tester.pump();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('تجاهل التغييرات؟'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });
}
