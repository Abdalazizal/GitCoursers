import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/storage/local_store.dart';
import '../../core/academy/academy_domain_extensions.dart';
import '../../core/academy/academy_domain_schema_editor.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/academy_domain_import_service.dart';
import '../../core/academy/curriculum_revisions.dart';
import 'domain_values_editor.dart';

import '../../core/errors/academy_error_text.dart';

/// Offline configuration workspace. Never grants server approval or publication.
class DomainOperationsScreen extends StatefulWidget {
  const DomainOperationsScreen(
      {super.key, required this.store, required this.canEdit});
  final LocalStore store;
  final bool canEdit;
  @override
  State<DomainOperationsScreen> createState() => _DomainOperationsScreenState();
}

class _DomainOperationsScreenState extends State<DomainOperationsScreen> {
  static const key = 'academy_domain_workspace_v587';
  final schemaEditor = TextEditingController();
  final importEditor = TextEditingController();
  final fromEditor = TextEditingController();
  final untilEditor = TextEditingController();
  String status = 'draft';
  String message = '';
  Map<String, dynamic>? preview;
  String? original;
  String? importSnapshot;
  final fieldKey = TextEditingController();
  final fieldLabel = TextEditingController();
  final fieldOptions = TextEditingController();
  final fieldMin = TextEditingController();
  final fieldMax = TextEditingController();
  String fieldType = 'text';
  bool fieldRequired = false;
  int? editingIndex;
  @override
  void initState() {
    super.initState();
    original = widget.store.read(key);
    try {
      final saved = original == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(original!));
      schemaEditor.text =
          const JsonEncoder.withIndent('  ').convert(saved['schema'] ?? []);
      fromEditor.text = (saved['visibleFrom'] ?? '').toString();
      untilEditor.text = (saved['visibleUntil'] ?? '').toString();
      status = AcademyDomainExtensions.lifecycle.contains(saved['status'])
          ? saved['status'].toString()
          : 'draft';
    } catch (_) {
      schemaEditor.text = '[]';
      message = 'تعذر قراءة الإعدادات المحفوظة؛ لم تُستبدل البيانات القديمة';
    }
  }

  @override
  void dispose() {
    schemaEditor.dispose();
    importEditor.dispose();
    fromEditor.dispose();
    untilEditor.dispose();
    fieldKey.dispose();
    fieldLabel.dispose();
    fieldOptions.dispose();
    fieldMin.dispose();
    fieldMax.dispose();
    super.dispose();
  }

  Map<String, dynamic> _candidate() => {
        'schema': jsonDecode(schemaEditor.text),
        'status': status,
        if (fromEditor.text.trim().isNotEmpty)
          'visibleFrom': fromEditor.text.trim(),
        if (untilEditor.text.trim().isNotEmpty)
          'visibleUntil': untilEditor.text.trim(),
      };
  List<String> _issues(Map<String, dynamic> value) {
    final raw = value['schema'];
    return [
      if (raw is! List)
        'schema_must_be_array'
      else
        ...AcademyDomainExtensions.schemaIssues(raw),
      ...AcademyDomainExtensions.scheduleIssues(value)
    ];
  }

  Future<void> _save() async {
    if (!widget.canEdit) return;
    try {
      final candidate = _candidate();
      final issues = _issues(candidate);
      final expectedNodes = widget.store.read(AcademyCurriculum.nodesKey);
      if (issues.isEmpty) {
        issues.addAll(AcademyDomainSchemaEditor.impactIssues(
            AcademyDomainSchemaEditor.decode(schemaEditor.text),
            widget.store.readRecords(AcademyCurriculum.nodesKey)));
      }
      if (issues.isNotEmpty) {
        setState(() => message = 'تعذر الحفظ: ${issues.join('، ')}');
        return;
      }
      final encoded = jsonEncode(candidate);
      await widget.store.writeIfUnchanged(key, encoded,
          expectedRaw: original,
          additionalExpected: {AcademyCurriculum.nodesKey: expectedNodes});
      original = encoded;
      if (mounted) {
        setState(() =>
            message = 'حُفظت الإعدادات محليًا. لا تمثل موافقة نشر خادمية.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => message = 'لم تُحفظ البيانات: ${describeError(e)}');
      }
    }
  }

  void _resetFieldEditor() {
    fieldKey.clear();
    fieldLabel.clear();
    fieldOptions.clear();
    fieldMin.clear();
    fieldMax.clear();
    fieldType = 'text';
    fieldRequired = false;
    editingIndex = null;
  }

  List<Map<String, dynamic>> _schema() =>
      AcademyDomainSchemaEditor.decode(schemaEditor.text);
  void _editVisualField(int index) {
    try {
      final entry = _schema()[index];
      setState(() {
        editingIndex = index;
        fieldKey.text = entry['key'] as String;
        fieldLabel.text = entry['label'] as String;
        fieldType = entry['type'] as String;
        fieldRequired = entry['required'] == true;
        fieldOptions.text =
            (entry['options'] is List ? entry['options'] as List : [])
                .join('\n');
        fieldMin.text = entry['min']?.toString() ?? '';
        fieldMax.text = entry['max']?.toString() ?? '';
        message = 'تحرير الحقل؛ راجع التغييرات ثم احفظ المخطط';
      });
    } catch (e) {
      setState(() => message = 'تعذر فتح الحقل: ${describeError(e)}');
    }
  }

  void _moveVisualField(int index, int offset) {
    if (!widget.canEdit) return;
    try {
      final next =
          AcademyDomainSchemaEditor.move(_schema(), index, index + offset);
      setState(() {
        schemaEditor.text = AcademyDomainSchemaEditor.encode(next);
        _resetFieldEditor();
        message = 'تغير الترتيب. اضغط حفظ لتثبيت الإعدادات.';
      });
    } catch (e) {
      setState(() => message = 'تعذر ترتيب الحقل: ${describeError(e)}');
    }
  }

  void _deleteVisualField(int index) {
    if (!widget.canEdit) return;
    try {
      final next = AcademyDomainSchemaEditor.remove(_schema(), index,
          widget.store.readRecords(AcademyCurriculum.nodesKey));
      setState(() {
        schemaEditor.text = AcademyDomainSchemaEditor.encode(next);
        _resetFieldEditor();
        message = 'أُزيل تعريف الحقل غير المستخدم؛ اضغط حفظ لتثبيته.';
      });
    } catch (e) {
      setState(() =>
          message = 'مُنعت إزالة الحقل لحماية القيم: ${describeError(e)}');
    }
  }

  void _addVisualField() {
    if (!widget.canEdit) return;
    try {
      final candidate = <String, dynamic>{
        'key': fieldKey.text.trim(),
        'label': fieldLabel.text.trim(),
        'type': fieldType,
        'required': fieldRequired,
        if (fieldType == 'choice')
          'options': fieldOptions.text
              .split(RegExp(r'\r?\n'))
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList(),
        if ((fieldType == 'text' || fieldType == 'number') &&
            fieldMin.text.trim().isNotEmpty)
          'min': num.parse(fieldMin.text.trim()),
        if ((fieldType == 'text' || fieldType == 'number') &&
            fieldMax.text.trim().isNotEmpty)
          'max': num.parse(fieldMax.text.trim()),
      };
      final next = AcademyDomainSchemaEditor.upsert(_schema(), candidate,
          index: editingIndex);
      final issues = AcademyDomainSchemaEditor.impactIssues(
          next, widget.store.readRecords(AcademyCurriculum.nodesKey));
      if (issues.isNotEmpty) {
        setState(() => message = issues.join('، '));
        return;
      }
      setState(() {
        schemaEditor.text = AcademyDomainSchemaEditor.encode(next);
        _resetFieldEditor();
        message = 'عُدّل مخطط الحقول؛ اضغط حفظ لتخزينه محليًا';
      });
    } catch (e) {
      setState(() => message = 'تعذر تحديث الحقل: ${describeError(e)}');
    }
  }

  Future<void> _editDomainValues(String domainId) async {
    if (!widget.canEdit) return;
    try {
      final savedConfig = widget.store.read(key);
      final persisted = savedConfig == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(savedConfig) as Map);
      final schema = _schema();
      if (jsonEncode(persisted['schema'] ?? []) != jsonEncode(schema)) {
        throw StateError('احفظ مخطط الحقول أولًا، ثم أعد تحرير قيم المجالات');
      }
      final rawNodes = widget.store.read(AcademyCurriculum.nodesKey);
      final rawLinks = widget.store.read(AcademyCurriculum.linksKey);
      final rawRevisions = widget.store.read(CurriculumRevisions.key);
      final nodes = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final links = widget.store.readRecords(AcademyCurriculum.linksKey);
      final revisions = widget.store.readRecords(CurriculumRevisions.key);
      CurriculumRevisions.validate(revisions);
      final index =
          nodes.indexWhere((n) => n['id'] == domainId && n['type'] == 'field');
      if (index < 0) throw StateError('لم يعد المجال موجودًا');
      final domain = nodes[index];
      if (domain['status'] == 'published') {
        throw StateError('اسحب المجال المنشور إلى المراجعة قبل تعديل قيمه');
      }
      final existing = domain['customFields'];
      if (existing != null && existing is! Map) {
        throw StateError('قيم المجال الحالية غير صالحة');
      }
      if (!mounted) return;
      final values = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (_) => DomainValuesEditor(
              schema: schema,
              initial: existing == null
                  ? {}
                  : Map<String, dynamic>.from(existing as Map)));
      if (values == null || !mounted) return;
      final changed =
          CurriculumRevisions.edit(domain, {...domain, 'customFields': values});
      final next = [...nodes];
      next[index] = changed;
      final issues = [
        ...AcademyDomainSchemaEditor.impactIssues(schema, [changed]),
        ...AcademyCurriculum.validateAll(next, links),
      ];
      if (issues.isNotEmpty) throw FormatException(issues.first);
      await widget.store.writeRecordsBatch({
        AcademyCurriculum.nodesKey: next,
        CurriculumRevisions.key: [
          ...revisions,
          CurriculumRevisions.snapshot(
              nodes, links, 'تحرير قيم حقول المجال $domainId')
        ],
      }, expectedRaw: {
        AcademyCurriculum.nodesKey: rawNodes,
        AcademyCurriculum.linksKey: rawLinks,
        CurriculumRevisions.key: rawRevisions,
        key: savedConfig,
      });
      if (mounted) {
        setState(() => message =
            'حُفظت قيم $domainId محليًا مع سجل استعادة. لا تمثل اعتمادًا خادميًا.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => message = 'لم تُحفظ قيم المجال: ${describeError(e)}');
      }
    }
  }

  void _previewImport() {
    try {
      importSnapshot = widget.store.read(AcademyCurriculum.nodesKey);
      final existing = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final links = widget.store.readRecords(AcademyCurriculum.linksKey);
      setState(() {
        preview = AcademyDomainImportService.prepare(
            importEditor.text, existing, links);
        message = 'المعاينة لا تغير البيانات. الاستيراد يتطلب موافقة صريحة.';
      });
    } catch (e) {
      setState(() => message = 'تعذرت معاينة الاستيراد: ${describeError(e)}');
    }
  }

  Future<void> _commitImport() async {
    if (!widget.canEdit || preview?['ready'] != true) return;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('تأكيد الاستيراد المحلي'),
              content: Text(
                  'سيتم إدخال ${(preview!['accepted'] as List).length} مجالًا بحالة مسودة. لا يمكن نشرها تلقائيًا.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('تأكيد الاستيراد'))
              ],
            ));
    if (confirmed != true || !mounted) return;
    try {
      final count = await AcademyDomainImportService.commit(
          widget.store, importEditor.text,
          canEdit: widget.canEdit, expectedNodesRaw: importSnapshot);
      if (!mounted) return;
      setState(() {
        preview = null;
        importSnapshot = null;
        message = 'تم استيراد $count مجالًا كمسودات محلية';
      });
    } catch (e) {
      if (mounted) {
        setState(() =>
            message = 'أُلغي الاستيراد دون تغيير السجلات: ${describeError(e)}');
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
        appBar:
            AcademyAppBar(title: const Text('مركز تشغيل المجالات التعليمية')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
              'إعدادات محلية قابلة للحفظ، وليست صلاحيات خادم أو نشرًا تلقائيًا.'),
          const SizedBox(height: 12),
          Text('محرر الحقول الديناميكية — بصري وJSON',
              style: Theme.of(context).textTheme.titleMedium),
          const Text(
              'الصيغة: [{"key":"level","label":"المستوى","type":"choice","required":true,"options":["مبتدئ","متقدم"]}]'),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.long)
              ],
              controller: schemaEditor,
              maxLines: 7,
              enabled: widget.canEdit,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'تعريف الحقول')),
          const SizedBox(height: 12),
          Builder(builder: (context) {
            try {
              final fields = _schema();
              return Column(children: [
                for (var i = 0; i < fields.length; i++)
                  ListTile(
                    title: Text('${fields[i]['label']} (${fields[i]['key']})'),
                    subtitle: Text(
                        '${fields[i]['type']} • ${fields[i]['required'] == true ? 'إلزامي' : 'اختياري'}'),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'إدارة الحقل',
                      enabled: widget.canEdit,
                      onSelected: (action) {
                        if (action == 'edit') _editVisualField(i);
                        if (action == 'up') _moveVisualField(i, -1);
                        if (action == 'down') _moveVisualField(i, 1);
                        if (action == 'delete') _deleteVisualField(i);
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                            value: 'edit', child: Text('تعديل')),
                        if (i > 0)
                          const PopupMenuItem(
                              value: 'up', child: Text('نقل لأعلى')),
                        if (i < fields.length - 1)
                          const PopupMenuItem(
                              value: 'down', child: Text('نقل لأسفل')),
                        const PopupMenuItem(
                            value: 'delete', child: Text('حذف غير مستخدم')),
                      ],
                    ),
                  ),
              ]);
            } catch (e) {
              return Text(
                  'لا يمكن عرض الحقول بصريًا قبل إصلاح JSON: ${describeError(e)}');
            }
          }),
          Text(
              editingIndex == null
                  ? 'إضافة حقل بصري'
                  : 'تعديل الحقل رقم ${editingIndex! + 1}',
              style: Theme.of(context).textTheme.titleMedium),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: fieldKey,
              enabled: widget.canEdit,
              decoration: const InputDecoration(
                  labelText: 'المعرف التقني (بالإنجليزية)')),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: fieldLabel,
              enabled: widget.canEdit,
              decoration: const InputDecoration(labelText: 'اسم الحقل')),
          AcademyDropdownFormField<String>(
              isExpanded: true,
              initialValue: fieldType,
              items: const [
                DropdownMenuItem(value: 'text', child: Text('نص')),
                DropdownMenuItem(value: 'number', child: Text('رقم')),
                DropdownMenuItem(value: 'boolean', child: Text('نعم / لا')),
                DropdownMenuItem(value: 'date', child: Text('تاريخ')),
                DropdownMenuItem(value: 'choice', child: Text('اختيارات'))
              ],
              onChanged: widget.canEdit
                  ? (v) => setState(() => fieldType = v ?? 'text')
                  : null),
          if (fieldType == 'choice')
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.long)
                ],
                controller: fieldOptions,
                enabled: widget.canEdit,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'الاختيارات (كل اختيار في سطر)')),
          if (fieldType == 'number' || fieldType == 'text') ...[
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: fieldMin,
                enabled: widget.canEdit,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'الحد الأدنى (رقم أو طول النص) — اختياري')),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: fieldMax,
                enabled: widget.canEdit,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration:
                    const InputDecoration(labelText: 'الحد الأعلى — اختياري')),
          ],
          SwitchListTile(
              title: const Text('حقل إلزامي'),
              value: fieldRequired,
              onChanged: widget.canEdit
                  ? (v) => setState(() => fieldRequired = v)
                  : null),
          HorizonFlow(spacing: 8, children: [
            OutlinedButton.icon(
                onPressed: widget.canEdit ? _addVisualField : null,
                icon: Icon(editingIndex == null
                    ? Icons.add_circle_outline
                    : Icons.check),
                label:
                    Text(editingIndex == null ? 'إضافة الحقل' : 'تحديث الحقل')),
            if (editingIndex != null)
              TextButton(
                  onPressed: () => setState(_resetFieldEditor),
                  child: const Text('إلغاء تعديل الحقل')),
          ]),
          const Divider(height: 26),
          Text('قيم الحقول على المجالات المسجلة',
              style: Theme.of(context).textTheme.titleMedium),
          const Text(
              'يجب حفظ تعريف الحقول أولًا؛ يمنع تعديل المجالات المنشورة أو تغيير بيانات متزامنة.'),
          Builder(builder: (context) {
            try {
              final domains = widget.store
                  .readRecords(AcademyCurriculum.nodesKey)
                  .where((n) => n['type'] == 'field' && n['archived'] != true)
                  .toList();
              return Column(children: [
                for (final domain in domains)
                  ListTile(
                    title: Text(
                        domain['title']?.toString() ?? domain['id'].toString()),
                    subtitle: Text(
                        '${domain['id']} • قيم محفوظة: ${domain['customFields'] is Map ? (domain['customFields'] as Map).length : 0}'),
                    trailing: IconButton(
                        tooltip: 'تحرير قيم المجال',
                        onPressed: widget.canEdit &&
                                domain['status'] != 'published'
                            ? () => _editDomainValues(domain['id'].toString())
                            : null,
                        icon: const Icon(Icons.tune_outlined)),
                  ),
              ]);
            } catch (e) {
              return Text('تعذر قراءة المجالات: ${describeError(e)}');
            }
          }),
          const SizedBox(height: 12),
          AcademyDropdownFormField<String>(
              isExpanded: true,
              initialValue: status,
              decoration: const InputDecoration(
                  labelText: 'حالة محلية (ليست اعتمادًا)'),
              items: const [
                DropdownMenuItem(value: 'draft', child: Text('مسودة')),
                DropdownMenuItem(
                    value: 'in_review', child: Text('قيد المراجعة')),
                DropdownMenuItem(
                    value: 'approved', child: Text('معتمد محليًا')),
                DropdownMenuItem(
                    value: 'published', child: Text('منشور محليًا'))
              ],
              onChanged: widget.canEdit
                  ? (v) => setState(() => status = v ?? 'draft')
                  : null),
          const SizedBox(height: 12),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: fromEditor,
              enabled: widget.canEdit,
              decoration: const InputDecoration(
                  labelText: 'بداية العرض (ISO 8601 مع منطقة زمنية)',
                  hintText: '2026-11-20T09:00:00+03:00')),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: untilEditor,
              enabled: widget.canEdit,
              decoration: const InputDecoration(
                  labelText: 'نهاية العرض (ISO 8601 مع منطقة زمنية)')),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: widget.canEdit ? _save : null,
              icon: const Icon(Icons.save_outlined),
              label: const Text('تحقق واحفظ محليًا')),
          OutlinedButton.icon(
              onPressed: () {
                try {
                  final data = _candidate();
                  final issues = _issues(data);
                  setState(() => message = issues.isEmpty
                      ? 'الحقول والجدولة سليمة بنيويًا'
                      : issues.join('، '));
                } catch (e) {
                  setState(() =>
                      message = 'صيغة JSON غير صالحة: ${describeError(e)}');
                }
              },
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('فحص الإعدادات')),
          OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(
                    text: jsonEncode(
                        {'domainWorkspace': widget.store.read(key)})));
                if (mounted) {
                  setState(() => message = 'نُسخت نسخة إعدادات محلية');
                }
              },
              icon: const Icon(Icons.copy_all),
              label: const Text('تصدير الإعدادات')),
          const Divider(height: 32),
          Text('مؤشرات المجالات الحالية',
              style: Theme.of(context).textTheme.titleMedium),
          Builder(builder: (context) {
            try {
              final stats = AcademyDomainImportService.analytics(
                  widget.store.readRecords(AcademyCurriculum.nodesKey));
              return Text(
                  'الإجمالي: ${stats['total']} • النشطة: ${stats['active']} • المؤرشفة: ${stats['archived']} • المسودات: ${stats['draft']} • دون مالك علمي: ${stats['withoutOwner']}');
            } catch (e) {
              return Text('تعذر قراءة المؤشرات: ${describeError(e)}');
            }
          }),
          OutlinedButton.icon(
              onPressed: () async {
                try {
                  final data = AcademyDomainImportService.exportFields(
                      widget.store.readRecords(AcademyCurriculum.nodesKey));
                  await Clipboard.setData(ClipboardData(text: data));
                  if (mounted) {
                    setState(() => message = 'نُسخت المجالات بصيغة JSON');
                  }
                } catch (e) {
                  if (mounted) {
                    setState(
                        () => message = 'تعذر التصدير: ${describeError(e)}');
                  }
                }
              },
              icon: const Icon(Icons.file_download_outlined),
              label: const Text('تصدير المجالات الحالية JSON')),
          const Divider(height: 32),
          Text('معاينة استيراد المجالات JSON',
              style: Theme.of(context).textTheme.titleMedium),
          const Text(
              'المطلوب: {"domains":[{"id":"field_1","title":"مجال","type":"field"}]}'),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.bulk)
              ],
              controller: importEditor,
              maxLines: 5,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'الصق بيانات الاستيراد')),
          OutlinedButton.icon(
              onPressed: _previewImport,
              icon: const Icon(Icons.preview_outlined),
              label: const Text('معاينة دون تعديل البيانات')),
          if (preview != null)
            Text(
                'مقبولة مبدئيًا: ${(preview!['accepted'] as List).length} • مرفوضة: ${(preview!['rejected'] as List).length} • أخطاء المنهج: ${(preview!['issues'] as List).length}\n${jsonEncode(preview!['rejected'])}\n${jsonEncode(preview!['issues'])}'),
          FilledButton.icon(
              onPressed: widget.canEdit && preview?['ready'] == true
                  ? _commitImport
                  : null,
              icon: const Icon(Icons.playlist_add_check),
              label: const Text('تأكيد الاستيراد المحلي بعد التحقق')),
          if (message.isNotEmpty)
            Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(message)),
        ]),
      );
}
