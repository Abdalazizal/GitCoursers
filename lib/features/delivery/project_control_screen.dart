import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_premium_menu.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/academy_date_field.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/storage/local_store.dart';
import '../../core/delivery/project_board.dart';
import '../../core/delivery/acceptance_record.dart';
import 'enterprise_plan_screen.dart';
import 'official_system_order_screen.dart';
import '../../app/widgets/academy_select_field.dart';

import '../../core/errors/academy_error_text.dart';

class ProjectControlScreen extends StatefulWidget {
  const ProjectControlScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<ProjectControlScreen> createState() => _ProjectControlScreenState();
}

class _ProjectControlScreenState extends State<ProjectControlScreen> {
  Map<String, dynamic>? scope, state;
  List<Map<String, dynamic>> history = [];
  String? raw, historyRaw, error;
  String query = '', status = 'الكل', origin = 'الكل';
  int phase = 0;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> get rows =>
      state == null ? [] : ProjectBoard.records(state!);
  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> _load() async {
    try {
      final loaded = Map<String, dynamic>.from(jsonDecode(
          await rootBundle.loadString('assets/data/project_scope.json')));
      final data = widget.store.readRecords(ProjectBoard.key);
      if (data.length > 1) {
        throw const FormatException('عدد سجلات الجذر غير صالح');
      }
      final current = data.isEmpty ? ProjectBoard.seed(loaded) : data.single;
      final issues = ProjectBoard.validate(current, loaded);
      if (issues.isNotEmpty) throw FormatException(issues.join('؛ '));
      final versions = widget.store.readRecords(ProjectBoard.historyKey);
      if (!mounted) return;
      setState(() {
        scope = loaded;
        state = current;
        history = versions;
        raw = widget.store.read(ProjectBoard.key);
        historyRaw = widget.store.read(ProjectBoard.historyKey);
        error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() =>
            error = 'تعذر فتح اللوحة دون تغيير بياناتك: ${describeError(e)}');
      }
    }
  }

  Future<void> _save(Map<String, dynamic> next, String reason) async {
    if (busy) return;
    final issues = ProjectBoard.validate(next, scope!);
    if (issues.isNotEmpty) {
      message(issues.join('؛ '));
      return;
    }
    setState(() => busy = true);
    try {
      final versions = [
        ...history,
        {
          'id': DateTime.now().microsecondsSinceEpoch.toString(),
          'at': DateTime.now().toUtc().toIso8601String(),
          'reason': reason,
          'previous': ProjectBoard.copy(state!)
        }
      ];
      await widget.store.writeRecordsBatch({
        ProjectBoard.key: [next],
        ProjectBoard.historyKey: versions
      }, expectedRaw: {
        ProjectBoard.key: raw,
        ProjectBoard.historyKey: historyRaw
      });
      await _load();
      message('حُفظ التغيير ونسخته السابقة');
    } catch (e) {
      message('لم يُعتمد التغيير: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _edit(String kind, {Map<String, dynamic>? existing}) async {
    final row = existing == null
        ? <String, dynamic>{
            'id': 'record:${DateTime.now().microsecondsSinceEpoch}',
            'kind': kind,
            'phase': phase == 0 ? 1 : phase,
            'origin': 'متطلب أصلي',
            'status': 'قيد التنفيذ',
            'priority': 'متوسطة',
            'dependencies': <String>[],
            'result': 'لم يُنفذ'
          }
        : ProjectBoard.copy(existing);
    final labels = <String, String>{
      'title': 'العنوان',
      'requirementId': 'معرّف المتطلب المرتبط (اختياري)',
      'owner': 'المسؤول',
      'details': 'العمل والتفاصيل / سبب القرار',
      'benefit': 'المنفعة المتوقعة',
      'risk': 'المخاطر والآثار السلبية وخطة المعالجة',
      'next': 'الخطوة التالية / خطة الأسبوع المقبل',
      'start': 'تاريخ البداية YYYY-MM-DD',
      'due': 'تاريخ الاستحقاق YYYY-MM-DD',
      'dependencies': 'معرّفات التبعيات، مفصولة بفواصل',
      'files': 'الملفات المرتبطة بالتعديل',
      'evidence': 'مرجع الدليل',
      'command': 'أمر الفحص ونتيجته التفصيلية',
      'environment': 'بيئة الاختبار وإصدارها',
      'reviewer': 'المراجع',
      'verifiedOn': 'تاريخ التحقق YYYY-MM-DD'
    };
    final controls = {
      for (final k in labels.keys)
        k: TextEditingController(
            text: k == 'dependencies'
                ? (row[k] as List).join(', ')
                : row[k]?.toString() ?? '')
    };
    if (kind == 'مراجعة أسبوعية' && existing == null) {
      controls['title']!.text =
          'مراجعة أسبوع ${DateTime.now().toIso8601String().substring(0, 10)}';
      controls['details']!.text =
          'لقطة وقت إنشاء المراجعة: ${rows.where((r) => r['kind'] == 'مهمة' && r['status'] == 'مكتمل').length} مهمة مكتملة، ${rows.where((r) => r['status'] == 'متوقف').length} متوقف، ${rows.where((r) => r['status'] == 'يحتاج قرارًا').length} يحتاج قرارًا.\nما تم:\nما تبقى:\nالعوائق والقرارات المطلوبة:';
    }
    final saved = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                    title:
                        Text('$kind · ${existing == null ? 'إضافة' : 'تحديث'}'),
                    content: SizedBox(
                        width: 720,
                        child: SingleChildScrollView(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                              SelectableText('المعرف: ${row['id']}'),
                              for (final entry in <String, List<dynamic>>{
                                'phase': List.generate(10, (i) => i + 1),
                                'origin': ['متطلب أصلي', 'اقتراح هندسي'],
                                'status': AcceptanceRecord.statuses,
                                'priority': ProjectBoard.priorities,
                                'result': ['لم يُنفذ', 'ناجح', 'فاشل']
                              }.entries)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: AcademySelectField<dynamic>(
                                    label: const {
                                      'phase': 'المرحلة',
                                      'origin': 'المصدر',
                                      'status': 'الحالة',
                                      'priority': 'الأولوية',
                                      'result': 'حكم الاختبار',
                                    }[entry.key]!,
                                    value: row[entry.key],
                                    options: {
                                      for (final value in entry.value)
                                        value: value.toString()
                                    },
                                    onChanged: (value) {
                                      if (value != null) {
                                        refresh(() => row[entry.key] = value);
                                      }
                                    },
                                  ),
                                ),
                              for (final entry in labels.entries)
                                Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: AcademyDateField.isDateLabel(
                                            entry.value)
                                        ? AcademyDateField(
                                            controller: controls[entry.key]!,
                                            label: AcademyDateField.cleanLabel(
                                                entry.value))
                                        : TextField(
                                            inputFormatters: [
                                                LengthLimitingTextInputFormatter(
                                                    TextLimits.long)
                                              ],
                                            controller: controls[entry.key],
                                            minLines: 1,
                                            maxLines: [
                                              'details',
                                              'risk',
                                              'next',
                                              'command'
                                            ].contains(entry.key)
                                                ? 5
                                                : 2,
                                            decoration: InputDecoration(
                                                labelText: entry.value,
                                                border:
                                                    const OutlineInputBorder()))),
                              const Text(
                                  'المكتمل يتطلب دليلاً وفحصاً ناجحاً ومراجعاً وتاريخ تحقق، مع اكتمال التبعيات. الحفظ محلي ولا يرسل رسائل.')
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            for (final k in labels.keys) {
                              row[k] = k == 'dependencies'
                                  ? controls[k]!
                                      .text
                                      .split(RegExp('[,،]'))
                                      .map((s) => s.trim())
                                      .where((s) => s.isNotEmpty)
                                      .toSet()
                                      .toList()
                                  : controls[k]!.text.trim();
                            }
                            row['updatedAt'] =
                                DateTime.now().toUtc().toIso8601String();
                            final candidate = ProjectBoard.copy(state!);
                            candidate['records'] = [
                              ...rows.where((r) => r['id'] != row['id']),
                              row
                            ];
                            final issues =
                                ProjectBoard.validate(candidate, scope!);
                            if (issues.isNotEmpty) {
                              horizonShowDialog<void>(
                                  context: ctx,
                                  builder: (c) => AlertDialog(
                                          title: const Text(
                                              'يلزم التصحيح قبل الحفظ'),
                                          content: Text(issues.join('\n')),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(c),
                                                child:
                                                    const Text('رجوع للتصحيح'))
                                          ]));
                              return;
                            }
                            Navigator.pop(ctx, candidate);
                          },
                          child: const Text('حفظ موثق'))
                    ])));
    for (final c in controls.values) {
      c.dispose();
    }
    if (saved != null) await _save(saved, '$kind: ${row['title']}');
  }

  Future<void> _export() async {
    try {
      await FilePicker.platform.saveFile(
          fileName: 'smart_horizons_project_control.json',
          type: FileType.custom,
          allowedExtensions: ['json'],
          bytes: Uint8List.fromList(utf8.encode(jsonEncode({
            'format': 'smart-horizons-project-control',
            'version': 1,
            'state': state,
            'history': history,
            'source': scope!['source']
          }))));
    } catch (e) {
      message('تعذر التصدير: ${describeError(e)}');
    }
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['json'], withData: true);
      if (picked == null) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null || bytes.length > 15 * 1024 * 1024) {
        throw const FormatException('الحد 15MB');
      }
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map ||
          data['format'] != 'smart-horizons-project-control' ||
          data['version'] != 1 ||
          data['state'] is! Map) {
        throw const FormatException('نسخة غير متوافقة');
      }
      final next = Map<String, dynamic>.from(data['state']);
      final issues = ProjectBoard.validate(next, scope!);
      if (issues.isNotEmpty) throw FormatException(issues.join('؛ '));
      if (!mounted) return;
      final yes = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('معاينة الاستعادة'),
                  content: Text(
                      'سيتم تطبيق ${ProjectBoard.records(next).length} سجلاً من المرجع نفسه. تحفظ الحالة الحالية في سجل النسخ قبل التغيير. سجل النسخ الداخلي الحالي يبقى محفوظاً؛ سجل النسخة المستوردة لا يُدمج تلقائياً.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('استعادة'))
                  ]));
      if (yes == true) await _save(next, 'استعادة ملف خارجي مطابق للمرجع');
    } catch (e) {
      message('رفض الاستيراد دون تغيير البيانات: ${describeError(e)}');
    }
  }

  Future<void> _showVersions() async {
    final selected = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) =>
            AlertDialog(
                title: const Text('سجل التغييرات والنسخ'),
                content: SizedBox(
                    width: 680,
                    height: 430,
                    child: history.isEmpty
                        ? const Center(child: Text('لم تحفظ تغييرات بعد'))
                        : HorizonListView.children(
                            children: history.reversed
                                .map((h) => HorizonListRow(
                                    title: Text(h['reason'].toString()),
                                    subtitle: Text(h['at'].toString()),
                                    trailing: TextButton(
                                        child: const Text('استعادة السابقة'),
                                        onPressed: () =>
                                            Navigator.pop(ctx, h))))
                                .toList())),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
    if (selected != null) {
      await _save(Map<String, dynamic>.from(selected['previous'] as Map),
          'تراجع عن: ${selected['reason']}');
    }
  }

  Widget _recordList(String kind) {
    final filtered = rows
        .where((r) =>
            r['kind'] == kind &&
            (phase == 0 || r['phase'] == phase) &&
            (status == 'الكل' || r['status'] == status) &&
            (origin == 'الكل' || r['origin'] == origin) &&
            jsonEncode(r).contains(query))
        .toList();
    filtered.sort((a, b) {
      final p = ProjectBoard.priorities
          .indexOf(a['priority'])
          .compareTo(ProjectBoard.priorities.indexOf(b['priority']));
      return p != 0
          ? p
          : (a['due']?.toString().isNotEmpty == true ? a['due'] : '9999')
              .compareTo(
                  b['due']?.toString().isNotEmpty == true ? b['due'] : '9999');
    });
    return Column(children: [
      Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
              onPressed: busy ? null : () => _edit(kind),
              icon: const Icon(Icons.add),
              label: Text('إضافة $kind · ${filtered.length} نتيجة'))),
      Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: HorizonInlineEmpty('لا توجد سجلات تطابق المرشحات'))
              : HorizonListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (ctx, i) {
                    final r = filtered[i];
                    return HorizonPanel(
                        padding: EdgeInsets.zero,
                        child: HorizonListRow(
                            isThreeLine: true,
                            title: Text(r['title']),
                            subtitle: Text(
                                'المرحلة ${r['phase']} · ${r['priority']} · ${r['status']}\n${r['due'] ?? 'دون موعد'} · ${r['requirementId'] ?? r['id']}'),
                            trailing: const Icon(Icons.edit_outlined),
                            onTap:
                                busy ? null : () => _edit(kind, existing: r)));
                  }))
    ]);
  }

  Widget _phases() {
    return HorizonListView.children(children: [
      const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
              'المراحل من التوصيف المعتمد. إنجاز مهمة لا يُعد اعتماداً نهائياً للمرحلة. المرحلتان 05 و10 تشملان خدمات ومعايير عابرة لكل الوحدات.')),
      for (final p in scope!['phases'] as List)
        HorizonPanel(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
                title: Text(
                    '${p['id'].toString().padLeft(2, '0')} · ${p['title']}'),
                subtitle: Text(
                    '${rows.where((r) => r['kind'] == 'مهمة' && r['phase'] == p['id'] && r['status'] == 'مكتمل').length} / ${rows.where((r) => r['kind'] == 'مهمة' && r['phase'] == p['id']).length} مهمة مكتملة · المرحلة غير معتمدة'),
                children: [
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: SelectableText(p['description'])),
                  for (final r in (scope!['requirements'] as List)
                      .where((r) => r['phase'] == p['id']))
                    ExpansionTile(
                        title: Text(r['title']),
                        subtitle:
                            Text('${r['id']} · سطر المصدر ${r['sourceLine']}'),
                        children: [
                          Padding(
                              padding: const EdgeInsets.all(16),
                              child: SelectableText(r['description'])),
                          TextButton(
                              onPressed: busy
                                  ? null
                                  : () {
                                      final existing = rows
                                          .where((x) =>
                                              x['id'] == 'task:${r['id']}')
                                          .firstOrNull;
                                      _edit('مهمة', existing: existing);
                                    },
                              child: const Text('فتح مهمة التنفيذ'))
                        ])
                ]))
    ]);
  }

  Widget _timeline() {
    final dated = rows
        .where((r) =>
            (r['due']?.toString().isNotEmpty ?? false) &&
            (phase == 0 || r['phase'] == phase))
        .toList();
    dated.sort((a, b) => (a['due'] as String).compareTo(b['due'] as String));
    if (dated.isEmpty) {
      return const Center(
          child:
              Text('لا مواعيد مسجلة. حدد البداية والاستحقاق في مهمة أو قرار.'));
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return HorizonListView.children(
        children: dated
            .map((r) => HorizonPanel(
                padding: EdgeInsets.zero,
                child: HorizonListRow(
                    leading: Icon(r['status'] != 'مكتمل' &&
                            (r['due'] as String).compareTo(today) < 0
                        ? Icons.warning_amber
                        : Icons.event),
                    title: Text(r['title']),
                    subtitle: Text(
                        '${r['start'] ?? 'بداية غير محددة'} ← ${r['due']} · ${r['status']}'),
                    onTap: busy ? null : () => _edit(r['kind'], existing: r))))
            .toList());
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
        length: 7,
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('قيادة تنفيذ الأكاديمية'),
                actions: [
                  IconButton(
                      tooltip: 'تحديث البيانات',
                      onPressed: busy
                          ? null
                          : () async {
                              await _load();
                              if (!mounted) return;
                              if (error == null) {
                                message(
                                    'تم تحديث سجلات القيادة من التخزين المحلي');
                              } else {
                                message(
                                    'تعذر تحديث البيانات؛ السجلات الأصلية لم تُحذف');
                              }
                            },
                      icon: const Icon(Icons.refresh)),
                  PopupMenuButton<String>(
                      constraints: const BoxConstraints(
                          minWidth: 210, maxWidth: 350, maxHeight: 430),
                      position: PopupMenuPosition.under,
                      enabled: state != null && !busy,
                      onSelected: (v) async {
                        switch (v) {
                          case 'export':
                            await _export();
                            break;
                          case 'import':
                            await _import();
                            break;
                          case 'versions':
                            await _showVersions();
                            break;
                          case 'systemOrder':
                            await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const OfficialSystemOrderScreen()));
                            break;
                          case 'legacy':
                            if (mounted) {
                              await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => EnterprisePlanScreen(
                                          store: widget.store)));
                            }
                            break;
                        }
                      },
                      tooltip: 'إجراءات النسخ والنسخ الاحتياطي',
                      itemBuilder: (_) => [
                            AcademyPremiumMenu.action<String>(
                                'export',
                                'تصدير نسخة احتياطية',
                                Icons.ios_share_outlined),
                            AcademyPremiumMenu.action<String>(
                                'import',
                                'معاينة واستعادة نسخة',
                                Icons.settings_backup_restore_rounded),
                            const PopupMenuDivider(),
                            AcademyPremiumMenu.action<String>(
                                'systemOrder',
                                'ترتيب أنظمة الأكاديمية',
                                Icons.account_tree_outlined),
                            AcademyPremiumMenu.action<String>(
                                'versions',
                                'سجل التغييرات والاستعادة',
                                Icons.history_rounded),
                            AcademyPremiumMenu.action<String>(
                                'legacy',
                                'سجل الأدلة والمقترحات السابق',
                                Icons.fact_check_outlined),
                          ])
                ],
                bottom: const TabBar(isScrollable: true, tabs: [
                  Tab(text: 'المراحل والتوصيف'),
                  Tab(text: 'المهام'),
                  Tab(text: 'المخاطر'),
                  Tab(text: 'القرارات'),
                  Tab(text: 'المراجعة الأسبوعية'),
                  Tab(text: 'الملاحظات'),
                  Tab(text: 'الخط الزمني')
                ])),
            body: error != null
                ? Center(
                    child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.error_outline_rounded,
                            size: 44,
                            color: Theme.of(context).colorScheme.error),
                        const SizedBox(height: 12),
                        SelectableText(error!, textAlign: TextAlign.center),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: busy ? null : _load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('إعادة قراءة البيانات'),
                        ),
                      ]),
                    ),
                  ))
                : state == null
                    ? const Center(child: CircularProgressIndicator())
                    : Column(children: [
                        if (busy) const LinearProgressIndicator(),
                        Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text('المرجع المعتمد · 10 مراحل · 134 وحدة',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium),
                                  const Text(
                                      'السجلات محلية على هذا الجهاز. الحالات الابتدائية تحتاج مطابقة وأدلة؛ لا تمثل حكماً بأن الكود غير موجود.'),
                                  Wrap(spacing: 12, runSpacing: 4, children: [
                                    SizedBox(
                                        width: 220,
                                        child: TextField(
                                            inputFormatters: [
                                              LengthLimitingTextInputFormatter(
                                                  TextLimits.short)
                                            ],
                                            decoration: const InputDecoration(
                                                labelText:
                                                    'بحث في سجلات العمل'),
                                            onChanged: (v) =>
                                                setState(() => query = v))),
                                    SizedBox(
                                      width: 190,
                                      child: AcademySelectField<int>(
                                        label: 'المرحلة',
                                        icon: Icons.layers_outlined,
                                        value: phase,
                                        options: {
                                          0: 'كل المراحل',
                                          for (var i = 1; i <= 10; i++)
                                            i: 'المرحلة $i'
                                        },
                                        onChanged: (value) {
                                          if (value != null) {
                                            setState(() => phase = value);
                                          }
                                        },
                                      ),
                                    ),
                                    SizedBox(
                                      width: 190,
                                      child: AcademySelectField<String>(
                                        label: 'الحالة',
                                        icon: Icons.fact_check_outlined,
                                        value: status,
                                        options: {
                                          for (final value in [
                                            'الكل',
                                            ...AcceptanceRecord.statuses
                                          ])
                                            value: value
                                        },
                                        onChanged: (value) {
                                          if (value != null) {
                                            setState(() => status = value);
                                          }
                                        },
                                      ),
                                    ),
                                    SizedBox(
                                      width: 190,
                                      child: AcademySelectField<String>(
                                        label: 'المصدر',
                                        icon: Icons.source_outlined,
                                        value: origin,
                                        options: {
                                          for (final value in [
                                            'الكل',
                                            'متطلب أصلي',
                                            'اقتراح هندسي'
                                          ])
                                            value: value
                                        },
                                        onChanged: (value) {
                                          if (value != null) {
                                            setState(() => origin = value);
                                          }
                                        },
                                      ),
                                    ),
                                  ])
                                ])),
                        Expanded(
                            child: TabBarView(children: [
                          _phases(),
                          for (final k in ProjectBoard.kinds) _recordList(k),
                          _timeline()
                        ]))
                      ])));
  }
}
