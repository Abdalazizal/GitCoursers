import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/app/horizon_theme_extension.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_surfaces.dart';

void main() {
  test('all nine user-reference identities exist and use dark surfaces', () {
    const names = [
      'مرجع الاختبارات الملكي',
      'مرجع المختبرات التقني',
      'مرجع الملخصات المعرفي',
      'مرجع الإدارة المؤسسية',
      'مرجع الرئيسية الذهبي',
      'مرجع المساعد الذكي',
      'مرجع متابعة التقدم',
      'مرجع قاعة التعلم',
      'مرجع المكتبة الرقمية',
    ];
    for (final name in names) {
      expect(Appearance.designs.containsKey(name), isTrue);
      final palette = Appearance.designs[name]!;
      expect(Color(palette['background']!).computeLuminance(), lessThan(.18));
      expect(Color(palette['surface']!).computeLuminance(), lessThan(.18));
    }
  });

  testWidgets('shared premium hero retains real Arabic text', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark().copyWith(extensions: const [
        HorizonThemeExtension(
          heroStart: Color(0xFF092A30),
          heroEnd: Color(0xFF0B1820),
          accent: Color(0xFFF6CB73),
          cardBorder: Color(0xFF2C625C),
        ),
      ]),
      home: const Scaffold(
          body: Center(
              child: SizedBox(
                  width: 360,
                  child: HorizonHero(
                      title: 'الاختبارات',
                      subtitle: 'قياس التقدم من محاولات محفوظة',
                      icon: Icons.quiz_outlined)))),
    ));
    expect(find.text('الاختبارات'), findsOneWidget);
    expect(find.text('قياس التقدم من محاولات محفوظة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
