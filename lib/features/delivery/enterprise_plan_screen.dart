import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/academy_date_field.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/storage/local_store.dart';
import '../../core/delivery/acceptance_record.dart';

import '../../core/errors/academy_error_text.dart';

class EnterprisePlanScreen extends StatefulWidget {
  const EnterprisePlanScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<EnterprisePlanScreen> createState() => _EnterprisePlanScreenState();
}

class _EnterprisePlanScreenState extends State<EnterprisePlanScreen> {
  List<Map<String, dynamic>> requirements = [], records = [], history = [];
  String query = '', filter = 'الكل', origin = 'الكل';
  String? error, raw, historyRaw;
  bool loading = true, busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final spec = jsonDecode(await rootBundle
          .loadString('assets/data/enterprise_requirements.json')) as List;
      final r = widget.store.readRecords(AcceptanceRecord.key);
      final h = widget.store.readRecords(AcceptanceRecord.historyKey);
      final issues = AcceptanceRecord.validate(r);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      if (!mounted) return;
      setState(() {
        requirements = spec.map((e) => Map<String, dynamic>.from(e)).toList();
        records = r;
        history = h;
        raw = widget.store.read(AcceptanceRecord.key);
        historyRaw = widget.store.read(AcceptanceRecord.historyKey);
        error = null;
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          error =
              'تعذر فتح بيانات المتابعة، لم تُستبدل البيانات: ${describeError(e)}';
          loading = false;
        });
      }
    }
  }

  Map<String, dynamic> record(String id) =>
      records.where((r) => r['id'] == id).firstOrNull ??
      {'id': id, 'status': 'يحتاج قرارًا'};
  void notify(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> _save(Map<String, dynamic> row) async {
    final next = [...records.where((r) => r['id'] != row['id']), row];
    final issues = AcceptanceRecord.validate(next);
    if (issues.isNotEmpty) {
      notify(issues.first);
      return;
    }
    setState(() => busy = true);
    final h = [
      ...history,
      {
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'requirementId': row['id'],
        'previous': record(row['id'].toString()),
        'next': row,
        'date': DateTime.now().toUtc().toIso8601String()
      }
    ];
    try {
      await widget.store.writeRecordsBatch({
        AcceptanceRecord.key: next,
        AcceptanceRecord.historyKey: h
      }, expectedRaw: {
        AcceptanceRecord.key: raw,
        AcceptanceRecord.historyKey: historyRaw
      });
      await _load();
      notify('حُفظ القرار مع سجل سابق قابل للاستعادة');
    } catch (e) {
      notify('تعذر الحفظ: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _edit(Map<String, dynamic> spec) async {
    final current = record(spec['id']);
    var status = current['status'].toString(),
        result = current['result']?.toString() ?? 'لم يُنفذ';
    final fields = {
      'notes': 'ملاحظات التنفيذ وما تبقى',
      'owner': 'المسؤول',
      'start': 'البداية YYYY-MM-DD',
      'due': 'الاستحقاق YYYY-MM-DD',
      'files': 'مسارات الملفات المعدلة',
      'command': 'أمر الاختبار والنتيجة التفصيلية',
      'environment': 'بيئة الاختبار والإصدار والتاريخ',
      'evidence': 'رابط / مرجع الدليل',
      'reviewer': 'المراجع'
    };
    final controls = {
      for (final k in fields.keys)
        k: TextEditingController(text: current[k]?.toString() ?? '')
    };
    final saved = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                    title: Text(spec['title']),
                    content: SizedBox(
                        width: 720,
                        child: SingleChildScrollView(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                              Text('${spec['id']} · ${spec['origin']}'),
                              const SizedBox(height: 12),
                              ExpansionTile(
                                  title: const Text(
                                      'التوصيف الأصلي ومعايير القبول'),
                                  children: [
                                    SelectableText(spec['description'])
                                  ]),
                              AcademySelectField<String>(
                                  label: 'الحالة',
                                  icon: Icons.flag_outlined,
                                  value: status,
                                  options: {
                                    for (final s in AcceptanceRecord.statuses)
                                      s: s
                                  },
                                  onChanged: (v) {
                                    if (v != null) refresh(() => status = v);
                                  }),
                              ...fields.entries.map((e) => AcademyDateField
                                      .isDateLabel(e.value)
                                  ? AcademyDateField(
                                      controller: controls[e.key]!,
                                      label:
                                          AcademyDateField.cleanLabel(e.value))
                                  : TextField(
                                      inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                      controller: controls[e.key],
                                      maxLines:
                                          e.key == 'notes' || e.key == 'command'
                                              ? 3
                                              : 1,
                                      decoration:
                                          InputDecoration(labelText: e.value))),
                              AcademySelectField<String>(
                                  label: 'حكم الاختبار',
                                  icon: Icons.fact_check_outlined,
                                  value: result,
                                  options: {
                                    for (final s in [
                                      'لم يُنفذ',
                                      'ناجح',
                                      'فاشل',
                                      'متعذر'
                                    ])
                                      s: s
                                  },
                                  onChanged: (v) {
                                    if (v != null) refresh(() => result = v);
                                  }),
                              const SizedBox(height: 12),
                              const Text(
                                  'الاعتماد لا يتم بمجرد وجود صفحة أو كتابة كود. لا تُرسل هذه البيانات إلى جهة خارجية.')
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            final r = <String, dynamic>{
                              'id': spec['id'],
                              'title': spec['title'],
                              'status': status,
                              'result': result,
                              'updatedAt':
                                  DateTime.now().toUtc().toIso8601String(),
                              for (final e in controls.entries)
                                e.key: e.value.text.trim()
                            };
                            final errors = AcceptanceRecord.validate([r]);
                            if (errors.isNotEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(errors.first)));
                              return;
                            }
                            Navigator.pop(ctx, r);
                          },
                          child: const Text('حفظ القرار'))
                    ])));
    for (final c in controls.values) {
      c.dispose();
    }
    if (saved != null && mounted) await _save(saved);
  }

  Future<void> _export() async {
    try {
      final bytes = Uint8List.fromList(
          utf8.encode(const JsonEncoder.withIndent('  ').convert({
        'schemaVersion': 1,
        'requirements': requirements,
        'records': records,
        'history': history
      })));
      await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير سجل التنفيذ',
          fileName: 'smart_horizons_evidence.json',
          bytes: bytes,
          type: FileType.custom,
          allowedExtensions: ['json']);
    } catch (e) {
      notify('تعذر التصدير: ${describeError(e)}');
    }
  }

  Future<void> _history() async {
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('سجل القرارات والنسخ السابقة'),
                content: SizedBox(
                    width: 700,
                    height: 480,
                    child: history.isEmpty
                        ? const Center(
                            child: HorizonInlineEmpty('لا توجد تغييرات محفوظة بعد'))
                        : HorizonListView.children(
                            children: history.reversed
                                .map((h) => HorizonListRow(
                                    title: Text(h['requirementId'].toString()),
                                    subtitle: Text(
                                        '${h['date']} · ${(h['next'] as Map)['status']}'),
                                    trailing: TextButton(
                                        onPressed: busy
                                            ? null
                                            : () async {
                                                Navigator.pop(ctx);
                                                await _save(
                                                    Map<String, dynamic>.from(
                                                        h['previous'] as Map));
                                              },
                                        child: const Text('استعادة السابقة'))))
                                .toList())),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  @override
  Widget build(BuildContext context) {
    final rows = requirements
        .where((r) =>
            ('${r['title']} ${r['id']} ${r['description']}').contains(query) &&
            (origin == 'الكل' || r['origin'] == origin) &&
            (filter == 'الكل' || record(r['id'])['status'] == filter))
        .toList();
    final done = records.where((r) => r['status'] == 'مكتمل').length;
    return Scaffold(
        appBar:
            AcademyAppBar(title: const Text('خطة التنفيذ والأدلة'), actions: [
          IconButton(
              tooltip: 'سجل النسخ',
              onPressed: _history,
              icon: const Icon(Icons.history)),
          IconButton(
              tooltip: 'تصدير التوصيف والأدلة',
              onPressed: loading ? null : _export,
              icon: const Icon(Icons.download))
        ]),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
                ? Center(child: Text(error!))
                : Column(children: [
                    Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  '$done معتمد من ${requirements.length} متطلب موثق',
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              const Text(
                                  '134 وحدة أصلية + 136 توسعة مقترحة. التوسعات مفصولة عن نطاق الوحدات الأصلية. حالة البداية غير معتمدة.'),
                              const SizedBox(height: 12),
                              Wrap(spacing: 12, runSpacing: 10, children: [
                                SizedBox(
                                    width: 280,
                                    child: TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        decoration: const InputDecoration(
                                            labelText: 'ابحث في كامل التوصيف',
                                            prefixIcon: Icon(Icons.search)),
                                        onChanged: (v) =>
                                            setState(() => query = v))),
                                SizedBox(
                                    width: 230,
                                    child: AcademySelectField<String>(
                                        label: 'تصفية الحالة',
                                        icon: Icons.filter_alt_outlined,
                                        value: filter,
                                        options: {
                                          for (final s in [
                                            'الكل',
                                            ...AcceptanceRecord.statuses
                                          ])
                                            s: s
                                        },
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() => filter = v);
                                          }
                                        })),
                                SizedBox(
                                    width: 230,
                                    child: AcademySelectField<String>(
                                        label: 'مصدر المتطلب',
                                        icon: Icons.source_outlined,
                                        value: origin,
                                        options: {
                                          for (final s in [
                                            'الكل',
                                            'متطلب أصلي',
                                            'اقتراح هندسي'
                                          ])
                                            s: s
                                        },
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() => origin = v);
                                          }
                                        }))
                              ])
                            ])),
                    Expanded(
                        child: HorizonListView.builder(
                            itemCount: rows.length,
                            itemBuilder: (ctx, i) {
                              final r = rows[i];
                              return HorizonPanel(
                                  padding: EdgeInsets.zero,
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 5),
                                  child: HorizonListRow(
                                      title: Text(r['title']),
                                      subtitle:
                                          Text('${r['id']} · ${r['origin']}'),
                                      trailing: Text(record(r['id'])['status']),
                                      onTap: busy ? null : () => _edit(r)));
                            }))
                  ]));
  }
}
