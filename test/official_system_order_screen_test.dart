import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/delivery/official_system_order_screen.dart';

class _OrderBundle extends CachingAssetBundle {
  static const systems = [
    {
      'id': 8,
      'phase': 6,
      'phaseTitle': 'التقييم',
      'title': 'الاختبارات والتقييم الذكي',
      'items': ['إعادة المحاولة', 'النتائج']
    },
    {
      'id': 9,
      'phase': 7,
      'phaseTitle': 'الموارد',
      'title': 'المكتبة الرقمية',
      'items': ['التنزيلات']
    },
  ];
  @override
  Future<ByteData> load(String key) async {
    expect(key, 'assets/data/official_system_order.json');
    return ByteData.sublistView(
        Uint8List.fromList(utf8.encode(jsonEncode(systems))));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'the official scope contains fifteen ordered systems in ten phases and 158 functions',
      () async {
    final rows = (jsonDecode(await rootBundle
            .loadString('assets/data/official_system_order.json')) as List)
        .cast<Map>();
    expect(rows.map((r) => r['id']),
        orderedEquals(List.generate(15, (i) => i + 1)));
    expect(rows.map((r) => r['phase']).toSet().length, 10);
    expect(rows.fold<int>(0, (count, r) => count + (r['items'] as List).length),
        158);
    expect(rows[7]['items'], contains('التصحيح الآلي'));
  }, testOn: 'vm');
  testWidgets('an Arabic search finds and expands the matching subsystem',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: DefaultAssetBundle(
            bundle: _OrderBundle(), child: const OfficialSystemOrderScreen())));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'اعادة المحاولة');
    await tester.pumpAndSettle();
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.text('9. المكتبة الرقمية'), findsNothing);
    expect(find.text('8. الاختبارات والتقييم الذكي'), findsOneWidget);
  });
}
