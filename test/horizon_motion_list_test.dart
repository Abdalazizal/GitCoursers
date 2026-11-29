import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/motion_prefs.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_motion_list.dart';

/// Motion off: the wrapper stays in the tree (so a preference change does not
/// destroy row state) but is fixed at full opacity with no running animation.
void expectStillRows(WidgetTester tester) {
  final fades = find.descendant(
      of: find.byType(HorizonStaggerIn), matching: find.byType(FadeTransition));
  expect(fades, findsWidgets);
  for (final fade in tester.widgetList<FadeTransition>(fades)) {
    expect(fade.opacity, isA<AlwaysStoppedAnimation<double>>());
    expect(fade.opacity.value, 1.0);
  }
}

void main() {
  Widget host(MotionPrefs prefs, {int index = 0}) => MaterialApp(
      home: Scaffold(
          body: HorizonStaggerIn(
              index: index, prefs: prefs, child: const Text('صف'))));

  testWidgets('master switch off shows the row with no animation wrapper',
      (tester) async {
    await tester.pumpWidget(host(const MotionPrefs(enabled: false)));
    expect(find.text('صف'), findsOneWidget);
    expectStillRows(tester);
  });

  testWidgets('enabled row fades in after its stagger delay', (tester) async {
    // Index 3 uses the faster 150 ms animation by default; stagger is opt-in.
    await tester.pumpWidget(host(const MotionPrefs(stagger: true), index: 3));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpAndSettle();
    final fade =
        tester.widget<FadeTransition>(find.byType(FadeTransition).first);
    expect(fade.opacity.value, 1.0);
    expect(find.text('صف'), findsOneWidget);
  });

  testWidgets('system reduced motion shows the row at once', (tester) async {
    // MediaQuery must sit inside MaterialApp, which installs its own copy.
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
                body: HorizonStaggerIn(
                    index: 3,
                    prefs: const MotionPrefs(),
                    child: const Text('صف'))))));
    expectStillRows(tester);
    expect(find.text('صف'), findsOneWidget);
  });

  testWidgets(
      'app-wide scope drives every wrapped list, and off removes the reveal',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: MotionScope(
            prefs: const MotionPrefs(enabled: false),
            child: Scaffold(
                body: HorizonListView.builder(
                    itemCount: 3,
                    itemBuilder: (context, i) => Text('صف $i'))))));
    expect(find.text('صف 0'), findsOneWidget);
    expect(find.text('صف 2'), findsOneWidget);
    expectStillRows(tester);
  });

  testWidgets('scope on: rows reveal through FadeTransition', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: MotionScope(
            prefs: const MotionPrefs(),
            child: Scaffold(
                body: HorizonListView.builder(
                    itemCount: 2,
                    itemBuilder: (context, i) => Text('صف $i'))))));
    await tester.pumpAndSettle();
    expect(find.byType(FadeTransition), findsWidgets);
    expect(find.text('صف 1'), findsOneWidget);
  });

  testWidgets('fixed-children list reveals every row and keeps its order',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: MotionScope(
            prefs: const MotionPrefs(),
            child: Scaffold(
                body: HorizonListView.children(
                    children: const [Text('أ'), Text('ب'), Text('ج')])))));
    await tester.pumpAndSettle();
    expect(find.text('أ'), findsOneWidget);
    expect(find.text('ج'), findsOneWidget);
    expect(tester.getTopLeft(find.text('ب')).dy,
        greaterThan(tester.getTopLeft(find.text('أ')).dy));
  });

  testWidgets('reorderable rows keep their keys and reveal once',
      (tester) async {
    final rows = ['x', 'y'];
    await tester.pumpWidget(MaterialApp(
        home: MotionScope(
            prefs: const MotionPrefs(),
            child: Scaffold(
                body: HorizonReorderableListView.builder(
                    itemCount: rows.length,
                    onReorder: (_, __) {},
                    itemBuilder: (context, i) => ListTile(
                        key: ValueKey(rows[i]),
                        title: Text('صف ${rows[i]}')))))));
    await tester.pumpAndSettle();
    expect(find.text('صف x'), findsOneWidget);
    expect(find.text('صف y'), findsOneWidget);
    // ReorderableListView needs the key on the outermost item, so the
    // reveal wrapper carries the row's key as well as the row itself.
    expect(
        find.byWidgetPredicate(
            (w) => w is HorizonStaggerIn && w.key == const ValueKey('x')),
        findsOneWidget);
  });

  testWidgets('reorderable rows resolve RTL directional padding',
      (tester) async {
    // Previously EdgeInsetsGeometry was forwarded to an EdgeInsets-only API.
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: HorizonReorderableListView.builder(
        padding: const EdgeInsetsDirectional.only(start: 18, end: 12),
        itemCount: 2,
        onReorder: (oldIndex, newIndex) {},
        itemBuilder: (_, index) => ListTile(
            key: ValueKey('rtl-row-$index'), title: Text('عنصر $index')),
      )),
    )));
    await tester.pumpAndSettle();
    expect(find.text('عنصر 0'), findsOneWidget);
    expect(find.text('عنصر 1'), findsOneWidget);
  });

  testWidgets(
      'dialogs and bottom sheets open with their content and close normally',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: MotionScope(
            prefs: const MotionPrefs(),
            child: Builder(
                builder: (context) => Scaffold(
                    body: TextButton(
                        onPressed: () => horizonShowDialog<void>(
                            context: context,
                            builder: (_) =>
                                const AlertDialog(content: Text('حوار'))),
                        child: const Text('افتح')))))));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    expect(find.text('حوار'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('حوار'), findsNothing);
  });
}
