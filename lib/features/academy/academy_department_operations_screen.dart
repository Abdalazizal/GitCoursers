import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/academy_date_field.dart';
import 'package:flutter/services.dart';

import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/academy_department_operations.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Local planning workspace, separated from official results and cloud catalog.
class AcademyDepartmentOperationsScreen extends StatefulWidget {
  const AcademyDepartmentOperationsScreen(
      {super.key,
      required this.store,
      required this.departmentId,
      required this.canEdit});
  final LocalStore store;
  final String departmentId;
  final bool canEdit;

  @override
  State<AcademyDepartmentOperationsScreen> createState() =>
      _AcademyDepartmentOperationsScreenState();
}

class _AcademyDepartmentOperationsScreenState
    extends State<AcademyDepartmentOperationsScreen> {
  List<Map<String, dynamic>> nodes = [], records = [], revisions = [];
  String? rawNodes, rawRecords, rawRevisions, readError;
  bool saving = false;
  String typeFilter = 'all', search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      final n = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final rows = widget.store.readRecords(AcademyDepartmentOperations.key);
      final history =
          widget.store.readRecords(AcademyDepartmentOperations.revisionsKey);
      final nodeIssues = AcademyCurriculum.validateNodes(n);
      if (nodeIssues.isNotEmpty) throw FormatException(nodeIssues.first);
      if (!n.any((row) =>
          row['id'] == widget.departmentId && row['type'] == 'department')) {
        throw const FormatException('القسم المطلوب غير موجود');
      }
      final opsIssues = AcademyDepartmentOperations.validate(rows, n);
      if (opsIssues.isNotEmpty) throw FormatException(opsIssues.first);
      AcademyDepartmentOperations.validateRevisions(history);
      nodes = n;
      records = rows;
      revisions = history;
      rawNodes = widget.store.read(AcademyCurriculum.nodesKey);
      rawRecords = widget.store.read(AcademyDepartmentOperations.key);
      rawRevisions =
          widget.store.read(AcademyDepartmentOperations.revisionsKey);
      readError = null;
    } catch (e) {
      readError = 'تعذرت قراءة سجلات تشغيل القسم بأمان: ${describeError(e)}';
    }
  }

  void _notice(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<bool> _commit(List<Map<String, dynamic>> next, String reason) async {
    if (!widget.canEdit || saving || readError != null) return false;
    final issues = AcademyDepartmentOperations.validate(next, nodes);
    if (issues.isNotEmpty) {
      _notice(issues.first);
      return false;
    }
    setState(() => saving = true);
    try {
      final snapshot = AcademyDepartmentOperations.snapshot(
          records, reason, widget.departmentId);
      final history = [...revisions, snapshot];
      final limited = history.length > AcademyDepartmentOperations.maxRevisions
          ? history.sublist(
              history.length - AcademyDepartmentOperations.maxRevisions)
          : history;
      AcademyDepartmentOperations.validateRevisions(limited);
      await widget.store.writeRecordsBatch({
        AcademyDepartmentOperations.key: next,
        AcademyDepartmentOperations.revisionsKey: limited,
      }, expectedRaw: {
        AcademyCurriculum.nodesKey: rawNodes,
        AcademyDepartmentOperations.key: rawRecords,
        AcademyDepartmentOperations.revisionsKey: rawRevisions,
      });
      if (mounted) setState(_load);
      return true;
    } catch (e) {
      _notice(
          'رفض الحفظ أو ظهر تعارض. أعد تحميل البيانات: ${describeError(e)}');
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String _clock(Object? value) {
    final minute = value is int ? value : 0;
    final hour = (minute ~/ 60).toString().padLeft(2, '0');
    final rest = (minute % 60).toString().padLeft(2, '0');
    return '$hour:$rest';
  }

  int _minute(String value, {bool end = false}) {
    final input = value.trim();
    if (end && input == '24:00') return 1440;
    if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(input)) return -1;
    return int.parse(input.substring(0, 2)) * 60 +
        int.parse(input.substring(3, 5));
  }

  Future<void> _edit(String type, [Map<String, dynamic>? old]) async {
    if (!widget.canEdit || saving || readError != null) return;
    final department = nodes.firstWhere((r) => r['id'] == widget.departmentId);
    if (department['archived'] == true) {
      _notice('استعِد القسم من الأرشيف قبل تحرير التشغيل.');
      return;
    }
    final team = records
        .where((r) =>
            r['departmentId'] == widget.departmentId && r['type'] == 'staff')
        .toList();
    final rooms = records
        .where((r) =>
            r['departmentId'] == widget.departmentId && r['type'] == 'resource')
        .toList();
    final specs = nodes
        .where((r) =>
            r['type'] == 'discipline' &&
            r['departmentId'] == widget.departmentId)
        .toList();
    if (type == 'session' && (team.isEmpty || rooms.isEmpty || specs.isEmpty)) {
      _notice('لجدولة جلسة: أضف كادرًا وموردًا واربط تخصصًا بالقسم أولًا.');
      return;
    }
    final defaults = old ??
        AcademyDepartmentOperations.create(
            id: 'deptops_${DateTime.now().microsecondsSinceEpoch}',
            type: type,
            departmentId: widget.departmentId,
            title: 'سجل جديد');
    final controls = <String, TextEditingController>{};
    TextEditingController ctrl(String key, [String fallback = '']) =>
        controls.putIfAbsent(
            key,
            () => TextEditingController(
                text: defaults[key]?.toString() ?? fallback));
    final title = ctrl('title', '');
    if (old == null) title.clear();
    final notes = ctrl('notes');
    String status = defaults['status'].toString();
    String role = defaults['role']?.toString() ?? 'teacher';
    String kind = defaults['kind']?.toString() ?? 'classroom';
    String owner = defaults['ownerStaffId']?.toString() ?? '';
    String staff = defaults['staffId']?.toString() ?? '';
    String resource = defaults['resourceId']?.toString() ?? '';
    String specialization = defaults['specializationId']?.toString() ?? '';
    if (!team.any((r) => r['id'] == staff) && team.isNotEmpty) {
      staff = team.first['id'].toString();
    }
    if (!rooms.any((r) => r['id'] == resource) && rooms.isNotEmpty) {
      resource = rooms.first['id'].toString();
    }
    if (!specs.any((r) => r['id'] == specialization) && specs.isNotEmpty) {
      specialization = specs.first['id'].toString();
    }
    if (!team.any((r) => r['id'] == owner)) owner = '';
    String? error;
    Widget input(String key, String label,
            {bool numeric = false, int lines = 1}) =>
        AcademyDateField.isDateLabel(label)
            ? AcademyDateField(
                controller: ctrl(key),
                label: AcademyDateField.cleanLabel(label))
            : TextField(
                inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                controller: ctrl(key),
                keyboardType: numeric ? TextInputType.number : null,
                maxLines: lines,
                decoration: InputDecoration(labelText: label));
    Widget choose(String label, String current, List<String> values,
            void Function(String) onChange,
            {Map<String, String> names = const {}}) =>
        AcademyDropdownFormField<String>(
            initialValue: current,
            decoration: InputDecoration(labelText: label),
            isExpanded: true,
            items: [
              for (final value in values)
                DropdownMenuItem(
                    value: value, child: Text(names[value] ?? value))
            ],
            onChanged: (value) {
              if (value != null) onChange(value);
            });
    Widget reference(String label, String current,
            List<Map<String, dynamic>> options, void Function(String) change,
            {bool optional = false}) =>
        choose(
            label,
            current,
            [if (optional) '', ...options.map((e) => e['id'].toString())],
            change,
            names: {
              if (optional) '': 'غير معين',
              for (final option in options)
                option['id'].toString(): option['title'].toString()
            });
    try {
      final result = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => StatefulBuilder(
              builder: (ctx, update) => AlertDialog(
                    title: Text(
                        '${old == null ? 'إضافة' : 'تحرير'} ${AcademyDepartmentOperations.typeNames[type]}'),
                    content: SizedBox(
                        width: 630,
                        child: SingleChildScrollView(
                            child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            input('title', 'العنوان / الاسم *'),
                            choose(
                                'الحالة المحلية',
                                status,
                                AcademyDepartmentOperations.statuses[type]!,
                                (v) => update(() => status = v),
                                names: AcademyDepartmentOperations.statusNames),
                            if (type == 'staff') ...[
                              choose(
                                  'المسؤولية',
                                  role,
                                  AcademyDepartmentOperations.staffRoles,
                                  (v) => update(() => role = v),
                                  names: const {
                                    'head': 'رئيس قسم',
                                    'teacher': 'مدرس',
                                    'coordinator': 'منسق',
                                    'advisor': 'مرشد'
                                  }),
                              input('weeklyCapacityHours',
                                  'العبء الأسبوعي الأقصى بالساعات (0–60)',
                                  numeric: true),
                            ],
                            if (type == 'resource') ...[
                              choose(
                                  'نوع المورد',
                                  kind,
                                  AcademyDepartmentOperations.resourceKinds,
                                  (v) => update(() => kind = v),
                                  names: const {
                                    'classroom': 'قاعة',
                                    'lab': 'مختبر',
                                    'equipment': 'تجهيز',
                                    'online': 'منصة افتراضية'
                                  }),
                              input('quantity', 'إجمالي الوحدات',
                                  numeric: true),
                              input('availableUnits', 'الوحدات المتاحة',
                                  numeric: true),
                              input('capacityStudents', 'سعة الطلاب لكل جلسة',
                                  numeric: true),
                              input('location', 'الموقع / رمز القاعة'),
                            ],
                            if (type == 'plan') ...[
                              input('startDate', 'بداية الخطة YYYY-MM-DD'),
                              input('endDate', 'نهاية الخطة YYYY-MM-DD'),
                              input('plannedHours', 'إجمالي الساعات المخططة',
                                  numeric: true),
                              input('budgetAmount',
                                  'سقف الميزانية التقديري (عدد صحيح)',
                                  numeric: true),
                              input('currency',
                                  'رمز العملة بثلاثة أحرف (مثل YER / USD / EUR)'),
                              reference('مسؤول تنفيذ الخطة', owner, team,
                                  (v) => update(() => owner = v),
                                  optional: true),
                              input('deliverables',
                                  'مخرجات الخطة وأدلة التنفيذ المحلية',
                                  lines: 3),
                            ],
                            if (type == 'review') ...[
                              input('reviewedOn', 'تاريخ المراجعة YYYY-MM-DD'),
                              input('dueDate', 'آخر موعد للإجراء YYYY-MM-DD'),
                              input('score', 'درجة التدقيق الداخلي 0–100',
                                  numeric: true),
                              reference('مسؤول الإجراء التصحيحي', owner, team,
                                  (v) => update(() => owner = v),
                                  optional: true),
                              input('finding', 'ملاحظات التدقيق والفجوات',
                                  lines: 3),
                              input('correctiveAction',
                                  'الإجراء التصحيحي (إلزامي عند الإغلاق)',
                                  lines: 3),
                            ],
                            if (type == 'session') ...[
                              reference('التخصص', specialization, specs,
                                  (v) => update(() => specialization = v)),
                              reference('المدرس', staff, team,
                                  (v) => update(() => staff = v)),
                              reference('القاعة / المنصة', resource, rooms,
                                  (v) => update(() => resource = v)),
                              input('weekday', 'اليوم (1=الاثنين ... 7=الأحد)',
                                  numeric: true),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: ctrl('startClock',
                                      _clock(defaults['startMinute'])),
                                  decoration: const InputDecoration(
                                      labelText: 'بداية الجلسة HH:mm')),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: ctrl('endClock',
                                      _clock(defaults['endMinute'])),
                                  decoration: const InputDecoration(
                                      labelText: 'نهاية الجلسة HH:mm')),
                              input(
                                  'plannedStudents', 'عدد الطلاب المخطط للجلسة',
                                  numeric: true),
                            ],
                            input('notes', 'ملاحظات تشغيلية', lines: 2),
                            const Text(
                                'هذه خطة داخل الجهاز وليست موافقة مؤسسية أو حضورًا موثقًا.'),
                            if (error != null)
                              Text(error!,
                                  style: TextStyle(
                                      color: Theme.of(ctx).colorScheme.error)),
                          ],
                        ))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            final now =
                                DateTime.now().toUtc().toIso8601String();
                            final candidate = <String, dynamic>{
                              ...defaults,
                              'title': title.text.trim(),
                              'notes': notes.text.trim(),
                              'status': status,
                              'updatedAt': now,
                              if (type == 'staff') ...{
                                'role': role,
                                'weeklyCapacityHours': int.tryParse(
                                        ctrl('weeklyCapacityHours').text) ??
                                    -1
                              },
                              if (type == 'resource') ...{
                                'kind': kind,
                                'quantity':
                                    int.tryParse(ctrl('quantity').text) ?? -1,
                                'availableUnits':
                                    int.tryParse(ctrl('availableUnits').text) ??
                                        -1,
                                'capacityStudents': int.tryParse(
                                        ctrl('capacityStudents').text) ??
                                    -1,
                                'location': ctrl('location').text.trim()
                              },
                              if (type == 'plan') ...{
                                'startDate': ctrl('startDate').text.trim(),
                                'endDate': ctrl('endDate').text.trim(),
                                'plannedHours':
                                    int.tryParse(ctrl('plannedHours').text) ??
                                        -1,
                                'budgetAmount':
                                    int.tryParse(ctrl('budgetAmount').text) ??
                                        -1,
                                'currency':
                                    ctrl('currency').text.trim().toUpperCase(),
                                'ownerStaffId': owner.isEmpty ? null : owner,
                                'deliverables': ctrl('deliverables').text.trim()
                              },
                              if (type == 'review') ...{
                                'reviewedOn': ctrl('reviewedOn').text.trim(),
                                'dueDate': ctrl('dueDate').text.trim(),
                                'score': int.tryParse(ctrl('score').text) ?? -1,
                                'ownerStaffId': owner.isEmpty ? null : owner,
                                'finding': ctrl('finding').text.trim(),
                                'correctiveAction':
                                    ctrl('correctiveAction').text.trim()
                              },
                              if (type == 'session') ...{
                                'weekday':
                                    int.tryParse(ctrl('weekday').text) ?? -1,
                                'startMinute': _minute(ctrl('startClock').text),
                                'endMinute':
                                    _minute(ctrl('endClock').text, end: true),
                                'plannedStudents': int.tryParse(
                                        ctrl('plannedStudents').text) ??
                                    -1,
                                'staffId': staff,
                                'resourceId': resource,
                                'specializationId': specialization
                              },
                            };
                            final updated = [
                              for (final record in records)
                                if (record['id'] == candidate['id'])
                                  candidate
                                else
                                  record,
                              if (old == null) candidate
                            ];
                            final issues = AcademyDepartmentOperations.validate(
                                updated, nodes);
                            if (issues.isNotEmpty) {
                              update(() => error = issues.first);
                              return;
                            }
                            Navigator.pop(ctx, candidate);
                          },
                          child: const Text('فحص وحفظ السجل')),
                    ],
                  )));
      if (result != null && mounted) {
        final updated = [
          for (final record in records)
            if (record['id'] == result['id']) result else record,
          if (old == null) result
        ];
        if (await _commit(updated,
            '${old == null ? 'إنشاء' : 'تحرير'} ${result['type']}: ${result['id']}')) {
          _notice('حُفظت العملية وسجل الاستعادة محليًا.');
        }
      }
    } finally {
      for (final controller in controls.values) {
        controller.dispose();
      }
    }
  }

  Future<void> _restore() async {
    if (!widget.canEdit || saving || readError != null) return;
    final history = revisions
        .where((r) => r['departmentId'] == widget.departmentId)
        .toList()
        .reversed
        .toList();
    if (history.isEmpty) {
      _notice('لا توجد مراجعات سابقة لهذا القسم.');
      return;
    }
    final choice = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('استعادة نسخة تشغيل قسم'),
                content: SizedBox(
                    width: 520,
                    height: 320,
                    child: ListView(children: [
                      for (final entry in history)
                        ListTile(
                            title: Text(entry['reason']?.toString() ?? ''),
                            subtitle: Text(entry['at']?.toString() ?? ''),
                            onTap: () => Navigator.pop(ctx, entry)),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء'))
                ]));
    if (choice == null || !mounted) return;
    final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد الاستعادة'),
                content: const Text(
                    'ستُستعاد سجلات هذا القسم فقط. تبقى الأقسام الأخرى دون تغيير؛ ويُحفظ الوضع الحالي كنسخة قابلة للرجوع.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('استعادة بعد الفحص'))
                ]));
    if (approved != true || !mounted) return;
    try {
      final restored =
          AcademyDepartmentOperations.restoreDepartment(choice, records, nodes);
      if (await _commit(restored, 'استعادة تشغيل القسم إلى ${choice['id']}')) {
        _notice('استُعيدت نسخة القسم دون تعديل أقسام أخرى.');
      }
    } catch (e) {
      _notice('رفضت الاستعادة حفاظًا على التبعيات: ${describeError(e)}');
    }
  }

  Future<void> _delete(Map<String, dynamic> record) async {
    if (!widget.canEdit || saving || readError != null) return;
    final proposed = records.where((r) => r['id'] != record['id']).toList();
    final issues = AcademyDepartmentOperations.validate(proposed, nodes);
    if (issues.isNotEmpty) {
      _notice('لا يمكن حذف سجل يعتمد عليه سجل آخر: ${issues.first}');
      return;
    }
    final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('حذف سجل تشغيل محلي'),
              content: Text(
                  'حذف «${record['title']}» من القسم؟ تُحفظ نسخة سابقة قابلة للاستعادة. لا يؤثر ذلك في النتائج الرسمية.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('حذف مع حفظ نسخة')),
              ],
            ));
    if (approved != true || !mounted) return;
    if (await _commit(proposed, 'حذف ${record['type']}: ${record['id']}')) {
      _notice('حُذف السجل المحلي؛ يمكن الرجوع إلى سجل الاستعادة.');
    }
  }

  String _displayValue(MapEntry<String, dynamic> entry) {
    if (entry.key == 'startMinute' || entry.key == 'endMinute') {
      return _clock(entry.value);
    }
    if (entry.key == 'status') {
      return AcademyDepartmentOperations.statusNames[entry.value] ??
          '${entry.value}';
    }
    if (entry.key == 'type') {
      return AcademyDepartmentOperations.typeNames[entry.value] ??
          '${entry.value}';
    }
    return entry.value?.toString() ?? '—';
  }

  Future<void> _details(Map<String, dynamic> row) async {
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(row['title']?.toString() ?? 'سجل تشغيل'),
                content: SizedBox(
                    width: 540,
                    child: SingleChildScrollView(
                        child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final entry in row.entries)
                          if (!const ['createdAt', 'updatedAt']
                              .contains(entry.key))
                            Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                    '${AcademyDepartmentOperations.fieldNames[entry.key] ?? entry.key}: ${_displayValue(entry)}')),
                        const Text(
                            'بيانات تشغيل وتخطيط محلية فقط وليست دليل تقييم أو إنجاز رسمي.'),
                      ],
                    ))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final dept = nodes.where((r) => r['id'] == widget.departmentId).firstOrNull;
    final report = AcademyDepartmentOperations.summary(
        records, nodes, widget.departmentId);
    final rows = records
        .where((r) =>
            r['departmentId'] == widget.departmentId &&
            (typeFilter == 'all' || r['type'] == typeFilter) &&
            (search.isEmpty ||
                '${r['title']} ${r['notes']} ${r['status']}'
                    .toLowerCase()
                    .contains(search.toLowerCase())))
        .toList();
    final locked = saving ||
        readError != null ||
        !widget.canEdit ||
        dept?['archived'] == true;
    return Scaffold(
        appBar: AcademyAppBar(
            title: Text('تشغيل قسم: ${dept?['title'] ?? widget.departmentId}'),
            actions: [
              IconButton(
                  tooltip: 'إعادة تحميل',
                  onPressed: saving ? null : () => setState(_load),
                  icon: const Icon(Icons.refresh))
            ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
              'مركز تشغيل الأقسام: الكادر • الموارد • الخطط • الجودة • الجداول',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const Text(
              'كل القيم تخطيطية ومحلية على الجهاز؛ لا تُنشئ نتائج طلاب رسمية أو موافقة مدير مؤسسية. تجنب إدخال بيانات شخصية حساسة.'),
          if (readError != null)
            Text(readError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          HorizonFlow(spacing: 8, runSpacing: 8, children: [
            HorizonInfoChip(
                label: Text(
                    'الكادر النشط ${report['activeStaff']}/${report['staff']}')),
            HorizonInfoChip(
                label: Text(
                    'الموارد المتاحة ${report['availableResources']}/${report['resources']}')),
            HorizonInfoChip(
                label: Text(
                    'الخطط المكتملة ${report['completedPlans']}/${report['plans']}')),
            HorizonInfoChip(
                label: Text('خطط متأخرة ${report['overduePlans']}')),
            HorizonInfoChip(
                label: Text('مراجعات مفتوحة ${report['openReviews']}')),
            HorizonInfoChip(
                label: Text('مراجعات متأخرة ${report['overdueReviews']}')),
            HorizonInfoChip(label: Text('الجلسات ${report['sessions']}')),
            HorizonInfoChip(
                label: Text(
                    'مقاعد الجلسات المخططة ${report['plannedStudentSeats']}')),
            HorizonInfoChip(
                label: Text(
                    'ساعات أسبوعية مخططة ${(report['weeklyScheduledMinutes'] as int) ~/ 60}')),
            for (final entry
                in (report['plannedBudgetByCurrency'] as Map<String, int>)
                    .entries)
              HorizonInfoChip(
                  label: Text('ميزانية تقديرية ${entry.value} ${entry.key}')),
          ]),
          _StaffWorkloadPanel(
              rows: AcademyDepartmentOperations.staffWorkload(
                  records, widget.departmentId)),
          HorizonFlow(spacing: 8, runSpacing: 8, children: [
            if (widget.canEdit &&
                dept?['archived'] != true &&
                readError == null)
              for (final type in AcademyDepartmentOperations.types)
                OutlinedButton.icon(
                    onPressed: locked ? null : () => _edit(type),
                    icon: const Icon(Icons.add_circle_outline),
                    label: Text(
                        'إضافة ${AcademyDepartmentOperations.typeNames[type]}')),
            OutlinedButton.icon(
                onPressed: locked ? null : _restore,
                icon: const Icon(Icons.history),
                label: const Text('استعادة نسخة تشغيل')),
            OutlinedButton.icon(
                onPressed: readError != null
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(
                            text: AcademyDepartmentOperations.csvReport(
                                records, widget.departmentId)));
                        _notice(
                            'نُسخ تقرير التشغيل CSV محليًا؛ احفظه في مكان آمن.');
                      },
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('تقرير CSV')),
            OutlinedButton.icon(
                onPressed: readError != null
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(
                            text: AcademyDepartmentOperations.jsonReport(
                                records, nodes, widget.departmentId)));
                        _notice(
                            'نُسخ تقرير التشغيل JSON محليًا؛ احفظه في مكان آمن.');
                      },
                icon: const Icon(Icons.data_object),
                label: const Text('تقرير JSON')),
          ]),
          Text(
              'سجل إصدارات التشغيل: ${revisions.where((r) => r['departmentId'] == widget.departmentId).length} (حتى ${AcademyDepartmentOperations.maxRevisions} نسخة إجمالية لجميع الأقسام)'),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              onChanged: (v) => setState(() => search = v),
              decoration: const InputDecoration(
                  labelText: 'بحث في أسماء السجلات والملاحظات والحالة',
                  prefixIcon: Icon(Icons.search))),
          Wrap(spacing: 8, children: [
            ChoiceChip(
                label: const Text('الكل'),
                selected: typeFilter == 'all',
                onSelected: (_) => setState(() => typeFilter = 'all')),
            for (final type in AcademyDepartmentOperations.types)
              ChoiceChip(
                  label: Text(AcademyDepartmentOperations.typeNames[type]!),
                  selected: typeFilter == type,
                  onSelected: (_) => setState(() => typeFilter = type)),
          ]),
          if (rows.isEmpty)
            const ListTile(
                title: HorizonInlineEmpty('لا توجد سجلات تشغيل مطابقة بعد.')),
          for (final row in rows)
            Card(
                child: ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: Text(row['title']?.toString() ?? ''),
              subtitle: Text(
                  '${AcademyDepartmentOperations.typeNames[row['type']] ?? row['type']} • ${AcademyDepartmentOperations.statusNames[row['status']] ?? row['status']}\n${row['notes'] ?? ''}'),
              isThreeLine: true,
              onTap: () => _details(row),
              trailing: locked
                  ? null
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          tooltip: 'تحرير السجل',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _edit(row['type'].toString(), row)),
                      IconButton(
                          tooltip: 'حذف بعد فحص الارتباطات',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(row)),
                    ]),
            )),
        ]));
  }
}

/// Weekly planned load per staff member against their capacity.
class _StaffWorkloadPanel extends StatelessWidget {
  const _StaffWorkloadPanel({required this.rows});
  final List<Map<String, dynamic>> rows;

  static String _hours(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    return m == 0 ? '$h س' : '$h س $m د';
  }

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('عبء الكادر الأسبوعي',
            style: Theme.of(context).textTheme.titleMedium),
        const Text(
            'ساعات الجلسات المجدولة غير الملغاة مقابل الحد الأسبوعي لكل عضو.'),
        for (final r in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
                r['overCapacity'] == true
                    ? Icons.warning_amber_rounded
                    : Icons.person_outline,
                color: r['overCapacity'] == true ? scheme.error : null),
            title: Text('${r['title']}'),
            subtitle:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([
                _hours(r['plannedMinutes'] as int),
                if (r['capacityMinutes'] != null)
                  'من ${_hours(r['capacityMinutes'] as int)}',
                '${r['sessions']} جلسة',
                if ((r['weekdays'] as List).isNotEmpty)
                  (r['weekdays'] as List)
                      .map((d) => AcademyDepartmentOperations.weekdayNames[d])
                      .join('، '),
              ].join(' • ')),
              if (r['utilization'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Semantics(
                    label: 'نسبة العبء ${r['utilization']}٪',
                    child: LinearProgressIndicator(
                        value:
                            ((r['utilization'] as int) / 100).clamp(0.0, 1.0),
                        color: r['overCapacity'] == true ? scheme.error : null),
                  ),
                ),
            ]),
            trailing:
                Text(r['utilization'] == null ? '—' : '${r['utilization']}٪'),
          ),
      ]),
    );
  }
}
