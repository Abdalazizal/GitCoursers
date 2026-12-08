import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/text_limits.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/lesson_attachments.dart';
import '../../core/catalog/section_records.dart';
import '../../core/errors/academy_error_text.dart';
import '../../core/storage/local_store.dart';
import 'lesson_attachments_screen.dart';

/// Entry of portfolio system section_03_item_05 «مرفقات الدروس»: the lessons a
/// reader can open, each with how many of its attachments learners may open.
/// Nothing here writes data; the rules live in [LessonAttachments].
class LessonAttachmentsHubScreen extends StatefulWidget {
  const LessonAttachmentsHubScreen(
      {super.key, required this.store, this.canManage = false});
  final LocalStore store;

  /// UI-level local authoring permission, passed to each lesson's screen.
  final bool canManage;

  @override
  State<LessonAttachmentsHubScreen> createState() =>
      _LessonAttachmentsHubScreenState();
}

class _LessonAttachmentsHubScreenState
    extends State<LessonAttachmentsHubScreen> {
  List<Map<String, dynamic>> lessons = [];
  List<Map<String, dynamic>> records = [];
  String? error;
  String query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final issues = AcademyCurriculum.validateNodes(nodes);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      final rows = widget.store.readRecords(LessonAttachments.key);
      final problems = LessonAttachments.validate(rows);
      if (problems.isNotEmpty) throw FormatException(problems.first);
      lessons = [
        for (final node in nodes)
          if (node['type'] == 'lesson' &&
              AcademyCurriculum.isVisible(node['id'].toString(), nodes))
            node
      ]..sort((a, b) => '${a['title']}'.compareTo('${b['title']}'));
      records = rows;
      error = null;
    } catch (e) {
      error = 'تعذر قراءة الدروس والمرفقات بأمان: ${describeError(e)}';
    }
  }

  Future<void> _open(Map<String, dynamic> lesson) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => LessonAttachmentsScreen(
            store: widget.store,
            lessonId: lesson['id'].toString(),
            canManage: widget.canManage)));
    if (mounted) setState(_load);
  }

  String _counts(String lessonId) {
    final live = LessonAttachments.forLesson(records, lessonId);
    final open = live
        .where((row) =>
            LessonAttachments.accessIssue(row,
                editor: false, action: LessonAttachments.preview) ==
            null)
        .length;
    if (!widget.canManage) {
      return live.isEmpty ? 'لا توجد مرفقات' : 'مرفقات يمكنك فتحها: $open';
    }
    return 'المرفقات: ${live.length} · يفتحها الطلاب: $open';
  }

  @override
  Widget build(BuildContext context) {
    final needle = SectionRecords.normalized(query);
    final shown = needle.isEmpty
        ? lessons
        : [
            for (final lesson in lessons)
              if (SectionRecords.normalized('${lesson['title']}')
                  .contains(needle))
                lesson
          ];
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('مرفقات الدروس')),
      body: error != null
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(error!, textAlign: TextAlign.center),
                    TextButton(
                        onPressed: () => setState(_load),
                        child: const Text('إعادة المحاولة')),
                  ])))
          : lessons.isEmpty
              ? const HorizonEmptyState(
                  icon: Icons.attach_file_outlined,
                  title: 'لا توجد دروس منشورة بعد',
                  body:
                      'المرفقات تُضاف إلى درس؛ أنشئ درسًا في المنهج وانشره أولًا.')
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      'اختر درسًا لعرض مرفقاته. يفتح الطالب المرفق فقط إذا كان '
                      'ترخيصه محددًا ولم يُحجب أو يُؤرشف.'),
                  const SizedBox(height: 10),
                  if (lessons.length > 8) ...[
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search_rounded),
                            labelText: 'بحث في الدروس'),
                        onChanged: (value) => setState(() => query = value)),
                    const SizedBox(height: 10),
                  ],
                  if (shown.isEmpty)
                    const Text('لا يطابق البحث أي درس.')
                  else
                    for (final lesson in shown)
                      HorizonPanel(
                          padding: EdgeInsets.zero,
                          margin: const EdgeInsets.only(bottom: 8),
                          child: HorizonListRow(
                              leading: const Icon(Icons.attach_file_outlined),
                              title: Text('${lesson['title']}'),
                              subtitle: Text(_counts(lesson['id'].toString())),
                              trailing: const Icon(Icons.chevron_left_rounded),
                              onTap: () => _open(lesson))),
                ]),
    );
  }
}
