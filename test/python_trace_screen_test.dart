import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/labs/python_trace_screen.dart';

void main() {
  testWidgets(
      'running a short program shows steps, memory and the final output',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
      home: PythonTraceScreen(initialCode: 'x = 2\ny = x * 3 + 1\nprint(y)'),
    ));

    await tester.tap(find.text('تشغيل التتبّع'));
    await tester.pumpAndSettle();
    expect(find.text('الخطوة 1 من 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('var_x')), findsOneWidget);
    expect(find.byKey(const ValueKey('var_y')), findsNothing);
    expect(find.byKey(const ValueKey('prev')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('next')));
    await tester.pumpAndSettle();
    expect(find.text('الخطوة 2 من 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('var_y')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('next')));
    await tester.pumpAndSettle();
    expect(find.text('الخطوة 3 من 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('finished')), findsOneWidget);
    final output = tester.widget<Text>(find.byKey(const ValueKey('output')));
    expect(output.data, '7\n');
  });

  testWidgets('an error shows its line and the message', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
      home: PythonTraceScreen(initialCode: 'x = 1\nprint(z)'),
    ));

    await tester.tap(find.text('تشغيل التتبّع'));
    await tester.pumpAndSettle();
    expect(find.text('السطر 2: الاسم "z" غير معرّف'), findsOneWidget);
    expect(find.byKey(const ValueKey('finished')), findsNothing);
  });
}
