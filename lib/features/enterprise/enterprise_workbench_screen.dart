import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_ui_kit.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:convert';

import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/premium_stat_grid.dart';
import '../../app/widgets/reference_design_shell.dart';
import 'package:flutter/services.dart';

import '../../core/catalog/catalog_visuals.dart';
import '../../core/catalog/section_style.dart';
import '../../core/catalog/section_records.dart';
import '../../core/enterprise/enterprise_draft_contract.dart';
import '../../core/enterprise/enterprise_domain_rules.dart';
import '../../core/enterprise/enterprise_csv.dart';
import '../../core/enterprise/enterprise_clipboard_import.dart';
import '../../core/enterprise/enterprise_workflow.dart';
import '../../core/enterprise/enterprise_field_config.dart';
import '../../core/enterprise/enterprise_local_relations.dart';
import '../../core/enterprise/institution_local_rules.dart';
import 'enterprise_field_studio_screen.dart';
import '../../app/widgets/horizon_motion_surface.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// A real, local-first *draft registry*, not an institution backend or API.
/// It supports schema-specific validated data capture, local review states,
/// revisions, history, search, archive/restore, and JSON export for each of
/// the 136 future enterprise contracts without pretending to execute cloud,
/// payment, security, or AI operations.
class EnterpriseWorkbenchScreen extends StatefulWidget {
  const EnterpriseWorkbenchScreen({
    super.key,
    required this.store,
    required this.module,
    required this.section,
    required this.canManage,
    this.motion = true,
  });

  final LocalStore store;

  /// The module record; its title names the screen.
  final Map<String, dynamic> module;
  final Map<String, dynamic> section;

  /// Local UI protection only. Server-enforced permissions are a separate task.
  final bool canManage;
  final bool motion;

  @override
  State<EnterpriseWorkbenchScreen> createState() => _EnterpriseWorkbenchState();
}

class _EnterpriseWorkbenchState extends State<EnterpriseWorkbenchScreen> {
  /// The module's name, or a neutral name for a record without one.
  String get _moduleTitle {
    final title = '${widget.module['title'] ?? ''}'.trim();
    return title.isEmpty || title == 'null' ? 'مساحة العمل' : title;
  }

  late final String keyName = 'enterprise_drafts_v1_${widget.module['id']}';
  List<Map<String, dynamic>> records = [];
  String? _raw;
  String? error;
  String query = '';
  String status = 'all';
  bool archived = false;
  bool showContract = false;
  bool tableView = false;
  bool saving = false;
  List<Map<String, dynamic>> fieldSettings = [];
  String? designError;

  List<Map<String, dynamic>> get originalFields =>
      (widget.module['fields'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  List<Map<String, dynamic>> get fields =>
      EnterpriseFieldConfig.effective(originalFields, fieldSettings);
  List<Map<String, dynamic>> get visibleFields =>
      fields.where((entry) => entry['visible'] != false).toList();
  void _loadDesign() {
    try {
      fieldSettings = widget.store.readRecords(
          EnterpriseFieldConfig.key(widget.module['id'].toString()));
      designError = null;
    } catch (e) {
      designError =
          'تعذر تحميل خيارات الحقول، لن تتغير البيانات: ${describeError(e)}';
    }
  }

  @override
  void initState() {
    super.initState();
    _loadDesign();
    _reload();
  }

  void _reload() {
    try {
      final raw = widget.store.read(keyName);
      final result = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List)
              .map((row) => Map<String, dynamic>.from(row as Map))
              .toList();
      setState(() {
        records = result;
        _raw = raw;
        error = null;
      });
    } catch (e) {
      setState(() {
        error = 'تعذرت قراءة بيانات الوحدة دون المساس بها: ${describeError(e)}';
      });
    }
  }

  static const states = EnterpriseWorkflow.labels;

  String _shortLabel(String key) {
    const labels = <String, String>{
      'organization_id': 'معرّف المؤسسة',
      'campus_id': 'معرّف الفرع',
      'owner_id': 'معرّف المسؤول',
      'manager_id': 'معرّف المدير',
      'status': 'الحالة',
      'active': 'نشط',
      'enabled': 'مفعّل',
      'name': 'الاسم',
      'display_name': 'الاسم الظاهر',
      'legal_name': 'الاسم القانوني',
      'time_zone': 'المنطقة الزمنية',
      'locale': 'اللغة',
      'region': 'المنطقة',
      'slug': 'الاسم المختصر',
      'course_id': 'معرّف الدورة',
      'description': 'الوصف',
      'source_url': 'رابط المصدر',
      'version': 'الإصدار',
      'revision': 'المراجعة',
      'scope': 'النطاق',
      'capacity': 'السعة',
    };
    return labels[key] ?? key.replaceAll('_', ' ');
  }

  Widget _fieldInput(
      Map<String, dynamic> field, TextEditingController controller) {
    final key = field['key'].toString();
    final type = field['type']?.toString() ?? 'text';
    final caption = (field['label']?.toString() ?? '').trim();
    final custom = fieldSettings
        .any((entry) => entry['id'] == key && entry['label'] is String);
    final label = custom && caption.isNotEmpty ? caption : _shortLabel(key);
    final isRequired = field['required'] == true;
    final fill = CatalogVisuals.color(field['fillColor']);
    final corners = (field['cornerRadius'] as int? ?? 12).toDouble();
    final fieldBorder =
        OutlineInputBorder(borderRadius: BorderRadius.circular(corners));
    final references = EnterpriseLocalRelations.options(
        widget.store, widget.module['id'].toString(), key);
    if (type == 'boolean') {
      final current = controller.text.trim();
      if (current == 'true') controller.text = 'نعم';
      if (current == 'false') controller.text = 'لا';
      final normalized = controller.text.trim();
      final options = const ['نعم', 'لا'];
      return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AcademySelectField<String>(
            label: '$label${isRequired ? ' *' : ''}',
            value: options.contains(normalized) ? normalized : null,
            helperText: key,
            icon: Icons.check_box_outlined,
            options: const {'نعم': 'نعم', 'لا': 'لا'},
            onChanged: (value) => controller.text = value ?? '',
            validator: (_) => isRequired && controller.text.trim().isEmpty
                ? 'حقل مطلوب'
                : EnterpriseDraftContract.fieldIssue(
                    type, controller.text.trim()),
          ));
    }
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          controller: controller,
          maxLines: type == 'text' &&
                  RegExp(r'description|notes|details|summary').hasMatch(key)
              ? 3
              : 1,
          keyboardType: type == 'number'
              ? const TextInputType.numberWithOptions(
                  decimal: true, signed: true)
              : type == 'email'
                  ? TextInputType.emailAddress
                  : type == 'url'
                      ? TextInputType.url
                      : TextInputType.text,
          decoration: InputDecoration(
            labelText: '$label${isRequired ? ' *' : ''}',
            helperText: key,
            suffixIcon: references.isNotEmpty
                ? PopupMenuButton<String>(
                    constraints: const BoxConstraints(
                        minWidth: 210, maxWidth: 350, maxHeight: 430),
                    position: PopupMenuPosition.under,
                    tooltip: 'اختر من السجلات المحلية المرتبطة',
                    icon: const Icon(Icons.account_tree_outlined),
                    onSelected: (value) => controller.text = value,
                    itemBuilder: (_) => [
                      for (final option in references)
                        AcademyPremiumMenu.action<String>(
                            option['value'].toString(),
                            '${option['title']} · ${option['value']}',
                            Icons.account_tree_outlined)
                    ],
                  )
                : type == 'date'
                    ? IconButton(
                        tooltip: 'اختر تاريخاً',
                        icon: const Icon(Icons.event_outlined),
                        onPressed: () async {
                          final initial = DateTime.tryParse(controller.text) ??
                              DateTime.now();
                          final result = await horizonShowDatePicker(
                              context: context,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2100),
                              initialDate: initial.isBefore(DateTime(1900)) ||
                                      initial.isAfter(DateTime(2100))
                                  ? DateTime.now()
                                  : initial);
                          if (result != null) {
                            controller.text =
                                '${result.year.toString().padLeft(4, '0')}-'
                                '${result.month.toString().padLeft(2, '0')}-'
                                '${result.day.toString().padLeft(2, '0')}';
                          }
                        },
                      )
                    : null,
            prefixIcon: Icon(type == 'date'
                ? Icons.today_rounded
                : type == 'number'
                    ? Icons.numbers_rounded
                    : type == 'url'
                        ? Icons.link_outlined
                        : Icons.edit_outlined),
            border: fieldBorder,
            isDense: true,
            filled: fill != null,
            fillColor: fill?.withValues(alpha: .1),
          ),
          validator: (value) => isRequired && (value?.trim().isEmpty ?? true)
              ? 'حقل مطلوب'
              : EnterpriseDraftContract.fieldIssue(type, value?.trim() ?? ''),
        ));
  }

  Future<void> _fieldStudio() async {
    if (!widget.canManage || saving || error != null || designError != null) {
      return;
    }
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => EnterpriseFieldStudioScreen(
            store: widget.store,
            moduleId: widget.module['id'].toString(),
            moduleTitle: widget.module['title'].toString(),
            fields: originalFields)));
    if (changed == true && mounted) setState(_loadDesign);
  }

  Future<void> _changeStatus(Map<String, dynamic> item, String target) async {
    if (saving || error != null || !widget.canManage) return;
    final controller = TextEditingController();
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                title: Text('تغيير الحالة: ${states[target] ?? target}'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text(
                      'مراجعة محلية موثقة؛ لا تُنشئ اعتماداً رسمياً ولا تنفذ عملية خادم.'),
                  const SizedBox(height: 12),
                  TextField(
                      controller: controller,
                      autofocus: true,
                      maxLines: 3,
                      maxLength: 600,
                      decoration: const InputDecoration(
                          labelText: 'سبب الانتقال *',
                          border: OutlineInputBorder())),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('تسجيل القرار'))
                ],
              )));
      if (accepted != true || !mounted) return;
      final index = records.indexWhere((e) => e['id'] == item['id']);
      if (index < 0 || records[index]['revision'] != item['revision']) {
        _notice('تغير السجل؛ أعد تحميل البيانات');
        return;
      }
      try {
        final result = EnterpriseWorkflow.change(
            record: records[index],
            target: target,
            reason: controller.text,
            now: DateTime.now());
        final next = records.map((e) => Map<String, dynamic>.from(e)).toList();
        next[index] = result;
        await _persist(next);
      } catch (e) {
        _notice(describeError(e));
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _edit([Map<String, dynamic>? previous]) async {
    if (!widget.canManage || error != null || saving || designError != null) {
      return;
    }
    if (previous != null && !EnterpriseWorkflow.mayEdit(previous)) {
      _notice('أعد السجل إلى وضع المسودة من قائمة إجراءات المراجعة أولاً');
      return;
    }
    final formKey = GlobalKey<FormState>();
    final name =
        TextEditingController(text: previous?['title']?.toString() ?? '');
    final note =
        TextEditingController(text: previous?['note']?.toString() ?? '');
    final values = previous?['values'] is Map
        ? Map<String, dynamic>.from(previous!['values'] as Map)
        : <String, dynamic>{};
    final controllers = <String, TextEditingController>{
      for (final f in fields)
        f['key'].toString():
            TextEditingController(text: values[f['key']]?.toString() ?? ''),
    };
    final state = previous?['status']?.toString() ?? 'draft';
    try {
      final submitted = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => StatefulBuilder(
            builder: (dialog, refresh) => DiscardChangesGuard(
                controllers: [name, note, ...controllers.values],
                child: AlertDialog(
                  title: Text(previous == null
                      ? 'إنشاء سجل محلي · ${widget.module['title']}'
                      : 'تعديل السجل · ${widget.module['title']}'),
                  content: SizedBox(
                      width: 710,
                      child: Form(
                        key: formKey,
                        child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            const HorizonListRow(
                                dense: true,
                                leading: Icon(Icons.shield_outlined),
                                title: Text('مسودة على هذا الجهاز فقط'),
                                subtitle: Text(
                                    'هذا النموذج لا يغيّر بيانات مؤسسة حقيقية ولا يرسل الطلب إلى خادم.')),
                            TextFormField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: name,
                                autofocus: true,
                                decoration: const InputDecoration(
                                    labelText: 'عنوان السجل *',
                                    border: OutlineInputBorder()),
                                validator: (value) =>
                                    (value?.trim().isEmpty ?? true)
                                        ? 'عنوان السجل مطلوب'
                                        : null),
                            const SizedBox(height: 14),
                            for (final field in visibleFields)
                              _fieldInput(field, controllers[field['key']]!),
                            TextFormField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.long)
                                ],
                                controller: note,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                    labelText: 'ملاحظات وقرارات',
                                    border: OutlineInputBorder())),
                            const SizedBox(height: 12),
                          ]),
                        ),
                      )),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('إلغاء')),
                    FilledButton.icon(
                      onPressed: () {
                        if (formKey.currentState?.validate() != true) return;
                        final issues = EnterpriseDraftContract.validate(
                          title: name.text,
                          status: state,
                          values: {
                            for (final entry in controllers.entries)
                              entry.key: entry.value.text.trim()
                          },
                          fields: fields,
                          existing: records,
                          editingId: previous?['id']?.toString(),
                        );
                        issues.addAll(EnterpriseDomainRules.validate(
                            widget.module['id'].toString(), {
                          for (final entry in controllers.entries)
                            entry.key: entry.value.text.trim()
                        }));
                        issues
                            .addAll(EnterpriseLocalRelations.validateReferences(
                          store: widget.store,
                          moduleId: widget.module['id'].toString(),
                          values: {
                            for (final entry in controllers.entries)
                              entry.key: entry.value.text.trim()
                          },
                        ));
                        issues.addAll(InstitutionLocalRules.validate(
                            store: widget.store,
                            moduleId: widget.module['id'].toString(),
                            values: {
                              for (final entry in controllers.entries)
                                entry.key: entry.value.text.trim()
                            },
                            editingId: previous?['id']?.toString()));
                        if (issues.isNotEmpty) {
                          ScaffoldMessenger.of(dialog).showSnackBar(
                              SnackBar(content: Text(issues.first)));
                          return;
                        }
                        Navigator.pop(dialog, true);
                      },
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('حفظ المسودة'),
                    ),
                  ],
                ))),
      );
      if (submitted != true || !mounted) return;
      final now = DateTime.now().toUtc().toIso8601String();
      final recordId = previous?['id']?.toString() ??
          'local_${DateTime.now().microsecondsSinceEpoch}';
      final revision = (previous?['revision'] as int? ?? 0) + 1;
      final history = (previous?['history'] as List? ?? const [])
          .map((event) => Map<String, dynamic>.from(event as Map))
          .toList();
      history.add({
        'action': previous == null ? 'created' : 'updated',
        'status': state,
        'changedFields': previous == null
            ? controllers.keys.toList()
            : [
                for (final entry in controllers.entries)
                  if (values[entry.key]?.toString() != entry.value.text.trim())
                    entry.key
              ],
        'at': now,
        'revision': revision,
      });
      final candidate = <String, dynamic>{
        'id': recordId,
        'title': name.text.trim(),
        'note': note.text.trim(),
        'status': state,
        'values': {
          for (final entry in controllers.entries)
            entry.key: entry.value.text.trim()
        },
        'revision': revision,
        'createdAt': previous?['createdAt'] ?? now,
        'updatedAt': now,
        'archivedAt': previous?['archivedAt'],
        'history': history,
      };
      final next =
          records.map((record) => Map<String, dynamic>.from(record)).toList();
      if (previous == null) {
        next.insert(0, candidate);
      } else {
        final index = next.indexWhere((record) => record['id'] == recordId);
        if (index < 0 || records[index]['revision'] != previous['revision']) {
          _notice('السجل تغير أو حُذف؛ حدّث القائمة');
          return;
        }
        next[index] = candidate;
      }
      await _persist(next);
    } finally {
      name.dispose();
      note.dispose();
      for (final controller in controllers.values) {
        controller.dispose();
      }
    }
  }

  void _notice(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> _persist(List<Map<String, dynamic>> next) async {
    if (!widget.canManage || saving || error != null || designError != null) {
      return;
    }
    setState(() => saving = true);
    try {
      await widget.store
          .writeRecordsBatch({keyName: next}, expectedRaw: {keyName: _raw});
      if (mounted) {
        setState(() {
          records = next;
          _raw = widget.store.read(keyName);
        });
      }
      _notice('حُفظت البيانات محلياً بنجاح');
    } catch (e) {
      _notice('لم يُحفظ التغيير؛ قد تكون البيانات تغيرت: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _archive(Map<String, dynamic> item) async {
    if (!widget.canManage || saving || error != null || designError != null) {
      return;
    }
    try {
      final issues = InstitutionLocalRules.archiveIssues(
          store: widget.store,
          moduleId: widget.module['id'].toString(),
          record: item);
      if (issues.isNotEmpty) {
        _notice(issues.first);
        return;
      }
    } catch (e) {
      _notice('تعذر التحقق من المراجع: ${describeError(e)}');
      return;
    }
    final isArchived = SectionRecords.isArchived(item);
    final confirm = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
              title: Text(isArchived ? 'استعادة السجل؟' : 'أرشفة السجل؟'),
              content:
                  const Text('ستبقى كل مراجعات السجل محفوظة ويمكن الاستعادة.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: Text(isArchived ? 'استعادة' : 'أرشفة')),
              ],
            ));
    if (confirm != true ||
        !mounted ||
        !widget.canManage ||
        saving ||
        error != null) {
      return;
    }
    final next =
        records.map((record) => Map<String, dynamic>.from(record)).toList();
    final index = next.indexWhere((row) => row['id'] == item['id']);
    if (index == -1 || next[index]['revision'] != item['revision']) {
      _notice('السجل تغير؛ أعد تحميل القائمة');
      return;
    }
    final now = DateTime.now().toUtc();
    final changed = SectionRecords.setArchived(next[index],
        archived: !isArchived, now: now);
    final history = (changed['history'] as List? ?? const []).toList();
    history.add({
      'action': isArchived ? 'restored' : 'archived',
      'at': now.toIso8601String(),
      'revision': (changed['revision'] as int? ?? 0) + 1
    });
    changed['revision'] = (changed['revision'] as int? ?? 0) + 1;
    changed['history'] = history;
    next[index] = changed;
    await _persist(next);
  }

  Future<void> _copyExport() async {
    if (!widget.canManage || error != null) return;
    await Clipboard.setData(ClipboardData(
        text: const JsonEncoder.withIndent('  ').convert({
      'module': widget.module['id'],
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'records': records
    })));
    _notice('نُسخت سجلات هذه الوحدة إلى الحافظة؛ انتبه لخصوصية محتواها.');
  }

  /// Import uses a conflict-denying append contract. It never silently
  /// overwrites a record which already exists on this device.
  Future<void> _importClipboard() async {
    if (!widget.canManage || error != null || designError != null || saving) {
      return;
    }
    try {
      final source = (await Clipboard.getData('text/plain'))?.text;
      if (source == null || source.length > 2500000) {
        throw const FormatException('الحافظة فارغة أو أكبر من الحد الآمن');
      }
      final payload = jsonDecode(source);
      if (payload is! Map ||
          payload['module'] != widget.module['id'] ||
          payload['records'] is! List) {
        throw const FormatException('بيانات الحافظة لا تخص هذه الوحدة');
      }
      final incoming = payload['records'] as List;
      if (incoming.length > 2000) {
        throw const FormatException(
            'الحد الأقصى للاستيراد 2000 سجل دفعة واحدة');
      }
      final known = records.map((r) => r['id'].toString()).toSet();
      final imported = <Map<String, dynamic>>[];
      final seen = <String>{};
      for (final raw in incoming) {
        if (raw is! Map) throw const FormatException('صف غير صالح');
        final row = Map<String, dynamic>.from(raw);
        final id = row['id'];
        if (id is! String ||
            id.isEmpty ||
            known.contains(id) ||
            !seen.add(id)) {
          throw const FormatException(
              'يوجد معرّف مكرر؛ الاستيراد لم يغير أي سجل');
        }
        if (row['revision'] is! int ||
            (row['revision'] as int) < 1 ||
            row['history'] is! List ||
            row['values'] is! Map ||
            DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null ||
            row['archivedAt'] != null &&
                DateTime.tryParse(row['archivedAt']?.toString() ?? '') ==
                    null) {
          throw const FormatException('سجل غير متوافق أو تاريخه غير صالح');
        }
        final values = (row['values'] as Map).map(
            (key, value) => MapEntry(key.toString(), value?.toString() ?? ''));
        final issues = EnterpriseDraftContract.validate(
            title: row['title']?.toString() ?? '',
            status: row['status']?.toString() ?? '',
            values: values,
            fields: fields,
            existing: [...records, ...imported],
            editingId: id);
        issues.addAll(EnterpriseDomainRules.validate(
            widget.module['id'].toString(), values));
        issues.addAll(EnterpriseLocalRelations.validateReferences(
            store: widget.store,
            moduleId: widget.module['id'].toString(),
            values: values));
        issues.addAll(InstitutionLocalRules.validate(
            store: widget.store,
            moduleId: widget.module['id'].toString(),
            values: values,
            editingId: id));
        if (issues.isNotEmpty) throw FormatException(issues.first);
        imported.add(EnterpriseClipboardImport.untrustedDraft(
            row, DateTime.now().toUtc()));
      }
      if (!mounted) return;
      if (imported.isEmpty) {
        _notice('لا توجد سجلات جديدة');
        return;
      }
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                  title: Text('استيراد ${imported.length} سجل؟'),
                  content: const Text(
                      'لن تُستبدل السجلات الموجودة. ستُحوَّل حالات جميع السجلات الواردة إلى مسودات غير معتمدة مع حفظ مصدر القرار السابق في التاريخ. خذ نسخة احتياطية أولاً.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const Text('استيراد آمن'))
                  ]));
      if (accepted == true && mounted) {
        await _persist([...records, ...imported]);
      }
    } catch (e) {
      _notice('أُلغي الاستيراد دون تعديل السجلات: ${describeError(e)}');
    }
  }

  Future<void> _exportTable(List<Map<String, dynamic>> filtered) async {
    if (!widget.canManage || error != null) return;
    final keys = fields
        .where((e) => e['visible'] != false)
        .map((e) => e['key'].toString())
        .toList();
    final csv = EnterpriseCsv.encode(fields: keys, records: filtered);
    await Clipboard.setData(ClipboardData(text: csv));
    _notice('تم نسخ جدول CSV للفلاتر الحالية (${filtered.length} سجل)');
  }

  void _showActivity(Map<String, dynamic> item) {
    horizonShowBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(20),
                child: SizedBox(
                    height: 420,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('تاريخ السجل · ${item['title']}',
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 14),
                          Expanded(
                              child: HorizonListView.children(children: [
                            for (final event
                                in (item['history'] as List? ?? const [])
                                    .reversed)
                              HorizonListRow(
                                  leading: const Icon(Icons.history),
                                  title: Text(event['action'] ==
                                          'review_transition'
                                      ? '${states[event['from']] ?? event['from']} ← ${states[event['to']] ?? event['to']}'
                                      : (event['action']?.toString() ?? '')),
                                  isThreeLine: event['reason'] != null ||
                                      event['changedFields'] != null,
                                  subtitle: Text('${event['at'] ?? ''}'
                                      '${event['reason'] == null ? '' : '\nالسبب: ${event['reason']}'}'
                                      '${event['changedFields'] == null ? '' : '\nالحقول: ${event['changedFields']}'}'),
                                  trailing: Text('v${event['revision'] ?? 1}'))
                          ])),
                        ])))));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.canManage) {
      return Scaffold(
          appBar: AcademyAppBar(title: Text(_moduleTitle)),
          body: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 490),
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.lock_outline_rounded, size: 64),
                        const SizedBox(height: 18),
                        Text('الوصول مقيّد',
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 12),
                        const Text(
                            'هذه مساحة تخطيط مؤسسية محلية. يجب تفعيل الإدارة المحلية صراحةً من قائمة الأدوات، أو الدخول بحساب مدير مصرح. هذه الحماية واجهية وليست تفويضاً خادمياً.',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.arrow_back),
                            label: const Text('العودة للأقسام')),
                      ])))));
    }
    final style = SectionStyle.normalize({...widget.section, ...widget.module});
    final cardRadius = style['cornerRadius'] as int;
    final iconSize = style['iconSize'] as int;
    final textScale = style['textScale'] as double;
    final tint = CatalogVisuals.color(widget.module['color']) ??
        CatalogVisuals.color(widget.section['color']) ??
        Theme.of(context).colorScheme.primary;
    final current =
        records.where((e) => !SectionRecords.isArchived(e)).toList();
    final done = current.where((e) => e['status'] == 'accepted_local').length;
    final review = current.where((e) => e['status'] == 'in_review').length;
    final filtered = records
        .where((record) =>
            SectionRecords.isArchived(record) == archived &&
            (status == 'all' || record['status'] == status) &&
            SectionRecords.normalized(
                    '${record['title']} ${record['note']} ${record['values']}')
                .contains(SectionRecords.normalized(query)))
        .toList()
      ..sort((a, b) => (b['updatedAt'] ?? '')
          .toString()
          .compareTo((a['updatedAt'] ?? '').toString()));
    return Scaffold(
      appBar: AcademyAppBar(title: Text(_moduleTitle), actions: [
        IconButton(
            onPressed: _reload,
            tooltip: 'تحديث السجلات',
            icon: const Icon(Icons.refresh_rounded)),
        IconButton(
            onPressed: _fieldStudio,
            tooltip: 'تخصيص حقول النظام',
            icon: const Icon(Icons.tune_rounded)),
        IconButton(
            onPressed: _importClipboard,
            tooltip: 'استيراد سجلات JSON من الحافظة',
            icon: const Icon(Icons.file_download_outlined)),
        IconButton(
            onPressed: _copyExport,
            tooltip: 'نسخ بيانات الوحدة JSON',
            icon: const Icon(Icons.ios_share_outlined)),
      ]),
      floatingActionButton: autoHideFab(error == null && !saving
          ? FloatingActionButton.extended(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('سجل جديد'))
          : null),
      body: SafeArea(
          child: CustomScrollView(slivers: [
        SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
                delegate: SliverChildListDelegate([
              ReferenceHeroDeck(
                title: widget.module['title']?.toString() ?? 'مساحة عمل مؤسسية',
                subtitle:
                    'مرحلة تصميم وتنظيم للواجهة الإدارية مع بطاقات مؤشرات، أوضاع عرض، وفلاتر واضحة قبل استكمال الأنظمة التشغيلية التفصيلية.',
                icon: Icons.dashboard_customize_outlined,
                metrics: [
                  PremiumStat(
                      label: 'السجلات',
                      count: current.length,
                      icon: Icons.inventory_2_outlined),
                  PremiumStat(
                      label: 'قيد المراجعة',
                      count: review,
                      icon: Icons.rate_review_outlined),
                  PremiumStat(
                      label: 'مكتملة محلياً',
                      count: done,
                      icon: Icons.verified_outlined),
                  PremiumStat(
                      label: 'الحقول المرئية',
                      count: visibleFields.length,
                      icon: Icons.view_column_outlined),
                ],
                actions: [
                  if (widget.canManage)
                    ReferenceQuickAction(
                        label: 'إضافة سجل',
                        icon: Icons.add_circle_outline,
                        onTap: () => _edit(),
                        selected: true),
                  if (widget.canManage)
                    ReferenceQuickAction(
                        label: 'تخصيص الحقول',
                        icon: Icons.tune_rounded,
                        onTap: _fieldStudio),
                  ReferenceQuickAction(
                      label: tableView ? 'عرض البطاقات' : 'عرض الجدول',
                      icon: tableView
                          ? Icons.view_agenda_outlined
                          : Icons.table_rows_rounded,
                      onTap: () => setState(() => tableView = !tableView)),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(cardRadius.toDouble()),
                    gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [
                          if (style['headerStyle'] == 'solid')
                            tint.withValues(alpha: .26)
                          else if (style['headerStyle'] == 'subtle')
                            tint.withValues(alpha: .07)
                          else
                            tint.withValues(alpha: .24),
                          CatalogVisuals.color(style['secondaryColor'])
                                  ?.withValues(alpha: .12) ??
                              Theme.of(context).colorScheme.surfaceContainerLow,
                        ]),
                    border: Border.all(color: tint.withValues(alpha: .25))),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.account_tree_outlined,
                            color: tint, size: iconSize.toDouble()),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(
                                widget.module['description']?.toString() ?? '',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                        fontSize: (Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.fontSize ??
                                                16) *
                                            textScale))),
                      ]),
                      const SizedBox(height: 12),
                      const Text(
                          'مساحة إعداد ومراجعة محلية — ليست خدمة مؤسسية متصلة أو إجراءً خادمياً.'),
                      const SizedBox(height: 14),
                      HorizonFlow(spacing: 8, runSpacing: 8, children: [
                        HorizonInfoChip(
                            label: Text('السجلات ${current.length}')),
                        HorizonInfoChip(label: Text('قيد المراجعة $review')),
                        HorizonInfoChip(label: Text('مراجعة محلية $done')),
                        HorizonInfoChip(label: Text('الحقول ${fields.length}')),
                      ]),
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                          value: current.isEmpty ? 0 : done / current.length,
                          minHeight: 8,
                          color: tint),
                      const SizedBox(height: 14),
                      for (final entry
                          in EnterpriseWorkflow.counts(records).entries)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: Row(children: [
                              SizedBox(
                                  width: 156,
                                  child: Text(states[entry.key] ?? entry.key,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis)),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: ClipRRect(
                                      borderRadius: AcademyDesignMetrics.scaled(
                                          context, 9),
                                      child: LinearProgressIndicator(
                                          value: current.isEmpty
                                              ? 0
                                              : entry.value / current.length,
                                          minHeight: 9,
                                          color: tint))),
                              const SizedBox(width: 8),
                              SizedBox(
                                  width: 32,
                                  child: Text('${entry.value}',
                                      textAlign: TextAlign.end)),
                            ])),
                    ]),
              ),
              const SizedBox(height: 16),
              if (designError != null)
                HorizonNotice(
                    icon: Icons.error_outline,
                    title: designError!,
                    isError: true),
              if (error != null)
                HorizonNotice(
                    icon: Icons.error_outline, title: error!, isError: true),
              HorizonPanel(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    title: const Text('عقد النظام ومعايير القبول'),
                    initiallyExpanded: showContract,
                    onExpansionChanged: (value) =>
                        setState(() => showContract = value),
                    childrenPadding: const EdgeInsets.all(16),
                    children: [
                      Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                              'المتطلب المرجعي: ${widget.module['sourceRequirementId']}',
                              style: Theme.of(context).textTheme.labelMedium)),
                      const SizedBox(height: 8),
                      Text(
                          'العمليات المستهدفة: ${(widget.module['operations'] as List? ?? const []).join(' · ')}'),
                      const SizedBox(height: 8),
                      Text('سياسة الأمان: ${widget.module['policy'] ?? ''}'),
                      const SizedBox(height: 8),
                      Text(
                          'معيار القبول: ${widget.module['acceptance'] ?? ''}'),
                      const SizedBox(height: 8),
                      const Text(
                          'هذه العمليات المستهدفة ليست مفعّلة تلقائياً؛ المتاح الآن هو سجل محلي فقط.'),
                    ],
                  )),
              const SizedBox(height: 14),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      labelText: 'ابحث داخل سجلات ${widget.module['title']}'),
                  onChanged: (v) => setState(() => query = v)),
              const SizedBox(height: 8),
              Wrap(spacing: 7, runSpacing: 6, children: [
                for (final item in {'all': 'الكل', ...states}.entries)
                  ChoiceChip(
                      label: Text(item.value),
                      selected: status == item.key,
                      onSelected: (_) => setState(() => status = item.key)),
                FilterChip(
                    label: Text('الأرشيف (${records.length - current.length})'),
                    selected: archived,
                    onSelected: (value) => setState(() => archived = value)),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 6, children: [
                SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                          value: false,
                          icon: Icon(Icons.view_list_outlined),
                          label: Text('بطاقات')),
                      ButtonSegment(
                          value: true,
                          icon: Icon(Icons.table_rows_rounded),
                          label: Text('جدول')),
                    ],
                    selected: {
                      tableView
                    },
                    onSelectionChanged: (value) =>
                        setState(() => tableView = value.first)),
                OutlinedButton.icon(
                    onPressed: () => _exportTable(filtered),
                    icon: const Icon(Icons.table_view_outlined),
                    label: const Text('نسخ CSV')),
              ]),
              const SizedBox(height: 12),
            ]))),
        if (tableView && filtered.isNotEmpty)
          SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
              sliver: SliverToBoxAdapter(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    if (filtered.length > 150)
                      const Padding(
                          padding: EdgeInsets.all(10),
                          child: Text(
                              'يعرض الجدول أول 150 سجلًا؛ استخدم البحث والفلترة، أو صدّر CSV لكامل النتائج.')),
                    AcademyTableViewport(
                        minWidth: 720,
                        child: DataTable(
                          showCheckboxColumn: false,
                          columnSpacing: 22,
                          horizontalMargin: 18,
                          headingRowColor: WidgetStatePropertyAll(
                              tint.withValues(alpha: .14)),
                          headingTextStyle: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w900),
                          dataRowMinHeight: 54,
                          dataRowMaxHeight: 74,
                          columns: [
                            const DataColumn(label: Text('السجل')),
                            const DataColumn(label: Text('المراجعة')),
                            const DataColumn(label: Text('الحالة')),
                            for (final field in visibleFields.take(3))
                              DataColumn(
                                  label: Text(field['label']?.toString() ??
                                      field['key'].toString())),
                          ],
                          rows: [
                            for (final row in filtered.take(150))
                              DataRow(
                                  color: WidgetStatePropertyAll(
                                      tint.withValues(alpha: .035)),
                                  onSelectChanged: (_) {
                                    if (EnterpriseWorkflow.mayEdit(row)) {
                                      _edit(row);
                                    } else {
                                      _showActivity(row);
                                    }
                                  },
                                  cells: [
                                    DataCell(
                                        Text(row['title']?.toString() ?? '')),
                                    DataCell(Text('${row['revision'] ?? 1}')),
                                    DataCell(Text(
                                        states[row['status']] ?? 'غير معروفة')),
                                    for (final field in visibleFields.take(3))
                                      DataCell(Text(
                                          ((row['values']
                                                      as Map?)?[field['key']] ??
                                                  '')
                                              .toString(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis)),
                                  ])
                          ],
                        )),
                  ]))),
        if (filtered.isEmpty)
          SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                  child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.inbox_outlined, size: 54, color: tint),
                        const SizedBox(height: 12),
                        const Text(
                            'لا توجد سجلات مطابقة. أنشئ السجل الأول من زر الإضافة.'),
                      ]))))
        else if (!tableView)
          SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final item = filtered[index];
                  final currentState = states[item['status']] ?? 'مسودة محلية';
                  return HorizonMotionSurface(
                      accent: tint,
                      radius: cardRadius.toDouble(),
                      motion: widget.motion,
                      child: HorizonPanel(
                          padding: EdgeInsets.zero,
                          margin: const EdgeInsets.only(bottom: 9),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(cardRadius.toDouble()),
                              side: style['cardStyle'] == 'outlined'
                                  ? BorderSide(
                                      color: tint.withValues(alpha: .38))
                                  : BorderSide.none),
                          color: style['cardStyle'] == 'tinted'
                              ? tint.withValues(alpha: .065)
                              : null,
                          child: HorizonListRow(
                              leading: CircleAvatar(
                                  backgroundColor: tint.withValues(alpha: .11),
                                  child: Icon(Icons.assignment_outlined,
                                      color: tint)),
                              title: Text(item['title']?.toString() ?? ''),
                              subtitle: Text(
                                  '$currentState · المراجعة ${item['revision'] ?? 1}\n'
                                  '${item['updatedAt'] ?? ''}',
                                  maxLines: 2),
                              isThreeLine: true,
                              onTap:
                                  archived || !EnterpriseWorkflow.mayEdit(item)
                                      ? () => _showActivity(item)
                                      : () => _edit(item),
                              trailing: PopupMenuButton<String>(
                                constraints: const BoxConstraints(
                                    minWidth: 210,
                                    maxWidth: 350,
                                    maxHeight: 430),
                                position: PopupMenuPosition.under,
                                tooltip: 'إجراءات السجل',
                                onSelected: (action) {
                                  if (action == 'edit') _edit(item);
                                  if (action.startsWith('review:')) {
                                    _changeStatus(item, action.substring(7));
                                  }
                                  if (action == 'history') _showActivity(item);
                                  if (action == 'archive') _archive(item);
                                },
                                itemBuilder: (context) => [
                                  if (!archived &&
                                      EnterpriseWorkflow.mayEdit(item))
                                    AcademyPremiumMenu.action<String>(
                                        'edit',
                                        'تعديل السجل',
                                        Icons.edit_note_outlined),
                                  if (!archived)
                                    for (final next in EnterpriseWorkflow
                                            .next[item['status']?.toString()] ??
                                        const <String>[])
                                      AcademyPremiumMenu.action<String>(
                                          'review:$next',
                                          'نقل إلى: ${states[next] ?? next}',
                                          Icons.arrow_circle_left_outlined),
                                  AcademyPremiumMenu.action<String>('history',
                                      'تاريخ التعديلات', Icons.history_rounded),
                                  AcademyPremiumMenu.action<String>(
                                      'archive',
                                      archived
                                          ? 'استعادة السجل'
                                          : 'أرشفة السجل',
                                      Icons.archive_outlined),
                                ],
                              ))));
                },
                childCount: filtered.length,
              ))),
      ])),
    );
  }
}
