import 'package:flutter/material.dart';
import 'assistant_result_model.dart';

class AssistantResultPanel extends StatelessWidget {
  const AssistantResultPanel({super.key, required this.result});
  final AssistantResultModel result;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(
            child: ListTile(
                leading: const Icon(Icons.speed),
                title: Text(
                    'طلبات اليوم: ${result.quota['used']} / ${result.quota['limit']}'),
                subtitle: Text('UTC: ${result.quota['dayUtc']}'))),
        if (!result.local) ...[
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            switch (result.mode) {
                              'summarize' => 'ملخص مولد للدرس — يحتاج مراجعة',
                              'practice' =>
                                'أسئلة تدريب مولدة — للمراجعة الذاتية وليست اختبارًا',
                              _ => 'إجابة مولدة — تحتاج مراجعة',
                            },
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 10),
                        SelectableText(result.answer ?? '')
                      ]))),
          Card(
              child: ListTile(
                  leading: const Icon(Icons.fact_check_outlined),
                  title: Text(switch (result.citationReview['status']) {
                    'references_present' => 'توجد رموز مراجع معروفة',
                    'unknown_reference' => 'توجد مراجع غير معروفة',
                    _ => 'لا توجد مراجع مطابقة'
                  }),
                  subtitle:
                      const Text('الفحص شكلي للرموز ولا يثبت صحة الاستنتاج.'))),
        ],
        if (result.local && result.extract.isNotEmpty)
          _lines(context, 'ملخص استخراجي: أول جملة من كل فقرة منشورة',
              result.extract, Icons.short_text_rounded),
        if (result.local && result.prompts.isNotEmpty)
          _lines(context, 'أسئلة مراجعة ذاتية (قوالب ثابتة من عناوين الدرس)',
              result.prompts, Icons.quiz_outlined),
        Text(
            result.local
                ? 'نتائج البحث المحلي في النص المنشور'
                : 'المقاطع التي أُرسلت إلى المزود',
            style: Theme.of(context).textTheme.titleMedium),
        for (final source in result.sources)
          Card(
              child: ListTile(
                  title: Text(
                      '[${source['id']}] ${source['title']} — فقرة ${source['paragraph']}'),
                  subtitle: SelectableText('${source['excerpt']}'))),
      ]);

  Widget _lines(BuildContext context, String title, List<String> lines,
          IconData icon) =>
      Card(
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(icon, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(title,
                              style: Theme.of(context).textTheme.titleMedium)),
                    ]),
                    const SizedBox(height: 8),
                    for (final (i, line) in lines.indexed)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: SelectableText('${i + 1}. $line')),
                  ])));
}
