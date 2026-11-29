import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_color_picker.dart';

void main() {
  test(
      'parseHex accepts six digits with or without #, and three-digit shorthand',
      () {
    expect(HorizonColorPicker.parseHex('7952E8'), const Color(0xFF7952E8));
    expect(HorizonColorPicker.parseHex('#7952e8'), const Color(0xFF7952E8));
    // Shorthand expands each digit: abc -> aabbcc.
    expect(HorizonColorPicker.parseHex('#abc'), const Color(0xFFAABBCC));
  });

  test('parseHex rejects wrong lengths and non-hex characters', () {
    expect(HorizonColorPicker.parseHex('12345'), isNull);
    expect(HorizonColorPicker.parseHex('1234567'), isNull);
    expect(HorizonColorPicker.parseHex('zzzzzz'), isNull);
    expect(HorizonColorPicker.parseHex(''), isNull);
  });

  test('hexOf returns six uppercase digits without alpha', () {
    expect(HorizonColorPicker.hexOf(const Color(0xFF7952E8)), '7952E8');
    expect(HorizonColorPicker.hexOf(const Color(0xFF0A0B0C)), '0A0B0C');
  });

  testWidgets('typing a valid hex reports the color live', (tester) async {
    final reported = <Color>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HorizonColorPicker(
                title: 'اختبار',
                initial: const Color(0xFF7952E8),
                onChanged: reported.add))));

    await tester.enterText(find.byType(TextField), '000000');
    await tester.pump();

    expect(reported.last, const Color(0xFF000000));
  });

  testWidgets('an invalid hex shows an error and reports nothing',
      (tester) async {
    final reported = <Color>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HorizonColorPicker(
                title: 'اختبار',
                initial: const Color(0xFF7952E8),
                onChanged: reported.add))));

    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pump();

    expect(reported, isEmpty);
    expect(find.text('أدخل 6 خانات HEX، مثل 7952E8'), findsOneWidget);
  });
}
