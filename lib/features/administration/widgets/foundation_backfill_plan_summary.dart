import 'package:flutter/material.dart';

class FoundationBackfillPlanSummary extends StatelessWidget {
  const FoundationBackfillPlanSummary({super.key, required this.job});
  final Map<String, dynamic> job;
  static const labels = {
    'ready': 'جاهزة للمعاينة',
    'pending': 'بانتظار قرار المسؤول',
    'executing': 'قيد التنفيذ',
    'complete': 'انتهى المرور',
    'cancelled': 'ملغاة',
    'capped': 'بلغت حد الصفحات'
  };
  @override
  Widget build(BuildContext context) {
    final counts = Map<String, dynamic>.from(job['counts'] as Map);
    final pending = job['pending'] as Map?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
          child: ListTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: Text(job['expired'] == true
                  ? 'انتهت صلاحية الخطة'
                  : labels[job['status']] ?? 'غير معروفة'),
              subtitle: Text(
                  'الدورة: ${job['courseId']}\nالشعبة: ${job['cohortId']}\nالمراجعة: ${job['revision']} • الدرس الحالي: ${job['lessonId'] ?? '—'}'))),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final item in {
          'pages': 'دفعات تمت معالجتها',
          'directoryPages': 'طلبات تصفح الدروس',
          'catalogExcluded': 'ملاحظات استبعاد في دليل الدروس (قد تتكرر)',
          'scanned': 'سجلات فُحصت (تتكرر عبر الدروس)',
          'claimed': 'مشاركات مُنحت وفق النتائج المؤكدة',
          'points': 'نقاط مُنحت وفق النتائج المؤكدة',
          'skipped': 'دفعات متجاوزة',
          'partial': 'دفعات جزئية',
          'excluded': 'سجلات مستبعدة',
          'blocked': 'حالات تعذر اعتمادها',
          'recoveries': 'استرداد بعد انقطاع'
        }.entries)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${counts[item.key]}',
                            style: Theme.of(context).textTheme.titleLarge),
                        Text(item.value)
                      ])))
      ]),
      if (pending != null)
        Card(
            child: ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: Text(
                    'المعاينة: ${pending['eligible']} مشاركة • ${pending['points']} نقطة'),
                subtitle: Text(
                    '${pending['students']} طلاب مؤهلون من ${pending['scanned']} سجلًا مفحوصًا. تعذر اعتماد ${pending['blocked']} سجلًا. ${pending['partial'] == true ? 'معاينة جزئية؛ يمكن إعادة فحص السجلات لاحقًا.' : ''}'))),
      if ((counts['recoveries'] as num) > 0)
        const Text(
            'قد تكون بعض المنح السابقة قد تمت قبل انقطاع التنفيذ؛ العدادات هنا لا تعوض سجل الترحيل الرسمي. راجع السجل قبل إعادة المعالجة.'),
      if (job['status'] == 'complete')
        const Text(
            'انتهى المرور على الصفحات المتاحة أثناء الخطة، وليس إثبات ترحيل كامل لجميع الطلاب أو الدروس. راجع الدفعات المتجاوزة والجزئية.'),
    ]);
  }
}
