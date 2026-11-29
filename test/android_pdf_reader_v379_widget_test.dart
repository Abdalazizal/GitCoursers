import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/library/platform/pdf_view_android.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('smart_horizons/native_pdf_v1');
  final png = Uint8List.fromList(base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jfB0AAAAASUVORK5CYII='));

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets(
      'renders pages, disables invalid navigation and closes the native session',
      (tester) async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'open') return {'sessionId': 'sample', 'pageCount': 2};
      if (call.method == 'render') return png;
      if (call.method == 'close') return true;
      throw PlatformException(code: 'unexpected');
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NativeAndroidPdfView(
                bytes: Uint8List.fromList([37, 80, 68, 70, 45])))));
    await tester.pumpAndSettle();
    expect(find.text('صفحة 1 من 2'), findsOneWidget);
    expect(calls.where((c) => c == 'render').length, 1);
    await tester.tap(find.byTooltip('الصفحة التالية'));
    await tester.pumpAndSettle();
    expect(find.text('صفحة 2 من 2'), findsOneWidget);
    expect(calls.where((c) => c == 'render').length, 2);
    final next = tester.widget<IconButton>(find
        .ancestor(
            of: find.byTooltip('الصفحة التالية'),
            matching: find.byType(IconButton))
        .first);
    expect(next.onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(calls, contains('close'));
  });

  testWidgets(
      'native error is visible and offers retry instead of a blank page',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'open') {
        throw PlatformException(code: 'PDF_READER_ERROR');
      }
      return true;
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NativeAndroidPdfView(
                bytes: Uint8List.fromList([37, 80, 68, 70, 45])))));
    await tester.pumpAndSettle();
    expect(find.textContaining('تعذّر فتح هذا الملف'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
