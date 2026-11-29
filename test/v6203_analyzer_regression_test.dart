import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_required_condition.dart';
import 'package:smart_horizons_academy/core/administration/recovery_bundle/bundle_migration_counts.dart';
import 'package:smart_horizons_academy/core/administration/recovery_cycle/cycle_inventory.dart';
import 'package:smart_horizons_academy/features/administration/widgets/bundle_migration_counts_card.dart';
import 'package:smart_horizons_academy/features/administration/widgets/recovery_cycle_inventory_card.dart';

void main() {
  test('condition group invokes the validated factory and round trips', () {
    final group = TemplateRequiredCondition.group('all', const [
      TemplateRequiredCondition('a', 'yes'),
      TemplateRequiredCondition('b', 'yes'),
    ]);
    expect(group.matches({'a': 'yes', 'b': 'yes'}), isTrue);
    expect(group.matches({'a': 'yes', 'b': 'no'}), isFalse);
    expect(TemplateRequiredCondition.parse(group.toJson()).toJson(),
        group.toJson());
    expect(
        () => TemplateRequiredCondition.group('all', const [
              TemplateRequiredCondition('a', 'yes'),
              TemplateRequiredCondition('a', 'no'),
            ]),
        throwsFormatException);
  });
  testWidgets('migration count metrics render the full card', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: BundleMigrationCountsCard(
          title: 'Migration', counts: BundleMigrationCounts(1, 2, 3, 4)),
    ))));
    expect(find.text('Migration'), findsOneWidget);
    expect(find.text('تعارضات'), findsOneWidget);
    expect(find.text('محفوظة في الوجهة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('inventory card shows hold without a deletion action',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: RecoveryCycleInventoryCard(
          title: 'Inventory',
          value: CycleInventory(
            verified: 1,
            unverified: 1,
            distinctFingerprints: 1,
            reviewCandidates: 0,
            hold: true,
            verifiedDays: 1,
            newestNamedDay: '2026-01-01',
          )),
    ))));
    expect(find.text('السياسة تتطلب المراجعة'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
