import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/app.dart';

void main() {
  testWidgets('Shows non-blocking startup UI', (tester) async {
    await tester.pumpWidget(const SmartHorizonsApp());
    expect(find.text('جارٍ تجهيز الأكاديمية...'), findsOneWidget);
  });
}
