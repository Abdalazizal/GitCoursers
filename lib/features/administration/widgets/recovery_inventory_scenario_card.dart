import 'package:flutter/material.dart';
import '../../../core/administration/recovery_inventory/inventory_report.dart';
import '../../../core/administration/recovery_inventory/inventory_scenario.dart';
import 'recovery_inventory_entry_card.dart';

class RecoveryInventoryScenarioCard extends StatefulWidget {
  const RecoveryInventoryScenarioCard({super.key, required this.report});
  final RecoveryInventoryReport report;
  @override
  State<RecoveryInventoryScenarioCard> createState() => _ScenarioState();
}

class _ScenarioState extends State<RecoveryInventoryScenarioCard> {
  late int keep, days;
  late DateTime at;
  bool details = false;
  @override
  void initState() {
    super.initState();
    reset();
  }

  @override
  void didUpdateWidget(covariant RecoveryInventoryScenarioCard old) {
    super.didUpdateWidget(old);
    if (old.report != widget.report) reset();
  }

  void reset() {
    keep = widget.report.keep;
    days = widget.report.days;
    at = DateTime.now().toUtc();
    details = false;
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final baseline = RecoveryInventoryScenario.evaluate(r.entries,
            keep: r.keep, days: r.days, now: at),
        proposed = RecoveryInventoryScenario.evaluate(r.entries,
            keep: keep, days: days, now: at);
    final changes = r.entries
        .where((e) => baseline.decisions[e.name] != proposed.decisions[e.name])
        .toList();
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('محاكاة سياسة الاحتفاظ',
                      style: Theme.of(context).textTheme.titleLarge),
                  const Text(
                      'معاينة على التقرير المحلي غير الموقع، لا تعيد التحقق من الملفات ولا تنفذ أي حذف. التاريخ في اسم الملف غير موثوق.'),
                  Text('وقت المحاكاة UTC: ${at.toIso8601String()}'),
                  const SizedBox(height: 8),
                  Text('الحد الأدنى للبصمات المختلفة: $keep'),
                  Slider(
                      min: 2,
                      max: 100,
                      divisions: 98,
                      value: keep.toDouble(),
                      label: '$keep',
                      onChanged: (v) => setState(() => keep = v.round())),
                  Text('مدة الاحتفاظ: $days يومًا'),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final n in {7, 30, 90, 180, 365, 730, 3650, r.days})
                      ChoiceChip(
                          label: Text('$n يوم'),
                          selected: days == n,
                          onSelected: (_) => setState(() => days = n))
                  ]),
                  const Divider(),
                  Text(
                      'المرشحة للمراجعة وفق السياسة الأصلية: ${baseline.candidates}'),
                  Text('وفق السياسة المقترحة: ${proposed.candidates}'),
                  Text(
                      'البصمات المختلفة: ${proposed.distinct} • تواريخ مستقبلية: ${proposed.future}'),
                  Text('تغير القرار: ${changes.length} نسخة'),
                  if (proposed.hold)
                    const ListTile(
                        leading: Icon(Icons.warning_amber),
                        title: Text('موقوفة للمراجعة'),
                        subtitle: Text(
                            'نسخة غير متحققة أو تاريخ مستقبلي أو عدد بصمات غير كافٍ.')),
                  if (changes.isNotEmpty)
                    TextButton(
                        onPressed: () => setState(() => details = !details),
                        child: Text(
                            details ? 'إخفاء الفروق' : 'عرض الفروق (حتى 500)')),
                  if (details)
                    for (final e in changes)
                      ListTile(
                          title: Text(e.name,
                              style: Theme.of(context).textTheme.bodySmall),
                          subtitle: Text(
                              '${RecoveryInventoryEntryCard.labels[baseline.decisions[e.name]] ?? baseline.decisions[e.name]} ← ${RecoveryInventoryEntryCard.labels[proposed.decisions[e.name]] ?? proposed.decisions[e.name]}')),
                  OutlinedButton.icon(
                      onPressed: () => setState(reset),
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('إعادة إعدادات التقرير')),
                ])));
  }
}
