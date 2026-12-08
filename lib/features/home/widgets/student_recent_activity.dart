import '../../../app/widgets/academy_app_bar.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import '../../../app/widgets/academy_card.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/academy_select_field.dart';
import '../../../app/widgets/horizon_surfaces.dart';

/// Preview rows for the newest actual learning events; the records are not
/// mutated, cloned with fictitious timestamps, or scored in this widget.
class StudentRecentActivity extends StatelessWidget {
  const StudentRecentActivity(
      {super.key,
      required this.events,
      required this.kind,
      required this.onKind,
      required this.onViewAll,
      this.limit = 5});
  final List<Map<String, String>> events;
  final String kind;
  final ValueChanged<String> onKind;
  final VoidCallback onViewAll;
  final int limit;

  static IconData icon(String? type) => switch (type) {
        'task' => Icons.task_alt_outlined,
        'lesson' => Icons.menu_book_outlined,
        'assessment' => Icons.quiz_outlined,
        _ => Icons.history,
      };
  static String time(String? raw) {
    final at = DateTime.tryParse(raw ?? '')?.toLocal();
    if (at == null) return 'بدون تاريخ';
    final now = DateTime.now();
    final elapsed = now.difference(at);
    if (!elapsed.isNegative && elapsed.inMinutes < 60) {
      return 'منذ ${elapsed.inMinutes} دقيقة';
    }
    if (!elapsed.isNegative && elapsed.inHours < 24) {
      return 'منذ ${elapsed.inHours} ساعة';
    }
    return '${at.year}/${at.month}/${at.day}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final shown =
        (kind == 'all' ? events : events.where((e) => e['kind'] == kind))
            .take(limit)
            .toList();
    return AcademyCard(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HorizonSectionHeader(
                      title: 'آخر نشاط',
                      icon: Icons.history_rounded,
                      subtitle: 'الأحداث المسجلة بتوقيت ومصدر موثق'),
                  const SizedBox(height: 9),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final (id, label) in const [
                      ('all', 'الكل'),
                      ('task', 'مهام'),
                      ('lesson', 'دروس'),
                      ('assessment', 'تقييمات')
                    ])
                      ChoiceChip(
                          label: Text(label),
                          selected: kind == id,
                          onSelected: (_) => onKind(id)),
                  ]),
                  const SizedBox(height: 8),
                  if (shown.isEmpty)
                    const HorizonEmptyState(
                        icon: Icons.history_toggle_off_outlined,
                        title: 'لا توجد أنشطة في هذا الفلتر',
                        body:
                            'ستظهر الأحداث عندما تبدأ التعلم أو تنجز مهمة أو تسجل تقييمًا.'),
                  for (final item in shown)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                                borderRadius:
                                    AcademyDesignMetrics.scaled(context, 13),
                                color: scheme.primary.withValues(alpha: .045),
                                border: Border.all(
                                    color:
                                        scheme.primary.withValues(alpha: .12))),
                            child: Row(children: [
                              Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      borderRadius: AcademyDesignMetrics.scaled(
                                          context, 11),
                                      color: scheme.primary
                                          .withValues(alpha: .14)),
                                  child: Icon(icon(item['kind']),
                                      color: scheme.primary, size: 20)),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(item['title'] ?? 'نشاط مسجل',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                                fontWeight: FontWeight.bold)),
                                    Text(
                                        '${item['detail'] ?? ''} • ${item['source'] ?? ''}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall),
                                  ])),
                              const SizedBox(width: 5),
                              Text(time(item['at']),
                                  style: theme.textTheme.labelSmall),
                            ]))),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                      onPressed: onViewAll,
                      icon: const Icon(Icons.history_rounded),
                      label: const Text('عرض سجل النشاط الكامل')),
                ])));
  }
}

class StudentActivityLogScreen extends StatefulWidget {
  const StudentActivityLogScreen({super.key, required this.events});
  final List<Map<String, String>> events;
  @override
  State<StudentActivityLogScreen> createState() =>
      _StudentActivityLogScreenState();
}

class _StudentActivityLogScreenState extends State<StudentActivityLogScreen> {
  String filter = 'all';
  String period = 'all';
  String keyword = '';
  bool newestFirst = true;
  int page = 0;
  static const perPage = 25;
  List<Map<String, String>> get result {
    final now = DateTime.now();
    final floor = switch (period) {
      'today' => DateTime(now.year, now.month, now.day),
      'week' => DateTime(now.year, now.month, now.day - 6),
      'month' => DateTime(now.year, now.month - 1, now.day),
      _ => null,
    };
    final rows = widget.events.where((e) {
      if (filter != 'all' && e['kind'] != filter) return false;
      if (floor != null) {
        final date = DateTime.tryParse(e['at'] ?? '')?.toLocal();
        if (date == null || date.isBefore(floor)) return false;
      }
      if (keyword.isNotEmpty &&
          !'${e['title']} ${e['detail']} ${e['source']}'
              .toLowerCase()
              .contains(keyword.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
    if (!newestFirst) return rows.reversed.toList();
    return rows;
  }

  void change(void Function() callback) => setState(() {
        callback();
        page = 0;
      });
  @override
  Widget build(BuildContext context) {
    final list = result;
    final start = page * perPage;
    final visible = list.skip(start).take(perPage).toList();
    return Scaffold(
        appBar: AcademyAppBar(title: const Text('متابعة النشاط بالكامل')),
        body: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: ListView(padding: const EdgeInsets.all(18), children: [
                  const HorizonHero(
                      title: 'سجل نشاطك التعليمي',
                      subtitle:
                          'بحث وتصفية وترتيب الأحداث الحقيقية حسب التاريخ والنوع، دون تغيير أي سجل.',
                      icon: Icons.insights_outlined),
                  const SizedBox(height: 13),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      onChanged: (text) => change(() => keyword = text),
                      decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          labelText: 'ابحث في عنوان النشاط أو مصدره')),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    SizedBox(
                        width: 200,
                        child: AcademySelectField<String>(
                          label: 'نوع النشاط',
                          icon: Icons.filter_alt_outlined,
                          value: filter,
                          options: const {
                            'all': 'كل الأنواع',
                            'task': 'مهام',
                            'lesson': 'دروس',
                            'assessment': 'تقييمات'
                          },
                          onChanged: (value) {
                            if (value != null) change(() => filter = value);
                          },
                        )),
                    SizedBox(
                        width: 200,
                        child: AcademySelectField<String>(
                          label: 'الفترة',
                          icon: Icons.date_range_outlined,
                          value: period,
                          options: const {
                            'all': 'كل الفترات',
                            'today': 'اليوم',
                            'week': 'آخر 7 أيام',
                            'month': 'آخر شهر'
                          },
                          onChanged: (value) {
                            if (value != null) change(() => period = value);
                          },
                        )),
                    OutlinedButton.icon(
                        onPressed: () =>
                            change(() => newestFirst = !newestFirst),
                        icon: Icon(newestFirst
                            ? Icons.arrow_downward
                            : Icons.arrow_upward),
                        label: Text(
                            newestFirst ? 'الأحدث أولاً' : 'الأقدم أولاً')),
                    Chip(label: Text('${list.length} حدث مطابق')),
                  ]),
                  const SizedBox(height: 12),
                  if (list.isEmpty)
                    const HorizonEmptyState(
                        icon: Icons.history_toggle_off_outlined,
                        title: 'لا توجد أحداث تطابق هذا البحث'),
                  for (final event in visible)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: HorizonListRow(
                            leading:
                                Icon(StudentRecentActivity.icon(event['kind'])),
                            title: Text(event['title'] ?? 'حدث'),
                            subtitle: Text(
                                '${event['detail']} • ${event['source']} • '
                                '${StudentRecentActivity.time(event['at'])}'))),
                  if (list.length > perPage)
                    Row(children: [
                      IconButton(
                          tooltip: 'الصفحة السابقة',
                          onPressed:
                              page == 0 ? null : () => setState(() => page--),
                          icon: const Icon(Icons.chevron_right)),
                      Text(
                          'صفحة ${page + 1} من ${(list.length / perPage).ceil()}'),
                      IconButton(
                          tooltip: 'الصفحة التالية',
                          onPressed: (page + 1) * perPage >= list.length
                              ? null
                              : () => setState(() => page++),
                          icon: const Icon(Icons.chevron_left)),
                    ]),
                ]))));
  }
}
