import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_search_select_dialog.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';

void main() {
  testWidgets('shared selector updates after a controlled parent selection',
      (tester) async {
    int selected = 2;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: StatefulBuilder(
          builder: (context, set) => Center(
                child: SizedBox(
                    width: 300,
                    child: AcademySelectField<int>(
                      label: 'أولوية السجل',
                      icon: Icons.flag_outlined,
                      value: selected,
                      options: const {1: 'عالية', 2: 'عادية', 3: 'منخفضة'},
                      onChanged: (value) {
                        if (value != null) set(() => selected = value);
                      },
                    )),
              )),
    )));
    expect(find.text('عادية'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عالية').last);
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deleted option is handled without DropdownButton assertions',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: AcademySelectField<String>(
        label: 'المسار',
        value: 'deleted',
        options: const {'a': 'المسار الأول'},
        onChanged: (_) {},
      ),
    )));
    expect(tester.takeException(), isNull);
    expect(find.text('المسار'), findsOneWidget);
  });

  testWidgets('long menu is limited to a scrollable popup', (tester) async {
    await tester.binding.setSurfaceSize(const Size(410, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: Center(
          child: AcademySelectField<int>(
        label: 'عدد العناصر',
        value: 0,
        menuMaxHeight: 280,
        options: {for (var i = 0; i < 45; i++) i: 'العنصر رقم $i'},
        onChanged: (_) {},
      )),
    )));
    // V6.204: more than 18 options open a searchable, scrollable dialog
    // instead of a long dropdown popup.
    await tester.tap(find.text('العنصر رقم 0'));
    await tester.pumpAndSettle();
    expect(find.byType(AcademySearchSelectDialog<int>), findsOneWidget);
    expect(find.byType(Scrollable), findsWidgets);
    await tester.enterText(find.byType(TextField), '44');
    await tester.pumpAndSettle();
    expect(
        find.byWidgetPredicate((w) => w is Text && w.data == 'العنصر رقم 44'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
