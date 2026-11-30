import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/material.dart';
import '../../../core/academy/academy_report_schedule.dart';

class FoundationReportSchedulePolicyPanel extends StatelessWidget {
  final AcademyReportSchedule policy;
  final bool enabled, busy;
  final int interval, retention;
  final ValueChanged<bool> onEnabled;
  final ValueChanged<int> onInterval, onRetention;
  final VoidCallback onSave;
  const FoundationReportSchedulePolicyPanel(
      {super.key,
      required this.policy,
      required this.enabled,
      required this.busy,
      required this.interval,
      required this.retention,
      required this.onEnabled,
      required this.onInterval,
      required this.onRetention,
      required this.onSave});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('سياسة الفترة • مراجعة ${policy.revision}',
                style: Theme.of(context).textTheme.titleLarge),
            SwitchListTile(
                title: const Text('التقاط التقارير تلقائيًا'),
                value: enabled,
                onChanged: busy ? null : onEnabled),
            AcademyDropdownFormField<int>(
                isExpanded: true,
                key: ValueKey('interval-$interval'),
                initialValue: interval,
                decoration:
                    const InputDecoration(labelText: 'الفاصل بين عمليات الحفظ'),
                items: [
                  for (final n in AcademyReportSchedule.intervals)
                    DropdownMenuItem(value: n, child: Text('كل $n يوم'))
                ],
                onChanged: busy ? null : (n) => onInterval(n!)),
            const SizedBox(height: 12),
            AcademyDropdownFormField<int>(
                isExpanded: true,
                key: ValueKey('retention-$retention'),
                initialValue: retention,
                decoration: const InputDecoration(
                    labelText: 'مدة الاحتفاظ قبل النقل اليدوي للسلة'),
                items: [
                  for (final n in AcademyReportSchedule.retentionOptions)
                    DropdownMenuItem(
                        value: n,
                        child: Text(
                            n == 0 ? 'حفظ دائم (تعطيل الحذف)' : '$n يومًا'))
                ],
                onChanged: busy ? null : (n) => onRetention(n!)),
            const SizedBox(height: 12),
            const Text(
                'تفعيل السياسة يجعل أول تشغيل مستحقًا وفق التوقيت المختار. تغيير السياسة يبطل أي تشغيل سابق غير مكتمل. النقل إلى السلة لا يحدث تلقائيًا.'),
            FilledButton.icon(
                onPressed: busy ? null : onSave,
                icon: const Icon(Icons.save_outlined),
                label: const Text('حفظ السياسة'))
          ])));
}
