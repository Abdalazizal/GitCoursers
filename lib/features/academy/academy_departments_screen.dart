import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'widgets/academy_snow_scope.dart';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/academy_department_transfer.dart';
import '../../core/academy/academy_department_operations.dart';
import '../../core/academy/academy_departments.dart';
import '../../core/academy/curriculum_revisions.dart';
import '../../core/storage/local_store.dart';
import 'academy_cloud_governance_screen.dart';
import 'academy_department_operations_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Offline authoring for departments in the existing curriculum bundle.
/// Cloud approval remains separate; no local write marks institutional proof.
class AcademyDepartmentsScreen extends StatefulWidget {
  const AcademyDepartmentsScreen(
      {super.key, required this.store, required this.canEdit});
  final LocalStore store;
  final bool canEdit;

  @override
  State<AcademyDepartmentsScreen> createState() =>
      _AcademyDepartmentsScreenState();
}

class _AcademyDepartmentsScreenState extends State<AcademyDepartmentsScreen> {
  List<Map<String, dynamic>> nodes = [];
  List<Map<String, dynamic>> links = [];
  List<Map<String, dynamic>> revisions = [];
  String? rawNodes, rawLinks, rawRevisions, readError;
  String search = '';
  String statusFilter = 'all';
  String fieldFilter = 'all';
  bool saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      final n = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final l = widget.store.readRecords(AcademyCurriculum.linksKey);
      final r = widget.store.readRecords(CurriculumRevisions.key);
      final issues = AcademyCurriculum.validateAll(n, l);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      CurriculumRevisions.validate(r);
      nodes = n;
      links = l;
      revisions = r;
      rawNodes = widget.store.read(AcademyCurriculum.nodesKey);
      rawLinks = widget.store.read(AcademyCurriculum.linksKey);
      rawRevisions = widget.store.read(CurriculumRevisions.key);
      readError = null;
    } catch (e) {
      readError = 'تعذرت قراءة المنهج دون تغيير البيانات: ${describeError(e)}';
    }
  }

  void _notice(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<bool> _commit(List<Map<String, dynamic>> updated, String reason,
      {Map<String, String?> extraExpected = const {}}) async {
    if (!widget.canEdit || readError != null || saving) return false;
    final problems = AcademyCurriculum.validateAll(updated, links);
    if (problems.isNotEmpty) {
      _notice(problems.first);
      return false;
    }
    setState(() => saving = true);
    try {
      final history = [
        ...revisions,
        CurriculumRevisions.snapshot(nodes, links, reason)
      ];
      await widget.store.writeRecordsBatch({
        AcademyCurriculum.nodesKey: updated,
        AcademyCurriculum.linksKey: links,
        CurriculumRevisions.key: history,
      }, expectedRaw: {
        AcademyCurriculum.nodesKey: rawNodes,
        AcademyCurriculum.linksKey: rawLinks,
        CurriculumRevisions.key: rawRevisions,
        ...extraExpected,
      });
      if (mounted) setState(_load);
      return true;
    } catch (e) {
      _notice(
          'لم يتم حفظ التعديل: ${describeError(e)}. أعد التحميل قبل المحاولة.');
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? old]) async {
    if (!widget.canEdit || saving || readError != null) return;
    if (old?['status'] == 'published') {
      _notice(
          'انقل القسم المنشور إلى المراجعة أولاً؛ لا تعديل صامت لمحتوى منشور.');
      return;
    }
    final fields = nodes
        .where((n) => n['type'] == 'field' && n['archived'] != true)
        .toList();
    if (fields.isEmpty) {
      _notice('أنشئ مجالاً تعليمياً أولاً.');
      return;
    }
    final title = TextEditingController(text: old?['title']?.toString() ?? '');
    final code =
        TextEditingController(text: old?['departmentCode']?.toString() ?? '');
    final owner =
        TextEditingController(text: old?['academicOwner']?.toString() ?? '');
    final description =
        TextEditingController(text: old?['description']?.toString() ?? '');
    final mission =
        TextEditingController(text: old?['mission']?.toString() ?? '');
    final objectives = TextEditingController(
        text: (old?['learningObjectives'] as List?)?.join('\n') ?? '');
    final capacity =
        TextEditingController(text: old?['studentCapacity']?.toString() ?? '0');
    final review = TextEditingController(
        text: old?['reviewCycleMonths']?.toString() ?? '12');
    final color = TextEditingController(
        text: old?['departmentColor']?.toString() ?? '#234E70');
    final keywords = TextEditingController(
        text: (old?['departmentKeywords'] as List?)?.join('، ') ?? '');
    final existingParent = old?['parentId']?.toString();
    String? parent = fields.any((f) => f['id'] == existingParent)
        ? existingParent
        : fields.first['id']?.toString();
    String language = old?['language']?.toString() ?? 'ar';
    String? error;
    try {
      final candidate = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
                  controllers: [
                    title,
                    code,
                    owner,
                    description,
                    mission,
                    objectives,
                    capacity,
                    review,
                    color,
                    keywords
                  ],
                  child: StatefulBuilder(
                      builder: (ctx, update) => AlertDialog(
                            title: Text(old == null
                                ? 'إنشاء قسم تعليمي'
                                : 'محرر القسم التعليمي'),
                            content: SizedBox(
                                width: 620,
                                child: SingleChildScrollView(
                                    child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AcademyDropdownFormField<String>(
                                        isExpanded: true,
                                        initialValue: parent,
                                        decoration: const InputDecoration(
                                            labelText: 'المجال التعليمي الأب'),
                                        items: [
                                          for (final f in fields)
                                            DropdownMenuItem(
                                                value: f['id'].toString(),
                                                child: Text('${f['title']}'))
                                        ],
                                        onChanged: (v) =>
                                            update(() => parent = v)),
                                    TextField(
                                        controller: title,
                                        maxLength: 180,
                                        decoration: const InputDecoration(
                                            labelText: 'اسم القسم *')),
                                    TextField(
                                        controller: code,
                                        maxLength: 32,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'الرمز الأكاديمي (حروف لاتينية وأرقام)')),
                                    TextField(
                                        controller: owner,
                                        maxLength: 180,
                                        decoration: const InputDecoration(
                                            labelText: 'المسؤول الأكاديمي')),
                                    TextField(
                                        controller: description,
                                        maxLength: 2000,
                                        maxLines: 2,
                                        decoration: const InputDecoration(
                                            labelText: 'وصف القسم')),
                                    TextField(
                                        controller: mission,
                                        maxLength: 2000,
                                        maxLines: 3,
                                        decoration: const InputDecoration(
                                            labelText: 'رسالة القسم وأغراضه')),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.long)
                                        ],
                                        controller: objectives,
                                        maxLines: 4,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'الأهداف التعليمية (هدف في كل سطر؛ حتى 12)')),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: capacity,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'السعة الطلابية التخطيطية (0–1000000)')),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: review,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'دورية المراجعة بالشهور (1–36)')),
                                    AcademyDropdownFormField<String>(
                                        isExpanded: true,
                                        initialValue: language,
                                        decoration: const InputDecoration(
                                            labelText: 'لغة التعليم'),
                                        items: const [
                                          DropdownMenuItem(
                                              value: 'ar',
                                              child: Text('العربية')),
                                          DropdownMenuItem(
                                              value: 'en',
                                              child: Text('الإنجليزية')),
                                          DropdownMenuItem(
                                              value: 'bilingual',
                                              child: Text('ثنائي اللغة')),
                                        ],
                                        onChanged: (v) =>
                                            update(() => language = v ?? 'ar')),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: color,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'لون هوية القسم (#RRGGBB)')),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.long)
                                        ],
                                        controller: keywords,
                                        maxLines: 2,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'كلمات مفتاحية (فواصل؛ حتى 20)')),
                                    if (error != null)
                                      Text(error!,
                                          style: TextStyle(
                                              color: Theme.of(ctx)
                                                  .colorScheme
                                                  .error)),
                                  ],
                                ))),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('إلغاء')),
                              FilledButton(
                                  onPressed: () {
                                    final hour =
                                        int.tryParse(capacity.text.trim());
                                    final interval =
                                        int.tryParse(review.text.trim());
                                    if (title.text.trim().isEmpty ||
                                        parent == null ||
                                        hour == null ||
                                        interval == null) {
                                      update(() => error =
                                          'أدخل اسم القسم والمجال والأعداد الصحيحة.');
                                      return;
                                    }
                                    final now = DateTime.now();
                                    final record = old == null
                                        ? AcademyCurriculum.create(
                                            id: 'department_${now.microsecondsSinceEpoch}',
                                            type: 'department',
                                            title: title.text,
                                            parentId: parent,
                                            now: now)
                                        : <String, dynamic>{...old};
                                    final next = <String, dynamic>{
                                      ...record,
                                      'title': title.text.trim(),
                                      'parentId': parent,
                                      'description': description.text.trim(),
                                      'departmentCode': code.text.trim(),
                                      'academicOwner': owner.text.trim(),
                                      'mission': mission.text.trim(),
                                      'learningObjectives': [
                                        for (final line
                                            in objectives.text.split('\n'))
                                          if (line.trim().isNotEmpty)
                                            line.trim()
                                      ],
                                      'studentCapacity': hour,
                                      'reviewCycleMonths': interval,
                                      'language': language,
                                      'departmentColor': color.text.trim(),
                                      'departmentKeywords': [
                                        for (final word in keywords.text
                                            .split(RegExp(r'[,،]')))
                                          if (word.trim().isNotEmpty)
                                            word.trim()
                                      ],
                                      'status': 'draft',
                                      'updatedAt':
                                          now.toUtc().toIso8601String(),
                                    };
                                    final proposed = [
                                      for (final node in nodes)
                                        if (node['id'] == next['id'])
                                          next
                                        else
                                          node,
                                      if (old == null) next
                                    ];
                                    final issues =
                                        AcademyCurriculum.validateAll(
                                            proposed, links);
                                    if (issues.isNotEmpty) {
                                      update(() => error = issues.first);
                                      return;
                                    }
                                    Navigator.pop(ctx, next);
                                  },
                                  child:
                                      const Text('معاينة التحقق وحفظ المسودة')),
                            ],
                          ))));
      if (candidate != null && mounted) {
        final updated = [
          for (final node in nodes)
            if (node['id'] == candidate['id']) candidate else node,
          if (old == null) candidate
        ];
        if (await _commit(
            updated, old == null ? 'إنشاء قسم تعليمي' : 'تعديل قسم تعليمي')) {
          _notice('حُفظ القسم محلياً مع نسخة إصدار قابلة للاستعادة.');
        }
      }
    } finally {
      title.dispose();
      code.dispose();
      owner.dispose();
      description.dispose();
      mission.dispose();
      objectives.dispose();
      capacity.dispose();
      review.dispose();
      color.dispose();
      keywords.dispose();
    }
  }

  Future<void> _changeState(Map<String, dynamic> dept, String to) async {
    try {
      final updated = AcademyCurriculum.changeState(dept, to);
      final proposed = [
        for (final row in nodes)
          if (row['id'] == dept['id']) updated else row
      ];
      if (await _commit(proposed,
          'انتقال القسم ${dept['id']} من ${dept['status']} إلى $to')) {
        _notice('تغيرت حالة القسم المحلي. لا يمثل ذلك موافقة مؤسسية.');
      }
    } catch (e) {
      _notice('رفض الانتقال: ${describeError(e)}');
    }
  }

  Future<void> _archive(Map<String, dynamic> dept) async {
    if (dept['status'] == 'published' && dept['archived'] != true) {
      _notice('أعِد القسم المنشور إلى المراجعة قبل أرشفته.');
      return;
    }
    final archive = dept['archived'] != true;
    final operationsRaw = widget.store.read(AcademyDepartmentOperations.key);
    try {
      final operations =
          widget.store.readRecords(AcademyDepartmentOperations.key);
      final issues = AcademyDepartmentOperations.validate(operations, nodes);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      if (archive &&
          operations.any((r) =>
              r['departmentId'] == dept['id'] &&
              !const {
                'inactive',
                'unavailable',
                'completed',
                'closed',
                'cancelled'
              }.contains(r['status']))) {
        _notice(
            'لا يمكن أرشفة قسم فيه كادر نشط أو موارد متاحة أو خطط/جلسات/مراجعات مفتوحة. أغلقها أولًا.');
        return;
      }
    } catch (e) {
      _notice(
          'تعذرت مراجعة تشغيل القسم؛ لم تُؤرشف بيانات: ${describeError(e)}');
      return;
    }
    final candidate = {
      ...dept,
      'archived': archive,
      'updatedAt': DateTime.now().toUtc().toIso8601String()
    };
    final updated = [
      for (final row in nodes)
        if (row['id'] == dept['id']) candidate else row
    ];
    if (await _commit(
        updated, '${archive ? 'أرشفة' : 'استعادة'} القسم ${dept['id']}',
        extraExpected: {AcademyDepartmentOperations.key: operationsRaw})) {
      _notice(archive ? 'أُرشف القسم محليًا' : 'استُعيد القسم محليًا');
    }
  }

  Future<void> _assign() async {
    if (!widget.canEdit || saving || readError != null) return;
    final specs = nodes
        .where((n) =>
            n['type'] == 'discipline' &&
            n['archived'] != true &&
            n['status'] != 'published')
        .toList();
    if (specs.isEmpty) {
      _notice('لا توجد تخصصات محلية غير منشورة يمكن تعديل ربطها.');
      return;
    }
    String specId = specs.first['id'].toString();
    String? deptId = specs.first['departmentId']?.toString();
    final result = await showSettledDialog<(String, String?)>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
              final spec = specs.firstWhere((n) => n['id'] == specId);
              final options = nodes
                  .where((n) =>
                      n['type'] == 'department' &&
                      n['parentId'] == spec['parentId'] &&
                      n['archived'] != true)
                  .toList();
              if (deptId != null && !options.any((n) => n['id'] == deptId)) {
                deptId = null;
              }
              return AlertDialog(
                  title: const Text('ربط تخصص بقسم تعليمي'),
                  content: SizedBox(
                      width: 500,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        AcademyDropdownFormField<String>(
                            isExpanded: true,
                            initialValue: specId,
                            decoration: const InputDecoration(
                                labelText: 'التخصص المحلي'),
                            items: [
                              for (final s in specs)
                                DropdownMenuItem(
                                    value: s['id'].toString(),
                                    child: Text('${s['title']}'))
                            ],
                            onChanged: (v) => update(() {
                                  specId = v!;
                                  deptId = null;
                                })),
                        AcademyDropdownFormField<String>(
                            isExpanded: true,
                            initialValue: deptId ?? '',
                            decoration: const InputDecoration(
                                labelText: 'القسم تحت المجال نفسه'),
                            items: [
                              const DropdownMenuItem(
                                  value: '',
                                  child: Text('بلا ارتباط (تخصص سابق)')),
                              for (final d in options)
                                DropdownMenuItem(
                                    value: d['id'].toString(),
                                    child: Text('${d['title']}'))
                            ],
                            onChanged: (v) =>
                                update(() => deptId = v!.isEmpty ? null : v)),
                        const Text(
                            'لا يمكن تغيير ربط تخصص منشور. يلزم إرجاعه إلى المراجعة أولاً.'),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, (specId, deptId)),
                        child: const Text('حفظ الرابط المحلي')),
                  ]);
            }));
    if (result == null) return;
    final updated = [
      for (final row in nodes)
        if (row['id'] == result.$1)
          {
            ...row,
            'departmentId': result.$2,
            'updatedAt': DateTime.now().toUtc().toIso8601String()
          }
        else
          row
    ];
    if (await _commit(
        updated, 'ربط التخصص ${result.$1} بالقسم ${result.$2 ?? 'بلا قسم'}')) {
      _notice('حُفظ رابط التخصص بعد فحص المجال والتبعيات.');
    }
  }

  Future<void> _import() async {
    if (!widget.canEdit || saving || readError != null) return;
    final controller = TextEditingController();
    String? error;
    List<Map<String, dynamic>> preview = [];
    try {
      final source = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: const Text('استيراد ملفات الأقسام — مسودات فقط'),
                        content: SizedBox(
                            width: 610,
                            child: SingleChildScrollView(
                                child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                    'يُفحص الملف والعلاقات والرموز المكررة قبل الاستيراد. تُنشأ الأقسام كمسودات محلية ولا تُقبل حالة نشر أو معرّفات موجودة.'),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                    onPressed: () async {
                                      try {
                                        final result = await FilePicker.platform
                                            .pickFiles(
                                                type: FileType.custom,
                                                allowedExtensions: ['json'],
                                                withData: true);
                                        if (result == null || !ctx.mounted) {
                                          return;
                                        }
                                        final data = result.files.single.bytes;
                                        if (data == null ||
                                            data.length > 1024 * 1024) {
                                          throw const FormatException(
                                              'تعذر قراءة الملف أو تجاوز 1MB');
                                        }
                                        update(() {
                                          controller.text = utf8.decode(data);
                                          preview = [];
                                          error = null;
                                        });
                                      } catch (e) {
                                        if (ctx.mounted) {
                                          update(() => error =
                                              'تعذر فتح الملف: ${describeError(e)}');
                                        }
                                      }
                                    },
                                    icon:
                                        const Icon(Icons.upload_file_outlined),
                                    label: const Text('اختيار ملف JSON')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.bulk)
                                    ],
                                    controller: controller,
                                    minLines: 4,
                                    maxLines: 10,
                                    onChanged: (_) => update(() {
                                          preview = [];
                                          error = null;
                                        }),
                                    decoration: const InputDecoration(
                                        labelText: 'أو الصق محتوى JSON')),
                                if (error != null)
                                  Text(error!,
                                      style: TextStyle(
                                          color:
                                              Theme.of(ctx).colorScheme.error)),
                                if (preview.isNotEmpty) ...[
                                  Text(
                                      'جاهز للاستيراد: ${preview.length} قسم/أقسام كمسودات.'),
                                  for (final row in preview.take(8))
                                    Text('• ${row['title']}'),
                                  if (preview.length > 8)
                                    Text('و${preview.length - 8} أقسام إضافية'),
                                ],
                              ],
                            ))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          OutlinedButton(
                              onPressed: () {
                                try {
                                  final checked =
                                      AcademyDepartmentTransfer.prepare(
                                          controller.text, nodes, links);
                                  update(() {
                                    preview = checked;
                                    error = null;
                                  });
                                } catch (e) {
                                  update(() {
                                    preview = [];
                                    error = describeError(e);
                                  });
                                }
                              },
                              child: const Text('فحص ومعاينة')),
                          FilledButton(
                              onPressed: preview.isEmpty
                                  ? null
                                  : () => Navigator.pop(ctx, controller.text),
                              child: const Text('استيراد المسودات')),
                        ],
                      ))));
      if (source == null || !mounted) return;
      // Revalidate after the preview, immediately before the CAS-protected batch.
      final drafts = AcademyDepartmentTransfer.prepare(source, nodes, links);
      if (await _commit(
          [...nodes, ...drafts], 'استيراد ${drafts.length} قسم تعليمي')) {
        _notice(
            'اكتمل الاستيراد المحلي لمسودات الأقسام مع حفظ إصدار الاستعادة.');
      }
    } catch (e) {
      _notice('رفض استيراد الأقسام: ${describeError(e)}');
    } finally {
      controller.dispose();
    }
  }

  Future<void> _details(Map<String, dynamic> row) async {
    final stats = (AcademyDepartments.portfolio(nodes))
        .firstWhere((item) => item['id'] == row['id']);
    final linked = nodes
        .where(
            (n) => n['type'] == 'discipline' && n['departmentId'] == row['id'])
        .toList();
    await showSettledDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('${row['title']} — ملف القسم الأكاديمي'),
              content: SizedBox(
                  width: 570,
                  child: SingleChildScrollView(
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                          'الرمز: ${row['departmentCode'] ?? '—'} • المسؤول: ${row['academicOwner'] ?? '—'}'),
                      Text('الرسالة: ${row['mission'] ?? 'غير محددة'}'),
                      const SizedBox(height: 8),
                      const Text('الأهداف التعليمية:'),
                      for (final item
                          in (row['learningObjectives'] as List?) ?? [])
                        Text('• $item'),
                      Text(
                          'السعة التخطيطية: ${row['studentCapacity'] ?? 0} • المراجعة كل ${row['reviewCycleMonths'] ?? 12} شهرًا'),
                      Text(
                          'لغة التدريس: ${row['language'] ?? 'ar'} • التخصصات: ${stats['specializations']} • المسارات: ${stats['tracks']}'),
                      Text(
                          'البرامج: ${stats['programs']} • الدورات: ${stats['courses']} • الوحدات: ${stats['units']}'),
                      Text(
                          'الدروس: ${stats['lessons']} • المهارات: ${stats['skills']} • زمن الدروس المخطط: ${(stats['plannedLessonSeconds'] as int) ~/ 3600} ساعة'),
                      const SizedBox(height: 8),
                      const Text('التخصصات المرتبطة:'),
                      if (linked.isEmpty)
                        const HorizonInlineEmpty('لا توجد تخصصات مرتبطة بعد.'),
                      for (final spec in linked)
                        Text('• ${spec['title']} (${spec['status']})'),
                      const SizedBox(height: 8),
                      const Text('فحص الجاهزية:'),
                      if ((stats['warnings'] as List).isEmpty)
                        const HorizonInlineEmpty(
                            'لا توجد نواقص في الملف المحلي.'),
                      for (final warning in stats['warnings'] as List)
                        Text('• $warning'),
                      const Text(
                          'هذه الإحصاءات مأخوذة من المنهج المحلي فقط؛ ليست أدلة إنجاز طلاب معتمدة.'),
                    ],
                  ))),
              actions: [
                FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      if (!mounted) return;
                      Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => AcademyDepartmentOperationsScreen(
                                  store: widget.store,
                                  departmentId: row['id'].toString(),
                                  canEdit: widget.canEdit)));
                    },
                    icon: const Icon(Icons.settings_suggest_outlined),
                    label: const Text('مركز تشغيل القسم')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق')),
              ],
            ));
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final fields = nodes.where((n) => n['type'] == 'field').toList();
    final report = AcademyDepartments.summary(nodes);
    final rows = nodes.where((n) => n['type'] == 'department').where((n) {
      if (!widget.canEdit &&
          (n['status'] != 'published' || n['archived'] == true)) {
        return false;
      }
      if (statusFilter != 'all' && n['status'] != statusFilter) return false;
      if (fieldFilter != 'all' && n['parentId'] != fieldFilter) return false;
      final query = search.trim().toLowerCase();
      return query.isEmpty ||
          [n['title'], n['departmentCode'], n['mission'], n['academicOwner']]
              .join(' ')
              .toLowerCase()
              .contains(query);
    }).toList();
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('استوديو الأقسام التعليمية'),
            actions: [
              IconButton(
                  tooltip: 'إعادة تحميل',
                  onPressed: saving ? null : () => setState(_load),
                  icon: const Icon(Icons.refresh_outlined)),
            ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text('الأقسام التعليمية — محرر وهيكل وتبعيات',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text(
              'العمل هنا محلي ويمكن استخدامه دون إنترنت. الاعتماد المحلي لا ينشر سجلاً مؤسسياً، ولا ينتج درجات أو شهادات طلاب.'),
          if (readError != null)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(readError!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip(label: Text('الأقسام: ${report['total']}')),
            Chip(
                label:
                    Text('تحتاج استكمالاً: ${report['requiringAttention']}')),
            Chip(
                label: Text(
                    'تخصصات بلا قسم: ${report['unassignedSpecializations']}')),
            if (widget.canEdit && readError == null) ...[
              FilledButton.icon(
                  onPressed: saving ? null : () => _edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('إنشاء قسم')),
              OutlinedButton.icon(
                  onPressed: saving ? null : _assign,
                  icon: const Icon(Icons.link),
                  label: const Text('ربط التخصصات')),
              OutlinedButton.icon(
                  onPressed: saving ? null : _import,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('استيراد الأقسام')),
            ],
            OutlinedButton.icon(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => const AcademyCloudGovernanceScreen(
                            initialType: 'department'))),
                icon: const Icon(Icons.cloud_outlined),
                label: const Text('الحوكمة الخادمية')),
            OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                      ClipboardData(text: AcademyDepartments.csvExport(nodes)));
                  _notice('نُسخ تقرير الأقسام المحلي CSV');
                },
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('تقرير CSV')),
            OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(
                      text: AcademyDepartments.jsonExport(nodes)));
                  _notice('نُسخ تدقيق الأقسام JSON');
                },
                icon: const Icon(Icons.data_object),
                label: const Text('تدقيق JSON')),
            OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(
                      text: AcademyDepartmentTransfer.exportJson(nodes)));
                  _notice(
                      'نُسخت ملفات تعريف الأقسام بصيغة JSON قابلة للاستيراد كمسودات');
                },
                icon: const Icon(Icons.copy_all_outlined),
                label: const Text('تصدير الأقسام JSON')),
          ]),
          if (revisions.isNotEmpty)
            Text(
                'الإصدارات المحفوظة: ${revisions.length} — الاستعادة عبر سجل إصدارات المنهج الأصلي.'),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              onChanged: (v) => setState(() => search = v),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'بحث بالاسم والرمز والرسالة والمسؤول')),
          Wrap(spacing: 12, runSpacing: 8, children: [
            SizedBox(
                width: 190,
                child: AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: statusFilter,
                    decoration: const InputDecoration(labelText: 'الحالة'),
                    items: const [
                      DropdownMenuItem(
                          value: 'all', child: Text('جميع الحالات')),
                      DropdownMenuItem(value: 'draft', child: Text('مسودة')),
                      DropdownMenuItem(
                          value: 'in_review', child: Text('قيد المراجعة')),
                      DropdownMenuItem(
                          value: 'approved', child: Text('معتمد محلياً')),
                      DropdownMenuItem(
                          value: 'published', child: Text('منشور محلياً'))
                    ],
                    onChanged: (v) =>
                        setState(() => statusFilter = v ?? 'all'))),
            SizedBox(
                width: 240,
                child: AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: fieldFilter,
                    decoration: const InputDecoration(labelText: 'المجال'),
                    items: [
                      const DropdownMenuItem(
                          value: 'all', child: Text('جميع المجالات')),
                      for (final f in fields)
                        DropdownMenuItem(
                            value: f['id'].toString(),
                            child: Text('${f['title']}'))
                    ],
                    onChanged: (v) =>
                        setState(() => fieldFilter = v ?? 'all'))),
          ]),
          if (rows.isEmpty)
            const ListTile(title: HorizonInlineEmpty('لا توجد أقسام مطابقة')),
          for (final row in rows)
            Card(
                child: ListTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: Text('${row['title']} • ${row['departmentCode'] ?? ''}'),
              subtitle: Builder(builder: (_) {
                final stats = (report['departments'] as List)
                    .firstWhere((n) => n['id'] == row['id']);
                return Text(
                    'المجال: ${fields.where((n) => n['id'] == row['parentId']).map((n) => n['title']).firstOrNull ?? row['parentId']}\n'
                    'التخصصات: ${stats['specializations']} • المسارات: ${stats['tracks']} • '
                    'الحالة: ${AcademyCurriculum.stateLabels[row['status']] ?? row['status']} • '
                    'النواقص: ${(stats['warnings'] as List).length}');
              }),
              isThreeLine: true,
              onTap: () => _details(row),
              trailing: widget.canEdit && readError == null
                  ? PopupMenuButton<String>(
                      enabled: !saving,
                      onSelected: (action) {
                        if (action == 'edit') {
                          _edit(row);
                          return;
                        }
                        if (action == 'archive') {
                          _archive(row);
                          return;
                        }
                        _changeState(row, action);
                      },
                      itemBuilder: (_) => [
                            if (row['status'] != 'published')
                              const PopupMenuItem(
                                  value: 'edit', child: Text('تحرير')),
                            PopupMenuItem(
                                value: 'archive',
                                child: Text(row['archived'] == true
                                    ? 'استعادة القسم من الأرشيف'
                                    : 'أرشفة القسم (بعد فحص التبعيات)')),
                            for (final to in AcademyCurriculum
                                    .allowedTransitions[row['status']] ??
                                const <String>{})
                              PopupMenuItem(
                                  value: to,
                                  child: Text(
                                      'نقل إلى ${AcademyCurriculum.stateLabels[to]}')),
                          ])
                  : null,
            )),
        ]));
  }
}
