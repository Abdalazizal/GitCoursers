import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Arabic layout renders correctly', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: Text('أكاديمية الآفاق الذكية')),
    )));
    expect(find.text('أكاديمية الآفاق الذكية'), findsOneWidget);
  });
}
