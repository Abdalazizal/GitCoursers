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

  group('InstitutionScoped', () {
    Widget scoped(
            {bool ready = true,
            Future<(InstitutionLookup, String?)> Function()? resolve}) =>
        MaterialApp(
            home: InstitutionScoped(
                title: 'الشارات',
                ready: ready,
                resolve: resolve,
                builder: (_, id) => Text('مؤسسة $id')));

    testWidgets('offline: explanation, no lookup', (tester) async {
      var asked = false;
      await tester.pumpWidget(scoped(
          ready: false,
          resolve: () async {
            asked = true;
            return (InstitutionLookup.ready, 'x');
          }));
      expect(asked, isFalse);
      expect(find.textContaining('يتطلب حسابًا متصلًا'), findsOneWidget);
    });

    testWidgets('signed out: asks to sign in', (tester) async {
      await tester.pumpWidget(
          scoped(resolve: () async => (InstitutionLookup.signedOut, null)));
      await tester.pumpAndSettle();
      expect(find.textContaining('سجّل الدخول بحساب موثّق'), findsOneWidget);
      expect(find.textContaining('مؤسسة '), findsNothing);
    });

    testWidgets('no institution claim: explains, does not open',
        (tester) async {
      await tester.pumpWidget(
          scoped(resolve: () async => (InstitutionLookup.noInstitution, null)));
      await tester.pumpAndSettle();
      expect(find.text('حسابك غير مرتبط بمؤسسة تعليمية بعد'), findsOneWidget);
    });

    testWidgets('lookup failure is shown, never treated as access',
        (tester) async {
      await tester.pumpWidget(scoped(resolve: () => Future.error('offline')));
      await tester.pumpAndSettle();
      expect(find.text('تعذر التحقق من حسابك الآن'), findsOneWidget);
      expect(find.textContaining('مؤسسة '), findsNothing);
    });

    testWidgets('institution from the token opens the screen', (tester) async {
      await tester.pumpWidget(
          scoped(resolve: () async => (InstitutionLookup.ready, 'inst-7')));
      await tester.pumpAndSettle();
      expect(find.text('مؤسسة inst-7'), findsOneWidget);
    });
  });
}
