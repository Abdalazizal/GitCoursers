import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../../core/administration/recovery_bundle/bundle_report_reconciliation.dart';

class BundleReconciliationPanel extends StatefulWidget {
  const BundleReconciliationPanel(
      {super.key, required this.rows, required this.checkedAt, this.onExport});
  final List<BundleReconciliationRow> rows;
  final DateTime checkedAt;
  final ValueChanged<List<BundleReconciliationRow>>? onExport;
  @override
  State<BundleReconciliationPanel> createState() => _ReconciliationState();
}

class _ReconciliationState extends State<BundleReconciliationPanel> {
  String filter = 'review', query = '';
  int shown = 20;
  @override
  Widget build(BuildContext context) {
    final matches = widget.rows.where((r) => r.status == 'matched').length,
        visible = widget.rows
            .where((r) =>
                (filter == 'all' ||
                    (filter == 'review'
                        ? r.status != 'matched'
                        : r.status == filter)) &&
                r.runId.contains(query.trim()))
            .toList();
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('مطابقة تقارير الدورة والتخزين',
                      style: Theme.of(context).textTheme.titleMedium),
                  const Text(
                      'التقارير غير موقعة؛ توافقها ليس تحققًا حيًا أو موافقة على الحذف والاستعادة.'),
                  Text(
                      'وقت الفحص المدون: ${widget.checkedAt.toIso8601String()}'),
                  HorizonFlow(spacing: 8, children: [
                    HorizonInfoChip(label: Text('متوافقة $matches')),
                    HorizonInfoChip(
                        label: Text(
                            'تحتاج مراجعة ${widget.rows.length - matches}'))
                  ]),
                  AcademyDropdownFormField<String>(
                      initialValue: filter,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'تصفية النتيجة'),
                      items: [
                        const DropdownMenuItem(
                            value: 'all', child: Text('الكل')),
                        const DropdownMenuItem(
                            value: 'review', child: Text('تحتاج مراجعة')),
                        for (final e
                            in BundleReportReconciliation.labels.entries)
                          DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value,
                                  overflow: TextOverflow.ellipsis))
                      ],
                      onChanged: (v) => setState(() {
                            filter = v ?? 'review';
                            shown = 20;
                          })),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      decoration:
                          const InputDecoration(labelText: 'بحث بمعرف الدورة'),
                      onChanged: (v) => setState(() {
                            query = v;
                            shown = 20;
                          })),
                  if (visible.isEmpty)
                    const HorizonInlineEmpty('لا توجد نتائج ضمن التصفية.'),
                  for (final r in visible.take(shown))
                    ExpansionTile(
                        leading: Icon(r.status == 'matched'
                            ? Icons.verified_outlined
                            : Icons.warning_amber_outlined),
                        title:
                            Text(BundleReportReconciliation.labels[r.status]!),
                        subtitle: Text(r.runId),
                        children: [
                          ListTile(
                              title: const Text('بصمة الدورة'),
                              subtitle: SelectableText(
                                  r.cycle?.bundleDigest ?? 'غير متوفرة')),
                          ListTile(
                              title: const Text('بصمة النسخة الأساسية'),
                              subtitle: SelectableText(
                                  r.audit?.primary.bundleDigest ??
                                      'غير متوفرة')),
                          ListTile(
                              title: const Text('بصمة النسخة الثانوية'),
                              subtitle: SelectableText(
                                  r.audit?.replica.bundleDigest ??
                                      'غير متوفرة'))
                        ]),
                  if (visible.length > shown)
                    TextButton(
                        onPressed: () => setState(() => shown += 20),
                        child: const Text('عرض المزيد')),
                  OutlinedButton.icon(
                      onPressed: widget.onExport == null || visible.isEmpty
                          ? null
                          : () => widget.onExport!(visible),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تصدير المقارنة CSV')),
                ])));
  }
}
