import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/academy_dropdown.dart';
import '../../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../core/home/student_dashboard_queue.dart';

/// Dashboard-level task triage; source records remain untouched.
class StudentDashboardTaskQueue extends StatefulWidget {
  const StudentDashboardTaskQueue(
      {super.key,
      required this.tasks,
      required this.onOpenPlan,
      required this.onNewTask,
      required this.onComplete,
      required this.onReschedule,
      this.busy = false});
  final List<Map<String, dynamic>> tasks;
  final VoidCallback onOpenPlan;
  final VoidCallback onNewTask;
  final ValueChanged<Map<String, dynamic>> onComplete;
  final ValueChanged<Map<String, dynamic>> onReschedule;
  final bool busy;

  @override
  State<StudentDashboardTaskQueue> createState() =>
      _StudentDashboardTaskQueueState();
}

class _StudentDashboardTaskQueueState extends State<StudentDashboardTaskQueue> {
  String scope = 'actionable';
  String search = '';
  String priority = 'all';
  String order = 'smart';
  int limit = 12;
  final TextEditingController searchController = TextEditingController();

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final counts = StudentDashboardQueue.counts(widget.tasks, now);
    final workload = StudentDashboardQueue.workload(widget.tasks, now);
    final matching = StudentDashboardQueue.matchingCount(widget.tasks,
        now: now, search: search, scope: scope, priority: priority);
    final tasks = StudentDashboardQueue.select(widget.tasks,
        now: now,
        search: search,
        scope: scope,
        priority: priority,
        order: order,
        limit: limit);
    return HorizonPanel(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.fact_check_outlined, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                    child: Text('أولويات التنفيذ',
                        style: Theme.of(context).textTheme.titleLarge)),
                IconButton(
                    tooltip: 'فتح الدروس والخطة',
                    onPressed: widget.onOpenPlan,
                    icon: const Icon(Icons.open_in_new_rounded)),
              ]),
              const SizedBox(height: 8),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                _stat(context, 'متأخرة', counts['overdue']!,
                    Icons.warning_amber_rounded),
                _stat(context, 'اليوم', counts['today']!, Icons.today_rounded),
                _stat(context, 'قادمة', counts['upcoming']!,
                    Icons.event_available_outlined),
                _stat(context, 'منجزة', counts['done']!,
                    Icons.check_circle_outline),
              ]),
              if (counts['invalid']! > 0)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                        'تنبيه: ${counts['invalid']} مهمة بتواريخ غير صالحة لم تُعرض. لم تُحذف بياناتها.',
                        style: TextStyle(color: colors.error))),
              const SizedBox(height: 10),
              Semantics(
                  label: 'نسبة إنجاز المهام',
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            'الإنجاز: ${workload['completionPercent']}٪ • المتبقي: ${_duration(workload['pendingSeconds']!)} • المتأخر: ${_duration(workload['overdueSeconds']!)}'),
                        const SizedBox(height: 5),
                        LinearProgressIndicator(
                            value: workload['completionPercent']! / 100),
                      ])),
              if (workload['invalidDuration']! > 0)
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                        'يوجد ${workload['invalidDuration']} سجل بمدة غير صالحة؛ لم يُحتسب ضمن عبء الدراسة.',
                        style: TextStyle(color: colors.error))),
              const SizedBox(height: 10),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: searchController,
                  onChanged: (value) => setState(() => search = value),
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'ابحث في المهام والملاحظات',
                      border: OutlineInputBorder())),
              const SizedBox(height: 10),
              Wrap(spacing: 7, runSpacing: 6, children: [
                for (final item in const [
                  ('actionable', 'العاجل والقريب'),
                  ('overdue', 'المتأخرة'),
                  ('today', 'اليوم'),
                  ('week', 'الأسبوع'),
                  ('all', 'جميع المواعيد')
                ])
                  ChoiceChip(
                      label: Text(item.$2),
                      selected: scope == item.$1,
                      onSelected: (_) => setState(() => scope = item.$1)),
              ]),
              const SizedBox(height: 8),
              Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AcademyDropdown<String>(
                        value: priority,
                        hint: const Text('الأولوية'),
                        items: const [
                          ('all', 'كل الأولويات'),
                          ('urgent', 'عاجلة'),
                          ('high', 'مرتفعة'),
                          ('normal', 'عادية'),
                          ('low', 'منخفضة')
                        ]
                            .map((e) => DropdownMenuItem(
                                value: e.$1, child: Text(e.$2)))
                            .toList(),
                        onChanged: (value) =>
                            setState(() => priority = value ?? 'all')),
                    AcademyDropdown<String>(
                        value: order,
                        items: const [
                          ('smart', 'ترتيب ذكي'),
                          ('date', 'حسب الموعد'),
                          ('priority', 'حسب الأولوية'),
                          ('title', 'حسب العنوان')
                        ]
                            .map((e) => DropdownMenuItem(
                                value: e.$1, child: Text(e.$2)))
                            .toList(),
                        onChanged: (value) =>
                            setState(() => order = value ?? 'smart')),
                    TextButton.icon(
                        onPressed: () => setState(() {
                              scope = 'actionable';
                              search = '';
                              searchController.clear();
                              priority = 'all';
                              order = 'smart';
                              limit = 12;
                            }),
                        icon: const Icon(Icons.restart_alt),
                        label: const Text('إعادة الضبط')),
                  ]),
              const SizedBox(height: 8),
              Text('النتائج المعروضة: ${tasks.length} من $matching مهمة مطابقة',
                  style: Theme.of(context).textTheme.labelMedium),
              if (tasks.isEmpty)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                        'لا توجد مهام مطابقة. يمكنك تغيير المرشح أو إنشاء مهمة جديدة.')),
              for (final task in tasks)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ListTile(
                      tileColor:
                          colors.surfaceContainerHighest.withValues(alpha: .35),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              AcademyDesignMetrics.scaled(context, 14)),
                      leading: Icon(
                          task['priority'] == 'urgent'
                              ? Icons.priority_high_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: colors.primary),
                      title: Text('${task['title'] ?? 'مهمة بدون عنوان'}',
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                          '${task['date'] ?? ''} • ${_priority(task['priority'])}'
                          '${(task['notes'] is String && (task['notes'] as String).trim().isNotEmpty) ? ' • ${task['notes']}' : ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                            tooltip: 'تأجيل المهمة',
                            onPressed: widget.busy
                                ? null
                                : () => widget.onReschedule(task),
                            icon: const Icon(Icons.event_repeat_outlined)),
                        IconButton(
                            tooltip: 'تسجيل إنجاز المهمة',
                            onPressed: widget.busy
                                ? null
                                : () => widget.onComplete(task),
                            icon: const Icon(Icons.check_circle_outline)),
                      ]),
                      onTap: widget.busy ? null : () => widget.onComplete(task),
                    )),
              if (tasks.isNotEmpty)
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                        onPressed: () async {
                          final content = tasks
                              .map((task) =>
                                  '${task['date'] ?? ''} | ${task['title'] ?? ''} | ${_priority(task['priority'])}')
                              .join('\n');
                          await Clipboard.setData(ClipboardData(text: content));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'تم نسخ المهام المعروضة إلى الحافظة')));
                        },
                        icon: const Icon(Icons.copy_all_outlined),
                        label: const Text('نسخ القائمة المعروضة'))),
              if (tasks.length < matching)
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                        onPressed: () => setState(() => limit += 12),
                        icon: const Icon(Icons.expand_more),
                        label: const Text('عرض المزيد'))),
              const SizedBox(height: 12),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    onPressed: widget.onNewTask,
                    icon: const Icon(Icons.add),
                    label: const Text('مهمة جديدة')),
                OutlinedButton.icon(
                    onPressed: widget.onOpenPlan,
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: const Text('الدروس والخطة')),
              ]),
            ])));
  }

  String _duration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    return hours > 0 ? '$hours س $minutes د' : '$minutes د';
  }

  Widget _stat(BuildContext context, String label, int count, IconData icon) =>
      HorizonInfoChip(
          avatar: Icon(icon, size: 17), label: Text('$label: $count'));

  String _priority(Object? value) => switch (value) {
        'urgent' => 'عاجلة',
        'high' => 'مرتفعة',
        'low' => 'منخفضة',
        _ => 'عادية',
      };
}
