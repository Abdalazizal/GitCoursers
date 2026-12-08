import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/knowledge/sync_run_monitor.dart';

class SyncRunMonitorCard extends StatefulWidget {
  const SyncRunMonitorCard(
      {super.key,
      required this.monitor,
      required this.uid,
      required this.allowed,
      required this.title});
  final SyncRunMonitor monitor;
  final String uid, title;
  final bool Function() allowed;
  @override
  State<SyncRunMonitorCard> createState() => _MonitorState();
}

class _MonitorState extends State<SyncRunMonitorCard> {
  static const labels = {
    'started': 'بدأت المحاولة',
    'success': 'اكتملت المطابقة',
    'no_data': 'لا توجد بيانات للمزامنة',
    'draft_pending': 'مؤجلة بسبب مسودة محلية',
    'local_changed': 'مؤجلة بسبب تغير البيانات المحلية',
    'interrupted': 'توقفت المحاولة قبل تأكيد النتيجة',
    'paused': 'توقفت بسبب تعارض أو خطأ'
  };
  String filter = 'all';
  int page = 0;
  bool clearing = false;
  bool get active => mounted && widget.allowed();
  Future<void> _clear() async {
    if (!active || clearing) return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('مسح سجل المزامنة المحلي؟'),
                content: const Text(
                    'لا يتغير محتوى المستندات أو القوالب أو البيانات السحابية.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('مسح'))
                ]));
    if (!active || yes != true) return;
    setState(() => clearing = true);
    try {
      await widget.monitor.clearDurable(widget.uid, stillValid: () => active);
      if (active) setState(() => page = 0);
    } catch (_) {
      if (active && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر مسح السجل؛ أعد المحاولة.')));
      }
    } finally {
      if (mounted) setState(() => clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.monitor,
      builder: (context, _) {
        if (!widget.allowed()) return const SizedBox.shrink();
        final rows = widget.monitor.events(widget.uid),
            theme = Theme.of(context),
            filtered = rows
                .where((r) =>
                    filter == 'all' ||
                    filter == 'unconfirmed' &&
                        r.cloudWriteAttempted &&
                        r.status != 'success' ||
                    r.status == filter)
                .toList();
        final pages = filtered.isEmpty ? 1 : (filtered.length + 9) ~/ 10,
            p = page.clamp(0, pages - 1).toInt();
        final succeeded = rows.where((r) => r.status == 'success').length,
            unconfirmed = rows
                .where((r) => r.cloudWriteAttempted && r.status != 'success')
                .length;
        return Card(
            child: ExpansionTile(
                leading: const Icon(Icons.monitor_heart_outlined),
                title: Text(widget.title),
                subtitle: Text(rows.isEmpty
                    ? 'لا توجد محاولات مسجلة'
                    : labels[rows.first.status] ?? 'حالة غير معروفة'),
                children: [
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(widget.monitor.durable
                      ? 'آخر 100 حدث محفوظ على هذا الجهاز لكل حساب. بيانات وصفية فقط، وليست سجل تدقيق سحابي.'
                      : 'آخر 20 حدثًا في ذاكرة التطبيق فقط.')),
              if (widget.monitor.storageError(widget.uid))
                const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text(
                        'تعذر حفظ بعض الأحداث محليًا؛ قد لا تظهر بعد إغلاق التطبيق.')),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: HorizonFlow(spacing: 8, runSpacing: 8, children: [
                    HorizonInfoChip(label: Text('الأحداث ${rows.length}')),
                    HorizonInfoChip(label: Text('نجاح $succeeded')),
                    HorizonInfoChip(label: Text('غير مؤكدة $unconfirmed'))
                  ])),
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: AcademyDropdownFormField<String>(
                      initialValue: filter,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'تصفية الأحداث'),
                      items: [
                        const DropdownMenuItem(
                            value: 'all', child: Text('جميع الأحداث')),
                        const DropdownMenuItem(
                            value: 'unconfirmed',
                            child: Text('كتابات غير مؤكدة')),
                        for (final entry in labels.entries)
                          DropdownMenuItem(
                              value: entry.key, child: Text(entry.value))
                      ],
                      onChanged: (v) => setState(() {
                            filter = v ?? 'all';
                            page = 0;
                          }))),
              if (rows.isNotEmpty)
                HorizonFlow(spacing: 8, children: [
                  TextButton.icon(
                      onPressed: clearing ? null : _clear,
                      icon: const Icon(Icons.clear_all),
                      label: const Text('مسح السجل')),
                  TextButton.icon(
                      onPressed: () => Clipboard.setData(ClipboardData(
                          text: filtered
                              .map((r) =>
                                  '${r.at.toUtc().toIso8601String()} | ${labels[r.status]} | ${r.revision ?? "-"} | ${r.cloudWriteAttempted}')
                              .join('\n'))),
                      icon: const Icon(Icons.copy),
                      label: const Text('نسخ النتائج المصفاة'))
                ]),
              for (final row in filtered.skip(p * 10).take(10))
                ListTile(
                    dense: true,
                    leading: Icon(
                        row.status == 'success'
                            ? Icons.check_circle_outline
                            : row.status == 'paused' ||
                                    row.status == 'interrupted'
                                ? Icons.info_outline
                                : Icons.schedule,
                        color: row.status == 'paused'
                            ? theme.colorScheme.error
                            : theme.colorScheme.primary),
                    title: Text(labels[row.status] ?? 'حالة غير معروفة'),
                    subtitle: Text(
                        '${row.at.toLocal().toString().split('.').first}${row.revision == null ? '' : ' • مراجعة ${row.revision}'}${row.added == null ? '' : ' • إضافات محلية ${row.added}'}${row.cloudWriteAttempted && row.status != 'success' ? ' • قد تكون الكتابة السحابية تمت؛ حدّث قبل المحاولة' : ''}')),
              if (filtered.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('لا توجد نتائج مطابقة.')),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(
                    tooltip: 'الصفحة السابقة',
                    onPressed:
                        p == 0 ? null : () => setState(() => page = p - 1),
                    icon: const Icon(Icons.chevron_right)),
                Text('${p + 1} / $pages'),
                IconButton(
                    tooltip: 'الصفحة التالية',
                    onPressed: p + 1 >= pages
                        ? null
                        : () => setState(() => page = p + 1),
                    icon: const Icon(Icons.chevron_left))
              ])
            ]));
      });
}
