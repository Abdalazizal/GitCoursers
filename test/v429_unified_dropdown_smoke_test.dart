import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/academy_select_field.dart';

void main() {
  testWidgets('academy selection honors chosen values', (tester) async {
    String? selected = 'a';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: StatefulBuilder(
          builder: (context, update) => AcademySelectField<String>(
                label: 'التصنيف',
                value: selected,
                options: const {'a': 'الأول', 'b': 'الثاني'},
                onChanged: (value) => update(() => selected = value),
              )),
    )));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الثاني').last);
    await tester.pumpAndSettle();
    expect(selected, 'b');
  });

  testWidgets('missing saved values do not crash when options change',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: AcademySelectField<String>(
        label: 'التصنيف',
        value: 'archived',
        options: const {'a': 'الأول'},
        onChanged: (_) {},
      ),
    )));
    expect(tester.takeException(), isNull);
  });
}
