import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression contract for section catalogues: scrolling is managed by one
/// viewport and children below the fold should not build immediately.
void main() {
  testWidgets('a single sliver viewport builds only nearby card widgets',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final built = <int>{};
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: CustomScrollView(slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 180)),
        SliverPadding(
            padding: const EdgeInsets.all(12),
            sliver: SliverLayoutBuilder(
                builder: (context, constraints) => SliverGrid.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 1, mainAxisExtent: 130),
                      itemCount: 240,
                      itemBuilder: (_, index) {
                        built.add(index);
                        return Card(
                            key: ValueKey('section-$index'),
                            child: Text('القسم الفرعي $index'));
                      },
                    ))),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(built.length, lessThan(240));
    expect(find.byKey(const ValueKey('section-0')), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(built.length, greaterThan(4));
    expect(tester.takeException(), isNull);
  });
}
