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

  testWidgets('restores page and reports only successfully rendered pages',
      (tester) async {
    final rendered = <int>[];
    final changes = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'open') return {'sessionId': 'open-1', 'pageCount': 3};
      if (call.method == 'render') {
        final page = (call.arguments as Map)['page'] as int;
        rendered.add(page);
        if (page == 2) throw PlatformException(code: 'page_invalid');
        return png;
      }
      if (call.method == 'close') return true;
      throw PlatformException(code: 'unexpected');
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NativeAndroidPdfView(
                bytes: Uint8List.fromList([37, 80, 68, 70, 45]),
                initialPage: 1,
                onPageChanged: (page, count) => changes.add('$page/$count')))));
    await tester.pumpAndSettle();
    expect(rendered.first, 1);
    expect(find.text('صفحة 2 من 3'), findsOneWidget);
    expect(changes, ['1/3']);
    await tester.tap(find.byTooltip('الصفحة التالية'));
    await tester.pumpAndSettle();
    expect(changes, ['1/3']); // Failed render cannot change saved position.
    expect(find.textContaining('تعذر عرض الصفحة 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('out-of-range saved page is clamped to last existing page',
      (tester) async {
    int? initialRender;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'open') return {'sessionId': 'open-2', 'pageCount': 2};
      if (call.method == 'render') {
        initialRender = (call.arguments as Map)['page'] as int;
        return png;
      }
      if (call.method == 'close') return true;
      throw PlatformException(code: 'unexpected');
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NativeAndroidPdfView(
                bytes: Uint8List.fromList([37, 80, 68, 70, 45]),
                initialPage: 99))));
    await tester.pumpAndSettle();
    expect(initialRender, 1);
    expect(find.text('صفحة 2 من 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
