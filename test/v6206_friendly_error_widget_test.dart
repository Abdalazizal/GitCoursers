import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/friendly_error_widget.dart';

void main() {
  testWidgets('cloud failures get a specific explanation and a way back',
      (tester) async {
    var popped = false;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(
                        builder: (_) => FriendlyErrorWidget(
                            details: FlutterErrorDetails(
                                exception: Exception(
                                    '[core/no-app] No Firebase App has been created')))))
                    .then((_) => popped = true),
                child: const Text('فتح')))));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    expect(find.text('هذا الجزء يتطلب خدمة الحسابات'), findsOneWidget);
    await tester.tap(find.text('رجوع'));
    await tester.pumpAndSettle();
    expect(popped, isTrue);
  });

  testWidgets('other failures get a generic, non-alarming message',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: FriendlyErrorWidget(
            details: FlutterErrorDetails(exception: StateError('x')))));
    expect(find.text('تعذر عرض هذا الجزء'), findsOneWidget);
    expect(FriendlyErrorWidget.isCloudUnavailable(StateError('x')), isFalse);
  });
}
