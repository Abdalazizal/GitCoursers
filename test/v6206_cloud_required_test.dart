import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/cloud_required.dart';

void main() {
  testWidgets('without the cloud an explanation is shown, never the screen',
      (tester) async {
    var built = false;
    await tester.pumpWidget(MaterialApp(
        home: CloudRequired(
            title: 'الأمان',
            builder: (_) {
              built = true;
              return const Text('الشاشة السحابية');
            })));
    expect(built, isFalse);
    expect(find.textContaining('يتطلب حسابًا متصلًا'), findsOneWidget);
  });

  testWidgets('with the cloud ready the real screen opens', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: CloudRequired(
            title: 'الأمان',
            ready: true,
            builder: (_) => const Text('الشاشة السحابية'))));
    expect(find.text('الشاشة السحابية'), findsOneWidget);
  });
}
