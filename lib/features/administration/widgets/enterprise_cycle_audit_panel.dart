import 'package:flutter/material.dart';
import '../../../core/administration/recovery_bundle/enterprise_cycle_audit_report.dart';
import '../../../core/administration/recovery_bundle/enterprise_cycle_report.dart';

class EnterpriseCycleAuditPanel extends StatelessWidget {
  const EnterpriseCycleAuditPanel(
      {super.key, required this.audit, required this.cycle});
  final EnterpriseCycleAuditReport audit;
  final EnterpriseCycleReport cycle;
  static const labels = {
    'verified': 'مطابق',
    'different': 'مختلف',
    'invalid': 'غير صالح',
    'missing': 'مفقود'
  };
  @override
  Widget build(BuildContext context) {
    final match = audit.matchesCycle(cycle);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListTile(
          leading: Icon(match && audit.matches
              ? Icons.verified_outlined
              : Icons.warning_amber),
          title: Text(!match
              ? 'تقرير التدقيق لا يطابق هذه الدورة'
              : audit.matches
                  ? 'تطابق التخزين بحسب تقرير التدقيق'
                  : 'فجوات تحتاج مراجعة'),
          subtitle: Text('وقت الفحص: ${audit.checkedAt.toLocal()}')),
      if (match)
        for (final side in [('أساسي', audit.primary), ('ثانوي', audit.replica)])
          ListTile(
              title: Text(side.$1),
              subtitle: Text(
                  'أكاديمي ووسائط: ${labels[side.$2.academic]} • سياسات: ${labels[side.$2.policy]}')),
      const Padding(
          padding: EdgeInsets.all(8),
          child:
              Text('التقرير غير موقع؛ أعد تشغيل الفحص للتحقق من الوضع الحالي.'))
    ]);
  }
}
