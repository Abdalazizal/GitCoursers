import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/administration/recovery_inventory/inventory_entry.dart';
import 'package:smart_horizons_academy/features/administration/widgets/recovery_inventory_entry_card.dart';

void main() {
  testWidgets('unverified archive is visibly held, without deletion action',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: RecoveryInventoryEntryCard(
                entry: RecoveryInventoryEntry(
                    name: 'academic-invalid.shcaenc',
                    status: 'unverified',
                    decision: 'hold_unverified')))));
    expect(find.text('غير متحقق منها — لا تحذف'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });
}
