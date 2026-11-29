import 'package:flutter/material.dart';
import '../../../core/administration/recovery_inventory/inventory_coverage.dart';

class RecoveryInventoryCoverageCard extends StatelessWidget {
  const RecoveryInventoryCoverageCard({super.key, required this.coverage});
  final RecoveryInventoryCoverage coverage;
  @override
  Widget build(BuildContext context) => Card(
      child: ListTile(
          leading: const Icon(Icons.calendar_month_outlined),
          title:
              Text('أيام النسخ بحسب أسماء الملفات: ${coverage.verifiedDays}'),
          subtitle: Text(coverage.newest == null
              ? 'لا توجد تواريخ نسخ صالحة في التقرير.'
              : 'الأقدم: ${coverage.oldest}\nالأحدث: ${coverage.newest} • منذ ${coverage.age} يومًا عند إنشاء التقرير.\nالتواريخ ليست دليلًا موثقًا على وقت النسخ.')));
}
