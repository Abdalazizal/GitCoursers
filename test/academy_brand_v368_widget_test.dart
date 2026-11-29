import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/brand/academy_brand.dart';
import 'package:smart_horizons_academy/features/home/global_command_palette.dart';

void main() {
  testWidgets('identity draws with scalable native painter and RTL wordmark',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: AcademyWordmark()))));
    expect(find.byType(AcademyBrandMark), findsOneWidget);
    expect(find.text('أكاديمية الآفاق الذكية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('global search sends the selected visible module to caller',
      (tester) async {
    String? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                        context: ctx,
                        isScrollControlled: true,
                        builder: (_) => GlobalCommandPalette(sections: [
                              {
                                'id': 'section_07',
                                'title': 'المكتبة',
                                'children': [
                                  {
                                    'id': 'section_07_item_01',
                                    'title': 'قارئ الكتب'
                                  },
                                  {
                                    'id': 'hidden',
                                    'title': 'كتاب مخفي',
                                    'enabled': false
                                  },
                                ]
                              },
                            ], onSelect: (item) => selected = item.childId)),
                    child: const Text('فتح البحث'))))));
    await tester.tap(find.text('فتح البحث'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'قارئ الكتب');
    await tester.pumpAndSettle();
    // find.text also matches the query echoed in the search field.
    final result =
        find.byWidgetPredicate((w) => w is Text && w.data == 'قارئ الكتب');
    expect(result, findsOneWidget);
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(selected, 'section_07_item_01');
    expect(find.text('كتاب مخفي'), findsNothing);
  });
}
