import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The static review skips `SizedBox(width: 600+)` used as dialog content
/// because a dialog clamps its content to the screen. This checks that claim
/// on a small phone with large text, for both dialog kinds used in the app.
void main() {
  for (final kind in ['AlertDialog', 'Dialog']) {
    testWidgets('$kind with wide fixed content fits a 320 px phone',
        (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final content = SizedBox(
          width: 710,
          child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 6; i++)
              TextField(
                  decoration:
                      InputDecoration(labelText: 'حقل طويل الاسم رقم $i')),
          ])));
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => kind == 'Dialog'
                              ? Dialog(child: content)
                              : AlertDialog(
                                  title: const Text('عنوان'),
                                  content: content,
                                  actions: const [Text('إجراء')])),
                      child: const Text('فتح'))))));
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final box = tester.getSize(find.byType(SingleChildScrollView));
      expect(box.width, lessThanOrEqualTo(320));
    });
  }
}
