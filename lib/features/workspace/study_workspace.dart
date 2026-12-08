import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/storage/workspace_backup_cipher.dart';
import 'workspace_backup_password_dialog.dart';
import '../../core/storage/workspace_restore_plan.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../core/academy/media_viewing_history.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/academy/offline_study_packs.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/lesson_reading.dart';
import '../../core/academy/lesson_attachments.dart';
import '../../core/academy/curriculum_revisions.dart';
import '../../core/home/home_event_log.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/knowledge/knowledge_studio.dart';
import '../../core/knowledge/knowledge_editor_drafts.dart';
import '../../core/knowledge/knowledge_templates.dart';
import '../../core/calendar/academic_calendar.dart';
import '../../core/library/library_catalog.dart';
import '../../core/projects/project_tracker.dart';
import '../../core/labs/science_models.dart';
import '../../core/home/home_goals.dart';
import '../../core/home/home_resume.dart';
import '../../core/home/home_journey.dart';
import '../../core/home/home_focus.dart';
import '../../core/home/home_alerts.dart';
import '../../core/home/home_theme_backup.dart';
import 'assessment_insights_screen.dart';
import '../../core/home/home_hub.dart';
import '../../core/home/dashboard_settings.dart';
import '../../core/learning/study_plan.dart';
import '../../core/catalog/section_repository.dart';
import '../../core/catalog/catalog_preferences.dart';
import '../../core/catalog/section_view_preferences.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import '../../core/catalog/catalog_workspace_collections.dart';
import 'cloud_sync_screen.dart';
import 'dart:convert';
import 'unified_progress_screen.dart';
import 'study_planner_screen.dart';
import '../../core/learning/study_planner.dart';
import 'progress_dashboard_screen.dart';
import '../../core/learning/progress_dashboard.dart';
import 'spaced_review_screen.dart';
import '../../core/learning/spaced_review.dart';
import 'assessment_screen.dart';
import '../../core/learning/assessment_engine.dart';
import 'book_publishing_studio.dart';
import 'media_studio.dart';
import '../../core/content/media_transcript.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/content/book_file_importer.dart';
import 'package:flutter/material.dart';
import '../../core/storage/local_store.dart';
import '../../core/storage/backup_codec.dart';
import '../../core/content/lesson_builder.dart';
import '../../core/content/book_restorer.dart';
import '../learning/learning_graph_screen.dart';
import '../learning/content_links_screen.dart';
import '../../core/learning/content_links.dart';
import '../../core/learning/learning_graph.dart';
import '../../core/learning/lesson_progress.dart';

import '../../core/errors/academy_error_text.dart';

/// Local-first knowledge studio. All records are stored on the current device.
/// Action to run as soon as the workspace opens (used by the Settings menu
/// entries for backup, restore and synchronisation).
enum WorkspaceStartAction { backup, restore, cloudSync }

class StudyWorkspace extends StatefulWidget {
  const StudyWorkspace({super.key, required this.store, this.startAction});
  final LocalStore store;
  final WorkspaceStartAction? startAction;
  @override
  State<StudyWorkspace> createState() => _StudyWorkspaceState();
}

class _Collection {
  const _Collection(this.key, this.title, this.icon, this.fields);
  final String key, title;
  final IconData icon;
  final List<String> fields;
}

const _collections = <_Collection>[
  _Collection('stage3_notes', 'الملخصات', Icons.edit_note,
      ['العنوان', 'المحتوى', 'المادة', 'الوسوم']),
  _Collection('stage3_tasks', 'المهام', Icons.task_alt,
      ['العنوان', 'التفاصيل', 'المادة', 'الموعد YYYY-MM-DD']),
  _Collection('stage3_books', 'المكتبة', Icons.menu_book,
      ['العنوان', 'المؤلف', 'المادة', 'رابط أو مرجع الملف']),
  _Collection('stage3_courses', 'الدورات', Icons.school,
      ['العنوان', 'الوصف', 'التخصص', 'المخرجات العملية']),
  _Collection('stage3_projects', 'المشاريع التطبيقية', Icons.science,
      ['العنوان', 'المشكلة', 'الخطوات العملية', 'النتيجة المتوقعة']),
  _Collection('stage3_cards', 'بطاقات المراجعة', Icons.style,
      ['السؤال', 'الإجابة', 'المادة', 'الوسوم']),
  _Collection('stage3_questions', 'بنك الأسئلة', Icons.quiz,
      ['السؤال', 'الإجابة الصحيحة', 'المادة', 'التفسير']),
  _Collection('stage3_goals', 'الأهداف', Icons.flag,
      ['العنوان', 'النتيجة المطلوبة', 'المادة', 'الموعد YYYY-MM-DD']),
  _Collection('stage3_experiments', 'دفتر التجارب', Icons.biotech,
      ['عنوان التجربة', 'الفرضية', 'المنهج والخطوات', 'النتائج والملاحظات']),
  _Collection('stage3_research', 'الأبحاث العلمية', Icons.science_outlined,
      ['عنوان البحث', 'سؤال البحث', 'المنهجية', 'المراجع والنتائج']),
  _Collection('stage3_skills', 'المهارات والكفاءات', Icons.workspace_premium,
      ['اسم المهارة', 'معيار الإتقان', 'التخصص', 'دليل الإنجاز']),
  _Collection('stage3_cases', 'دراسات الحالة', Icons.account_tree,
      ['عنوان الحالة', 'السياق والمشكلة', 'التحليل', 'الحل والدروس المستفادة']),
  _Collection('stage3_ideas', 'حاضنة الابتكار', Icons.lightbulb_outline,
      ['عنوان الفكرة', 'المشكلة المستهدفة', 'النموذج الأولي', 'خطة التجربة']),
  _Collection(
      'stage3_school_levels', 'المراحل والمستويات الدراسية', Icons.stairs, [
    'المرحلة أو الصف',
    'وصف المستوى',
    'المواد المرتبطة',
    'المهارات المستهدفة'
  ]),
  _Collection('stage3_interactive_lessons', 'الدروس التفاعلية', Icons.touch_app,
      ['عنوان الدرس', 'المحتوى المنظم', 'المادة والمستوى', 'النشاط التطبيقي']),
  _Collection('stage3_study_schedule', 'جدول المذاكرة', Icons.calendar_month,
      ['عنوان الجلسة', 'خطة الجلسة', 'المادة', 'الموعد YYYY-MM-DD']),
  _Collection('stage3_family', 'متابعة الأسرة (على هذا الجهاز)',
      Icons.family_restroom, [
    'اسم المتعلم أو رمزه',
    'هدف المتابعة',
    'ملاحظات الأسرة',
    'قواعد وقت الاستخدام'
  ]),
  _Collection('stage3_restored_books', 'مصنع الكتب المنسقة', Icons.auto_stories,
      ['عنوان الكتاب', 'النسخة المنسقة', 'المؤلف', 'ملاحظات الجودة']),
  _Collection(
      'stage3_restoration', 'مشاريع ترميم المحتوى', Icons.auto_fix_high, [
    'عنوان المشروع',
    'النص أو وصف الفيديو الأصلي',
    'خطة التنظيم والتحسين',
    'ملاحظات المراجعة والجودة'
  ]),
];

class _StudyWorkspaceState extends State<StudyWorkspace> {
  @override
  void initState() {
    super.initState();
    final action = widget.startAction;
    if (action == null) return;
    // After the first frame so dialogs and routes have a context to use.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (action) {
        case WorkspaceStartAction.backup:
          _backup();
        case WorkspaceStartAction.restore:
          _restore();
        case WorkspaceStartAction.cloudSync:
          _openCloudSync();
      }
    });
  }

  late final Map<String, List<Map<String, dynamic>>> data = {
    for (final c in _collections) c.key: _safeRead(c.key),
  };
  String search = '';
  String globalSearch = '';
  bool onlyDue = false;
  bool showOverview = true;
  final Set<String> _unreadableCollections = {};
  int selected = 0;
  List<Map<String, dynamic>> _safeRead(String key) {
    try {
      return widget.store.readRecords(key);
    } catch (_) {
      _unreadableCollections.add(key);
      return [];
    }
  }

  Future<void> _persist(_Collection c) async {
    try {
      if (_unreadableCollections.contains(c.key)) {
        throw StateError(
            'تعذر قراءة بيانات هذا القسم؛ صدّر نسخة من التخزين قبل التعديل');
      }
      await widget.store.writeRecords(c.key, data[c.key]!);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('تعذّر حفظ البيانات: ${describeError(error)}')));
      }
    }
  }

  bool _due(Map<String, dynamic> record) {
    final date = DateTime.tryParse(record['nextReview']?.toString() ?? '');
    return date == null || !date.isAfter(DateTime.now());
  }

  int get dueCount => data['stage3_cards']!.where(_due).length;
  int get pendingTasks =>
      data['stage3_tasks']!.where((e) => e['done'] != true).length;
  void _notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _openDueReview() {
    final cards = data['stage3_cards']!;
    final index = cards.indexWhere(_due);
    if (index < 0) {
      _notify('ممتاز! لا توجد بطاقات مستحقة الآن');
      return;
    }
    setState(() {
      selected = _collections.indexWhere((c) => c.key == 'stage3_cards');
      onlyDue = true;
      search = '';
    });
    _showAnswer(cards[index], index);
  }

  void _globalFind(String query) {
    setState(() {
      globalSearch = query.trim();
      showOverview = false;
    });
  }

  Future<void> _createStructuredLesson() async {
    final title = TextEditingController();
    final source = TextEditingController();
    try {
      final approved = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, source],
              child: AlertDialog(
                title: const Text('تحويل نص إلى درس منظم — محلياً'),
                content: SizedBox(
                    width: 640,
                    child: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: title,
                          decoration:
                              const InputDecoration(labelText: 'عنوان الدرس')),
                      const SizedBox(height: 12),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.bulk)
                          ],
                          controller: source,
                          minLines: 6,
                          maxLines: 12,
                          decoration: const InputDecoration(
                              labelText: 'ألصق النص الأصلي',
                              border: OutlineInputBorder())),
                      const SizedBox(height: 8),
                      const Text(
                          'ينظم الفقرات ويضيف قالب أهداف وأنشطة وأسئلة؛ لا يصحح الحقائق أو يحسن الصوت والفيديو.'),
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إنشاء الدرس'))
                ],
              )));
      if (approved != true) return;
      if (title.text.trim().isEmpty || source.text.trim().isEmpty) {
        _notify('أدخل عنواناً ونصاً قبل المتابعة');
        return;
      }
      final content = LessonBuilder.build(title.text, source.text);
      final c = _collections
          .firstWhere((item) => item.key == 'stage3_interactive_lessons');
      data[c.key]!.insert(0, {
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'title': title.text.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
        'field0': title.text.trim(),
        'field1': content,
        'field2': '',
        'field3': '',
        'sourceText': source.text,
        'processingMethod': 'local_template_v1',
      });
      await _persist(c);
      if (!mounted) return;
      setState(() {
        selected = _collections.indexOf(c);
        search = '';
        globalSearch = '';
      });
      _notify('تم إنشاء درس قابل للتعديل مع الاحتفاظ بالنص الأصلي');
    } finally {
      title.dispose();
      source.dispose();
    }
  }

  Future<void> _importBookFile(
      TextEditingController source, TextEditingController title) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'txt', 'md'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      if (file.size > BookFileImporter.maxBytes) {
        _notify('حجم الملف يتجاوز الحد المسموح (15 ميجابايت)');
        return;
      }
      if (file.bytes == null) {
        _notify('تعذر قراءة الملف من الجهاز؛ حاول اختيار ملف آخر');
        return;
      }
      final imported = BookFileImporter.extract(file.name, file.bytes!);
      if (!mounted) return;
      source.text = imported.text;
      if (title.text.trim().isEmpty) {
        title.text = file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      }
      _notify(imported.warnings.isEmpty
          ? 'تم استيراد النص؛ راجعه قبل التنظيم'
          : 'تم الاستيراد؛ راجع ترتيب الفقرات والجداول قبل الحفظ');
    } on FormatException catch (error) {
      _notify(error.message);
    } catch (error) {
      _notify('تعذر استيراد الملف: ${describeError(error)}');
    }
  }

  Future<void> _restoreBook() async {
    final title = TextEditingController();
    final author = TextEditingController();
    final source = TextEditingController();
    try {
      final approved = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, author, source],
              child: AlertDialog(
                title: const Text('مصنع الكتب — تنظيم النص محلياً'),
                content: SizedBox(
                    width: 680,
                    child: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: title,
                          decoration:
                              const InputDecoration(labelText: 'عنوان الكتاب')),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: author,
                          decoration: const InputDecoration(
                              labelText: 'المؤلف (اختياري)')),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _importBookFile(source, title),
                        icon: const Icon(Icons.upload_file),
                        label: const Text('استيراد PDF أو TXT أو MD'),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.bulk)
                          ],
                          controller: source,
                          minLines: 8,
                          maxLines: 14,
                          decoration: const InputDecoration(
                              labelText: 'ألصق نص الكتاب المستخرج',
                              border: OutlineInputBorder())),
                      const SizedBox(height: 8),
                      const Text(
                          'يستخرج النص من PDF النصي وTXT وMD. ملفات PDF المصورة تحتاج OCR؛ راجع ترتيب النص والجداول بعد الاستيراد. يُحفظ الأصل النصي منفصلاً.'),
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تنظيم ومعاينة'))
                ],
              )));
      if (approved != true || !mounted) return;
      late final BookRestoration result;
      try {
        result = BookRestorer.restore(
            title: title.text, author: author.text, source: source.text);
      } on FormatException catch (e) {
        _notify(e.message);
        return;
      }
      final save = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('معاينة الكتاب المنسق'),
                content: SizedBox(
                    width: 760,
                    height: 480,
                    child: Column(children: [
                      if (result.warnings.isNotEmpty)
                        Text(result.warnings.join(' | '),
                            style: TextStyle(
                                color: Theme.of(ctx).colorScheme.error)),
                      Text(
                          'تم اكتشاف ${result.chapters.length} فصول — يمكنك مراجعة النص قبل الحفظ'),
                      const SizedBox(height: 8),
                      Expanded(
                          child: SingleChildScrollView(
                              child: SelectableText(result.markdown))),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حفظ نسخة جديدة'))
                ],
              ));
      if (save != true || !mounted) return;
      final c = _collections
          .firstWhere((item) => item.key == 'stage3_restored_books');
      data[c.key]!.insert(0, {
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'title': title.text.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
        'field0': title.text.trim(),
        'field1': result.markdown,
        'field2': author.text.trim(),
        'field3': result.warnings.join(' | '),
        'sourceText': result.original,
        'processingMethod': 'offline_book_layout_v2_file_import',
        'chapterCount': result.chapters.length,
      });
      await _persist(c);
      if (!mounted) return;
      setState(() {
        selected = _collections.indexOf(c);
        search = '';
        globalSearch = '';
      });
      _notify('حُفظ الكتاب المنسق مع النص الأصلي؛ افتحه للتعديل.');
    } finally {
      title.dispose();
      author.dispose();
      source.dispose();
    }
  }

  bool _validDate(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
    final parsed = DateTime.tryParse(value);
    return parsed != null && parsed.toIso8601String().startsWith(value);
  }

  Future<void> _edit(_Collection c, [int? index]) async {
    final old = index == null ? <String, dynamic>{} : data[c.key]![index];
    final controllers = [
      for (var i = 0; i < c.fields.length; i++)
        TextEditingController(
            text: (old['field$i'] ??
                        (i == 0
                            ? old['title']
                            : i == 1
                                ? old['body']
                                : ''))
                    ?.toString() ??
                '')
    ];
    final result = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(index == null
                    ? 'إضافة إلى ${c.title}'
                    : 'تعديل ${c.title}'),
                content: SizedBox(
                    width: 560,
                    child: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      for (var i = 0; i < c.fields.length; i++)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: controllers[i],
                                maxLines: i == 1 || i == 2 ? 4 : 1,
                                decoration: InputDecoration(
                                    labelText: c.fields[i],
                                    border: const OutlineInputBorder())))
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حفظ'))
                ]));
    if (result == true && controllers.first.text.trim().isEmpty) {
      _notify('العنوان مطلوب قبل الحفظ');
    }
    if (result == true && controllers.first.text.trim().isNotEmpty) {
      if ((c.key == 'stage3_tasks' ||
              c.key == 'stage3_goals' ||
              c.key == 'stage3_study_schedule') &&
          controllers[3].text.trim().isNotEmpty &&
          !_validDate(controllers[3].text.trim())) {
        _notify('اكتب الموعد بصيغة YYYY-MM-DD');
        for (final controller in controllers) {
          controller.dispose();
        }
        return;
      }
      final item = <String, dynamic>{
        ...old,
        'id': old['id'] ?? DateTime.now().microsecondsSinceEpoch.toString(),
        'title': controllers.first.text.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
        for (var i = 0; i < controllers.length; i++)
          'field$i': controllers[i].text.trim()
      };
      if (index == null) {
        data[c.key]!.insert(0, item);
      } else {
        data[c.key]![index] = item;
      }
      await _persist(c);
    }
    for (final controller in controllers) {
      controller.dispose();
    }
  }

  Future<void> _delete(_Collection c, int index) async {
    final yes = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد الحذف'),
                content: const Text('هل تريد حذف هذا العنصر نهائياً؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (yes != true) return;
    data[c.key]!.removeAt(index);
    await _persist(c);
  }

  Future<void> _toggle(_Collection c, int index) async {
    final item = data[c.key]![index];
    item['done'] = item['done'] != true;
    await _persist(c);
  }

  Future<void> _review(int index, bool remembered) async {
    final c = _collections.firstWhere((c) => c.key == 'stage3_cards');
    final item = data[c.key]![index];
    final previous = (item['intervalDays'] as num?)?.toInt() ?? 0;
    final next = remembered
        ? (previous == 0
            ? 1
            : previous == 1
                ? 3
                : (previous * 2).clamp(1, 365).toInt())
        : 1;
    item['intervalDays'] = next;
    item['nextReview'] =
        DateTime.now().add(Duration(days: next)).toIso8601String();
    item['reviews'] = ((item['reviews'] as num?)?.toInt() ?? 0) + 1;
    await _persist(c);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('المراجعة التالية بعد $next يوم')));
    }
  }

  void _showAnswer(Map<String, dynamic> item, int index) {
    horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(item['field0']?.toString() ?? ''),
                content: SelectableText(item['field1']?.toString() ?? ''),
                actions: [
                  TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _review(index, false);
                      },
                      child: const Text('أحتاج مراجعة')),
                  FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _review(index, true);
                      },
                      child: const Text('تذكرت الإجابة'))
                ]));
  }

  void _quiz() {
    final questions = data['stage3_questions']!;
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('أضف أسئلة أولاً')));
      return;
    }
    var pos = 0, correct = 0;
    horizonShowDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
              if (pos >= questions.length) {
                return AlertDialog(
                    title: const Text('نتيجة الاختبار'),
                    content: Text(
                        'أجبت عن $correct من ${questions.length} إجابات صحيحة'),
                    actions: [
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إنهاء'))
                    ]);
              }
              final q = questions[pos];
              return AlertDialog(
                  title: Text('السؤال ${pos + 1} من ${questions.length}'),
                  content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(q['field0']?.toString() ?? ''),
                        const SizedBox(height: 16),
                        const Text('اختبر تذكرك أولاً، ثم اكشف الإجابة.')
                      ]),
                  actions: [
                    TextButton(
                        onPressed: () => horizonShowDialog<void>(
                            context: ctx,
                            builder: (c) => AlertDialog(
                                    title: const Text('الإجابة والتفسير'),
                                    content: SelectableText(
                                        '${q['field1'] ?? ''}\n\n${q['field3'] ?? ''}'),
                                    actions: [
                                      TextButton(
                                          onPressed: () => Navigator.pop(c),
                                          child: const Text('إغلاق'))
                                    ])),
                        child: const Text('كشف الإجابة')),
                    TextButton(
                        onPressed: () => refresh(() => pos++),
                        child: const Text('لم أتذكر')),
                    FilledButton(
                        onPressed: () => refresh(() {
                              correct++;
                              pos++;
                            }),
                        child: const Text('أجبت بشكل صحيح'))
                  ]);
            }));
  }

  Future<void> _openCloudSync() async {
    final sectionKeys =
        await CatalogWorkspaceCollections.localKeys(widget.store);
    final keys = <String>[
      ...sectionKeys,
      ..._collections.map((c) => c.key),
      LearningGraph.key,
      LessonProgress.key,
      ContentLinks.key,
      'stage3_media_projects',
      MediaViewingHistory.key,
      AssessmentEngine.historyKey,
      SpacedReview.key,
      ProgressDashboard.settingsKey,
      DashboardSettings.key,
      StudyPlanner.sessionsKey,
      StudyPlanner.settingsKey,
      StudyPlan.key,
      HomeHub.settingsKey,
      SectionRepository.key,
      CatalogPreferences.key,
      HomeFocus.historyKey,
      HomeFocus.activeKey,
      HomeAlerts.key,
      HomeThemeBackup.key,
      HomeGoals.key,
      HomeResume.key,
      HomeJourney.key,
      HomeEventLog.key,
      ObjectiveQuiz.questionsKey,
      ObjectiveQuiz.attemptsKey,
      'network_link_scenarios_v1',
      AcademyCurriculum.nodesKey,
      AcademyCurriculum.linksKey,
      ScienceModels.key,
      KnowledgeStudio.key,
      KnowledgeTemplates.key,
      LessonReading.key,
      CurriculumRevisions.key,
      AcademicCalendar.key,
      LibraryCatalog.itemsKey,
      LibraryCatalog.annotationsKey,
      ProjectTracker.projectsKey,
      ProjectTracker.tasksKey,
    ];
    if (!mounted) return;
    final restored = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => CloudSyncScreen(store: widget.store, keys: keys)));
    if (restored == true && mounted) {
      setState(() {
        for (final key in data.keys) {
          data[key] = _safeRead(key);
        }
      });
      _notify('تم تحديث بيانات مساحة العمل من النسخة السحابية');
    }
  }

  Future<void> _backup({bool encrypted = false}) async {
    final account = widget.store.activeAccount;
    if (_unreadableCollections.isNotEmpty) {
      _notify('تعذر النسخ: توجد أقسام غير قابلة للقراءة.');
      return;
    }
    // Never silently omit malformed stored attachment bytes in a backup.
    // Stop and preserve the current data rather than exporting a partial copy.
    try {
      final attachments = widget.store.readRecords(LessonAttachments.key);
      final issues = LessonAttachments.validate(attachments);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      OfflineStudyPacks.validateLibrary(
          widget.store.readRecords(OfflineStudyPacks.key));
      final draftIssues = KnowledgeEditorDrafts.validate(
          widget.store.readRecords(KnowledgeEditorDrafts.key));
      if (draftIssues.isNotEmpty) throw FormatException(draftIssues.first);
      final watchIssues = MediaViewingHistory.validate(
          widget.store.readRecords(MediaViewingHistory.key));
      if (watchIssues.isNotEmpty) throw FormatException(watchIssues.first);
    } catch (e) {
      _notify(
          'أُوقف النسخ: مرفقات الدروس غير قابلة للتحقق. البيانات الحالية محفوظة: ${describeError(e)}');
      return;
    }
    Map<String, List<Map<String, dynamic>>> sectionRecords;
    try {
      sectionRecords =
          await CatalogWorkspaceCollections.localData(widget.store);
    } catch (e) {
      _notify(
          'تعذر نسخ أحد الأقسام التعليمية؛ لم تُنشأ نسخة ناقصة: ${describeError(e)}');
      return;
    }
    if (!mounted || widget.store.activeAccount != account) return;
    try {
      final payload = WorkspaceBackupCodec.encode({
        for (final key in data.keys) key: widget.store.readRecords(key),
        ...sectionRecords,
        LearningGraph.key: widget.store.readRecords(LearningGraph.key),
        LessonProgress.key: widget.store.readRecords(LessonProgress.key),
        ContentLinks.key: widget.store.readRecords(ContentLinks.key),
        'stage3_media_projects':
            widget.store.readRecords('stage3_media_projects'),
        MediaViewingHistory.key:
            widget.store.readRecords(MediaViewingHistory.key),
        AssessmentEngine.historyKey:
            widget.store.readRecords(AssessmentEngine.historyKey),
        SpacedReview.key: widget.store.readRecords(SpacedReview.key),
        ProgressDashboard.settingsKey:
            widget.store.readRecords(ProgressDashboard.settingsKey),
        StudyPlanner.sessionsKey:
            widget.store.readRecords(StudyPlanner.sessionsKey),
        StudyPlanner.settingsKey:
            widget.store.readRecords(StudyPlanner.settingsKey),
        StudyPlan.key: widget.store.readRecords(StudyPlan.key),
        HomeHub.settingsKey: widget.store.readRecords(HomeHub.settingsKey),
        SectionRepository.key: widget.store.readRecords(SectionRepository.key),
        CatalogPreferences.key:
            widget.store.readRecords(CatalogPreferences.key),
        SectionViewPreferences.key:
            widget.store.readRecords(SectionViewPreferences.key),
        DashboardVisualPrefs.key:
            widget.store.readRecords(DashboardVisualPrefs.key),
        HomeFocus.historyKey: widget.store.readRecords(HomeFocus.historyKey),
        HomeFocus.activeKey: widget.store.readRecords(HomeFocus.activeKey),
        HomeAlerts.key: widget.store.readRecords(HomeAlerts.key),
        HomeThemeBackup.key: widget.store.readRecords(HomeThemeBackup.key),
        HomeGoals.key: widget.store.readRecords(HomeGoals.key),
        HomeResume.key: widget.store.readRecords(HomeResume.key),
        HomeJourney.key: widget.store.readRecords(HomeJourney.key),
        HomeEventLog.key: widget.store.readRecords(HomeEventLog.key),
        ObjectiveQuiz.questionsKey:
            widget.store.readRecords(ObjectiveQuiz.questionsKey),
        ObjectiveQuiz.attemptsKey:
            widget.store.readRecords(ObjectiveQuiz.attemptsKey),
        'network_link_scenarios_v1':
            widget.store.readRecords('network_link_scenarios_v1'),
        LessonReading.key: widget.store.readRecords(LessonReading.key),
        LessonAttachments.key: widget.store.readRecords(LessonAttachments.key),
        OfflineStudyPacks.key: widget.store.readRecords(OfflineStudyPacks.key),
        CurriculumRevisions.key:
            widget.store.readRecords(CurriculumRevisions.key),
        AcademyCurriculum.nodesKey:
            widget.store.readRecords(AcademyCurriculum.nodesKey),
        AcademyCurriculum.linksKey:
            widget.store.readRecords(AcademyCurriculum.linksKey),
        ScienceModels.key: widget.store.readRecords(ScienceModels.key),
        KnowledgeStudio.key: widget.store.readRecords(KnowledgeStudio.key),
        KnowledgeTemplates.key:
            widget.store.readRecords(KnowledgeTemplates.key),
        KnowledgeEditorDrafts.key:
            widget.store.readRecords(KnowledgeEditorDrafts.key),
        AcademicCalendar.key: widget.store.readRecords(AcademicCalendar.key),
        LibraryCatalog.itemsKey:
            widget.store.readRecords(LibraryCatalog.itemsKey),
        LibraryCatalog.annotationsKey:
            widget.store.readRecords(LibraryCatalog.annotationsKey),
        ProjectTracker.projectsKey:
            widget.store.readRecords(ProjectTracker.projectsKey),
        ProjectTracker.tasksKey:
            widget.store.readRecords(ProjectTracker.tasksKey)
      });
      try {
        String output = payload;
        if (encrypted) {
          if (!mounted || widget.store.activeAccount != account) return;
          final password =
              await workspaceBackupPassword(context, creating: true);
          if (password == null ||
              !mounted ||
              widget.store.activeAccount != account) {
            return;
          }
          output =
              await WorkspaceBackupCipher.encrypt(payload, password, account);
          if (!mounted || widget.store.activeAccount != account) return;
        }
        final filename =
            'smart_horizons_backup_${DateTime.now().toIso8601String().substring(0, 10)}${encrypted ? '.shcaenc' : '.json'}';
        final destination = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ نسخة الأكاديمية',
          fileName: filename,
          type: FileType.custom,
          allowedExtensions: [encrypted ? 'shcaenc' : 'json'],
          bytes: Uint8List.fromList(utf8.encode(output)),
        );
        if (destination != null) {
          if (mounted && widget.store.activeAccount == account) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content:
                    Text('تم طلب حفظ النسخة. تأكد من وجود الملف في جهازك.')));
          }
          return;
        }
      } catch (_) {
        // Some platforms do not support saving files; allow manual copy below.
      }
      if (!mounted || widget.store.activeAccount != account) return;
      if (encrypted) {
        _notify('لم يُحفظ الملف المشفر؛ لم تُعرض نسخة نصية بديلة.');
        return;
      }
      horizonShowDialog<void>(
          context: context,
          builder: (ctx) =>
              AlertDialog(
                  title:
                      const Text('نسخة احتياطية محلية JSON — انسخ النص واحفظه'),
                  content: SizedBox(
                      width: 600,
                      height: 320,
                      child: SingleChildScrollView(
                          child: SelectableText(payload))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (_) {
      if (mounted && widget.store.activeAccount == account) {
        _notify('تعذر إنشاء نسخة كاملة؛ لم تُصدر بيانات ناقصة.');
      }
    }
  }

  Future<void> _restore() async {
    final account = widget.store.activeAccount;
    final controller = TextEditingController();
    var payload = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: const Text('استيراد نسخة احتياطية'),
                content: SizedBox(
                    width: 600,
                    child: TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.bulk)
                        ],
                        controller: controller,
                        maxLines: 10,
                        decoration: const InputDecoration(
                            labelText: 'ألصق بيانات JSON',
                            border: OutlineInputBorder()))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  TextButton(
                      onPressed: () async {
                        try {
                          final picked = await FilePicker.platform.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['json', 'shcaenc'],
                              withData: true);
                          if (picked == null || picked.files.isEmpty) return;
                          final file = picked.files.single;
                          if (file.size > WorkspaceBackupCipher.maxFileBytes ||
                              file.bytes == null) {
                            throw const FormatException(
                                'ملف كبير أو غير قابل للقراءة');
                          }
                          final content =
                              utf8.decode(file.bytes!, allowMalformed: false);
                          if (ctx.mounted) Navigator.pop(ctx, content);
                        } catch (_) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'تعذر قراءة ملف النسخة الاحتياطية')));
                          }
                        }
                      },
                      child: const Text('اختيار JSON أو نسخة مشفرة')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, controller.text),
                      child: const Text('استيراد النص'))
                ])));
    controller.dispose();
    if (payload == null || !mounted || widget.store.activeAccount != account) {
      return;
    }
    try {
      final envelope = jsonDecode(payload);
      if (envelope is Map &&
          envelope['format'] == WorkspaceBackupCipher.format) {
        final password =
            await workspaceBackupPassword(context, creating: false);
        if (password == null ||
            !mounted ||
            widget.store.activeAccount != account) {
          return;
        }
        payload =
            await WorkspaceBackupCipher.decrypt(payload, password, account);
        if (!mounted || widget.store.activeAccount != account) return;
      } else if (utf8.encode(payload).length >
          WorkspaceBackupCipher.maxPlainBytes) {
        throw const FormatException('ملف JSON أكبر من الحد');
      }
      final sectionKeys =
          await CatalogWorkspaceCollections.importKeys(widget.store, payload);
      final replacement = WorkspaceBackupCodec.decode(payload, [
        ...sectionKeys,
        ..._collections.map((collection) => collection.key),
        LearningGraph.key,
        LessonProgress.key,
        ContentLinks.key,
        'stage3_media_projects',
        MediaViewingHistory.key,
        AssessmentEngine.historyKey,
        SpacedReview.key,
        ProgressDashboard.settingsKey,
        DashboardSettings.key,
        StudyPlanner.sessionsKey,
        StudyPlanner.settingsKey,
        StudyPlan.key,
        HomeHub.settingsKey,
        SectionRepository.key,
        CatalogPreferences.key,
        HomeFocus.historyKey,
        HomeFocus.activeKey,
        HomeAlerts.key,
        HomeThemeBackup.key,
        HomeGoals.key,
        HomeResume.key,
        HomeJourney.key,
        HomeEventLog.key,
        ObjectiveQuiz.questionsKey,
        ObjectiveQuiz.attemptsKey,
        'network_link_scenarios_v1',
        AcademyCurriculum.nodesKey,
        AcademyCurriculum.linksKey,
        LessonReading.key,
        LessonAttachments.key,
        OfflineStudyPacks.key,
        CurriculumRevisions.key,
        ScienceModels.key,
        KnowledgeStudio.key,
        KnowledgeTemplates.key,
        KnowledgeEditorDrafts.key,
        AcademicCalendar.key,
        SectionViewPreferences.key,
        DashboardVisualPrefs.key,
        LibraryCatalog.itemsKey,
        LibraryCatalog.annotationsKey,
        ProjectTracker.projectsKey,
        ProjectTracker.tasksKey
      ]);
      if (replacement.containsKey('stage3_media_projects')) {
        for (final project in replacement['stage3_media_projects']!) {
          final raw = project['cues'];
          if (raw is! List) {
            throw const FormatException('مقاطع الوسائط غير صالحة');
          }
          final cues = raw
              .map((e) =>
                  TranscriptCue.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
          if (MediaTranscript.validate(cues).isNotEmpty) {
            throw const FormatException('توقيت الوسائط غير صالح');
          }
        }
      }
      if (replacement.containsKey(LessonProgress.key)) {
        final progressIssues =
            LessonProgress.validate(replacement[LessonProgress.key]!);
        if (progressIssues.isNotEmpty) {
          throw FormatException(progressIssues.first);
        }
      }
      if (replacement.containsKey(LearningGraph.key)) {
        final issues = LearningGraph.validate(replacement[LearningGraph.key]!);
        if (issues.isNotEmpty) throw FormatException(issues.first);
      }
      if (replacement.containsKey(StudyPlan.key)) {
        final issues = StudyPlan.validate(replacement[StudyPlan.key]!);
        if (issues.isNotEmpty) throw FormatException(issues.first);
      }
      if (replacement.containsKey(CatalogPreferences.key) &&
          CatalogPreferences.validate(replacement[CatalogPreferences.key]!)
              .isNotEmpty) {
        throw const FormatException('بيانات مفضلات التنقل غير صالحة');
      }
      if (replacement.containsKey(SectionRepository.key)) {
        final issues =
            SectionRepository.check(replacement[SectionRepository.key]!);
        if (issues.isNotEmpty) throw FormatException(issues.first);
      }
      if (replacement.containsKey(HomeHub.settingsKey)) {
        final prefs = replacement[HomeHub.settingsKey]!;
        if (prefs.length > 1 ||
            prefs.any((r) => r['id'] != 'home_preferences')) {
          throw const FormatException('تفضيلات الرئيسية غير صالحة');
        }
        // Reject unknown future layouts before a backup overwrites local data.
        // Old V3.64 records without profiles remain supported and are migrated
        // non-destructively by HomeHub.normalizeSettings when first edited.
        if (prefs.any((r) =>
            r['layoutSchemaVersion'] is int &&
            (r['layoutSchemaVersion'] as int) > 2)) {
          throw const FormatException(
              'إصدار تصميم الرئيسية أحدث من هذا التطبيق؛ أوقف الاستعادة لتجنب فقد البيانات');
        }
      }
      if (replacement.containsKey(HomeFocus.historyKey) &&
          HomeFocus.validateHistory(replacement[HomeFocus.historyKey]!)
              .isNotEmpty) {
        throw const FormatException('سجل جلسات التركيز غير صالح');
      }
      if (replacement.containsKey(HomeFocus.activeKey) &&
          HomeFocus.validateActive(replacement[HomeFocus.activeKey]!)
              .isNotEmpty) {
        throw const FormatException('المؤقت النشط غير صالح');
      }
      if (replacement.containsKey(HomeAlerts.key) &&
          HomeAlerts.validateSnoozes(replacement[HomeAlerts.key]!).isNotEmpty) {
        throw const FormatException('قواعد تأجيل التنبيهات غير صالحة');
      }
      if (replacement.containsKey(HomeThemeBackup.key) &&
          HomeThemeBackup.validate(replacement[HomeThemeBackup.key]!)
              .isNotEmpty) {
        throw const FormatException('تخصيص الألوان غير صالح');
      }
      if (replacement.containsKey(HomeGoals.key) &&
          HomeGoals.validate(replacement[HomeGoals.key]!).isNotEmpty) {
        throw const FormatException('الأهداف التعليمية في النسخة غير صالحة');
      }
      if (replacement.containsKey(HomeResume.key) &&
          HomeResume.validate(replacement[HomeResume.key]!).isNotEmpty) {
        throw const FormatException('نقاط استكمال التعلم غير صالحة');
      }
      if (replacement.containsKey(HomeJourney.key) &&
          HomeJourney.validate(replacement[HomeJourney.key]!).isNotEmpty) {
        throw const FormatException('رحلات الدراسة المحفوظة غير صالحة');
      }
      if (replacement.containsKey(HomeEventLog.key) &&
          HomeEventLog.validate(replacement[HomeEventLog.key]!).isNotEmpty) {
        throw const FormatException('سجل عمليات الرئيسية غير صالح');
      }
      if (!mounted || widget.store.activeAccount != account) return;
      // Never skip corrupt collections silently: a partial restore can break relations.
      if (replacement.keys.any(_unreadableCollections.contains)) {
        throw const FormatException(
            'توجد أقسام محلية غير قابلة للقراءة؛ أوقف الاستعادة الجزئية');
      }
      final writable = replacement;
      final previous = <String, String?>{
        for (final key in writable.keys) key: widget.store.read(key)
      };
      final plan = WorkspaceRestorePlan.inspect(writable, previous);
      final confirmed = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('معاينة الترحيل قبل التنفيذ'),
                  content: SizedBox(
                      width: 560,
                      height: 360,
                      child: Column(children: [
                        Text(
                            'الأقسام: ${plan.sections.length} • السجلات الجديدة: ${plan.added} • المعدلة: ${plan.changed} • المحذوفة عند الاستبدال: ${plan.removed}'),
                        const Text(
                            'الأقسام الغائبة تبقى كما هي. الاستبدال يحذف السجلات المحلية غير الموجودة في القسم المستورد.'),
                        Expanded(
                            child: ListView.builder(
                                itemCount: plan.sections.length,
                                itemBuilder: (ctx, i) {
                                  final row = plan.sections[i];
                                  return ListTile(
                                      title: Text(row.key),
                                      subtitle: Text(
                                          'إضافة ${row.added} · تعديل ${row.changed} · حذف ${row.removed} · مطابق ${row.same}'));
                                })),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('اعتماد الاستبدال'))
                  ]));
      if (confirmed != true ||
          !mounted ||
          widget.store.activeAccount != account) {
        return;
      }
      await widget.store.writeRecordsBatch(writable,
          expectedRaw: previous, guardAccount: true, expectedAccount: account);
      if (!mounted || widget.store.activeAccount != account) return;
      for (final c in _collections) {
        if (writable.containsKey(c.key)) data[c.key] = writable[c.key]!;
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('نسخة غير صالحة أو غير متوافقة')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _collections[selected];
    final records = data[c.key]!;
    final filtered = <int>[
      for (var i = 0; i < records.length; i++)
        if (records[i]
                .values
                .join(' ')
                .toLowerCase()
                .contains(search.toLowerCase()) &&
            (!onlyDue || c.key != 'stage3_cards' || _due(records[i])))
          i
    ];
    final globalMatches = <({String title, String collection, int index})>[
      if (globalSearch.isNotEmpty)
        for (final group in _collections)
          for (var i = 0; i < data[group.key]!.length; i++)
            if (data[group.key]![i]
                .values
                .join(' ')
                .toLowerCase()
                .contains(globalSearch.toLowerCase()))
              (
                title: data[group.key]![i]['field0']?.toString() ?? '',
                collection: group.key,
                index: i
              ),
    ];
    final total = data.values.fold<int>(0, (sum, list) => sum + list.length);
    final completed =
        data['stage3_tasks']!.where((e) => e['done'] == true).length;
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('مركز العلوم والأعمال التطبيقية'),
            actions: [
              IconButton(
                  tooltip: 'مراجعة البطاقات المستحقة',
                  onPressed: _openDueReview,
                  icon: const Icon(Icons.notifications_active_outlined)),
              IconButton(
                  tooltip: 'اختبار ذاتي',
                  onPressed: _quiz,
                  icon: const Icon(Icons.psychology_alt)),
              PopupMenuButton<String>(
                  constraints: const BoxConstraints(
                      minWidth: 210, maxWidth: 350, maxHeight: 430),
                  position: PopupMenuPosition.under,
                  tooltip: 'البيانات',
                  onSelected: (v) {
                    if (v == 'export') _backup();
                    if (v == 'encrypted') _backup(encrypted: true);
                    if (v == 'import') _restore();
                    if (v == 'cloud') _openCloudSync();
                  },
                  itemBuilder: (_) => [
                        AcademyPremiumMenu.action<String>('encrypted',
                            'تصدير نسخة مشفرة', Icons.lock_outline),
                        AcademyPremiumMenu.action<String>(
                            'export',
                            'عرض نسخة احتياطية JSON غير مشفرة',
                            Icons.file_download_outlined),
                        AcademyPremiumMenu.action<String>(
                            'import',
                            'استيراد نسخة JSON أو مشفرة',
                            Icons.file_upload_outlined),
                        AcademyPremiumMenu.action<String>(
                            'cloud', 'النسخ السحابي', Icons.cloud_outlined),
                      ]),
            ]),
        body: Row(children: [
          if (width >= 850)
            SizedBox(
                width: 230,
                child: HorizonListView.children(children: [
                  const ListTile(title: Text('مساحات العمل')),
                  for (var i = 0; i < _collections.length; i++)
                    ListTile(
                        selected: i == selected,
                        leading: Icon(_collections[i].icon),
                        title: Text(_collections[i].title),
                        onTap: () => setState(() {
                              selected = i;
                              search = '';
                              globalSearch = '';
                              onlyDue = false;
                            })),
                ])),
          Expanded(
              child: HorizonListView
                  .children(padding: const EdgeInsets.all(16), children: [
            Text('لوحة المعرفة والتطبيق',
                style: Theme.of(context).textTheme.headlineSmall),
            if (_unreadableCollections.isNotEmpty)
              HorizonPanel(
                  padding: EdgeInsets.zero,
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                          'تحذير: تعذرت قراءة بيانات ${_unreadableCollections.length} أقسام. تم تعطيل الكتابة عليها لحماية البيانات القديمة.'))),
            const SizedBox(height: 10),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                onChanged: _globalFind,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.manage_search),
                    labelText: 'بحث شامل في جميع العلوم والمشاريع والملخصات',
                    border: OutlineInputBorder())),
            const SizedBox(height: 12),
            if (globalSearch.isNotEmpty) ...[
              Text('نتائج البحث: ${globalMatches.length}',
                  style: Theme.of(context).textTheme.titleMedium),
              for (final match in globalMatches.take(80))
                HorizonListRow(
                    leading: const Icon(Icons.search),
                    title: Text(match.title),
                    subtitle: Text(_collections
                        .firstWhere((c) => c.key == match.collection)
                        .title),
                    onTap: () => setState(() {
                          selected = _collections
                              .indexWhere((c) => c.key == match.collection);
                          search = globalSearch;
                          globalSearch = '';
                          onlyDue = false;
                        })),
              if (globalMatches.length > 80)
                const Text('تظهر أول 80 نتيجة؛ ضيّق عبارة البحث'),
              const Divider(),
            ],
            HorizonFlow(spacing: 12, runSpacing: 12, children: [
              _stat('إجمالي العناصر', '$total', Icons.dashboard),
              _stat(
                  'المهام المكتملة',
                  '$completed / ${data['stage3_tasks']!.length}',
                  Icons.check_circle),
              _stat('المشاريع التطبيقية', '${data['stage3_projects']!.length}',
                  Icons.engineering),
              _stat('بطاقات المراجعة', '${data['stage3_cards']!.length}',
                  Icons.style),
              _stat('مراجعات مستحقة', '$dueCount', Icons.history_edu),
              _stat('مهام غير مكتملة', '$pendingTasks', Icons.pending_actions),
            ]),
            const SizedBox(height: 12),
            HorizonFlow(spacing: 10, runSpacing: 8, children: [
              FilledButton.tonalIcon(
                  onPressed: _openDueReview,
                  icon: const Icon(Icons.auto_stories),
                  label: Text('راجع الآن ($dueCount)')),
              OutlinedButton.icon(
                  onPressed: _quiz,
                  icon: const Icon(Icons.quiz),
                  label: const Text('اختبار ذاتي')),
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              AssessmentInsightsScreen(store: widget.store))),
                  icon: const Icon(Icons.bar_chart),
                  label: const Text('تحليل التقييمات حسب المادة')),
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              AssessmentScreen(store: widget.store))),
                  icon: const Icon(Icons.insights),
                  label: const Text('التقييم وخطة المراجعة')),
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              SpacedReviewScreen(store: widget.store))),
                  icon: const Icon(Icons.event_repeat),
                  label: const Text('المراجعة المتباعدة')),
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              UnifiedProgressScreen(store: widget.store))),
                  icon: const Icon(Icons.insights),
                  label: const Text('لوحة الإنجاز الشاملة')),
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              ProgressDashboardScreen(store: widget.store))),
                  icon: const Icon(Icons.monitor_heart_outlined),
                  label: const Text('لوحة الأداء والتنبيهات')),
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              StudyPlannerScreen(store: widget.store))),
                  icon: const Icon(Icons.event_note_outlined),
                  label: const Text('الجدول والتذكيرات')),
              FilledButton.icon(
                  onPressed: _createStructuredLesson,
                  icon: const Icon(Icons.auto_stories),
                  label: const Text('حوّل نصاً إلى درس')),
              FilledButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              LearningGraphScreen(store: widget.store))),
                  icon: const Icon(Icons.account_tree_outlined),
                  label: const Text('خريطة المعرفة والمسارات')),
              OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              ContentLinksScreen(store: widget.store))),
                  icon: const Icon(Icons.link),
                  label: const Text('ربط المحتوى بالمسارات')),
              FilledButton.tonalIcon(
                  onPressed: _restoreBook,
                  icon: const Icon(Icons.book_outlined),
                  label: const Text('نظّم كتاباً')),
              FilledButton.tonalIcon(
                  onPressed: () async {
                    await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                BookPublishingStudio(store: widget.store)));
                    if (mounted) {
                      setState(() {
                        data['stage3_restored_books'] =
                            _safeRead('stage3_restored_books');
                      });
                    }
                  },
                  icon: const Icon(Icons.auto_stories),
                  label: const Text('استوديو نشر الكتب')),
              FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => MediaStudio(store: widget.store))),
                  icon: const Icon(Icons.video_library_outlined),
                  label: const Text('مختبر المحاضرات')),
              OutlinedButton.icon(
                  onPressed: () => setState(() {
                        selected = _collections
                            .indexWhere((c) => c.key == 'stage3_projects');
                        search = '';
                        onlyDue = false;
                      }),
                  icon: const Icon(Icons.build),
                  label: const Text('مشروع تطبيقي')),
            ]),
            const SizedBox(height: 16),
            if (width < 850)
              AcademySelectField<int>(
                  label: 'القسم',
                  icon: Icons.view_module_outlined,
                  value: selected,
                  options: {
                    for (var i = 0; i < _collections.length; i++)
                      i: _collections[i].title
                  },
                  onChanged: (value) => setState(() {
                        selected = value ?? 0;
                        search = '';
                        onlyDue = false;
                        globalSearch = '';
                      })),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: Text(c.title,
                      style: Theme.of(context).textTheme.headlineSmall)),
              if (c.key == 'stage3_cards')
                FilterChip(
                    label: const Text('المستحقة فقط'),
                    selected: onlyDue,
                    onSelected: (value) => setState(() => onlyDue = value))
            ]),
            const SizedBox(height: 12),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                key: ValueKey(c.key),
                onChanged: (v) => setState(() => search = v),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'بحث داخل القسم',
                    border: OutlineInputBorder())),
            const SizedBox(height: 12),
            FilledButton.icon(
                onPressed: () => _edit(c),
                icon: const Icon(Icons.add),
                label: Text('إضافة إلى ${c.title}')),
            if (records.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                      child: Text('لا توجد عناصر بعد. ابدأ بإضافة أول عنصر.'))),
            for (final i in filtered)
              HorizonListRow(
                  leading: Icon(c.icon),
                  title: Text(records[i]['field0']?.toString() ??
                      records[i]['title']?.toString() ??
                      ''),
                  subtitle: Text(records[i]['field1']?.toString() ?? '',
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: c.key == 'stage3_cards'
                      ? () => _showAnswer(records[i], i)
                      : () => _edit(c, i),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (c.key == 'stage3_tasks' || c.key == 'stage3_goals')
                      IconButton(
                          tooltip: 'تبديل الإنجاز',
                          onPressed: () => _toggle(c, i),
                          icon: Icon(records[i]['done'] == true
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked)),
                    IconButton(
                        tooltip: 'تعديل',
                        onPressed: () => _edit(c, i),
                        icon: const Icon(Icons.edit_outlined)),
                    IconButton(
                        tooltip: 'حذف',
                        onPressed: () => _delete(c, i),
                        icon: const Icon(Icons.delete_outline)),
                  ])),
          ])),
        ]));
  }

  Widget _stat(String title, String value, IconData icon) => HorizonPanel(
      padding: EdgeInsets.zero,
      child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon),
            const SizedBox(width: 10),
            Flexible(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge)
                ]))
          ])));
}
