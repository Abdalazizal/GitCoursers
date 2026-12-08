import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'foundation_operations_health_screen.dart';
import 'package:flutter/material.dart';
import 'foundation_report_design.dart';
import 'package:flutter/services.dart';
import '../../core/academy/academy_enterprise_report.dart';
import '../../core/academy/academy_enterprise_report_csv.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_archive_screen.dart';
import 'widgets/foundation_enterprise_report_panel.dart';

class FoundationEnterpriseReportScreen extends StatelessWidget {
  const FoundationEnterpriseReportScreen(
      {super.key, this.delegatedInstitution});

  final String? delegatedInstitution;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'التقارير التشغيلية المؤسسية',
      builder: (_) => _FoundationEnterpriseReportScreenBody(
          delegatedInstitution: delegatedInstitution));
}

class _FoundationEnterpriseReportScreenBody extends StatefulWidget {
  const _FoundationEnterpriseReportScreenBody(
      {required this.delegatedInstitution});

  final String? delegatedInstitution;

  @override
  State<_FoundationEnterpriseReportScreenBody> createState() => _ReportState();
}

class _ReportState extends FoundationInstitutionAdminState<
    _FoundationEnterpriseReportScreenBody> {
  bool get delegated => widget.delegatedInstitution != null;
  @override
  void initState() {
    super.initState();
    if (delegated) {
      institution.text = widget.delegatedInstitution!;
      _days = 7;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && same) _permissions();
      });
    }
  }

  bool _archiveAllowed = false, _healthAllowed = false;
  int _maxDays = 7;
  AcademyEnterpriseReport? _report;
  int _days = 30;
  String _group = 'all';
  @override
  void clearData() {
    _report = null;
  }

  Future<void> _permissions() => run(() async {
        setState(() {
          _archiveAllowed = false;
          _healthAllowed = false;
          _maxDays = 7;
          _days = 7;
          clearData();
        });
        final p = await call('academyDelegatedReportArchive', {
          'institutionId': institution.text.trim(),
          'action': 'permissions'
        });
        if (p['scope'] != 'institution_delegated_report_archive' ||
            p['institutionId'] != institution.text.trim() ||
            ![7, 30, 90].contains(p['maxReportDays']) ||
            p['archiveRead'] is! bool) {
          throw const FormatException('permissions');
        }
        setState(() {
          _archiveAllowed = p['archiveRead'] == true;
          _healthAllowed = p['healthGroups'] is List &&
              (p['healthGroups'] as List).isNotEmpty;
          _maxDays = p['maxReportDays'] as int;
        });
      });
  Future<void> _load() => run(() async {
        final id = institution.text.trim(), days = _days;
        setState(() => _report = null);
        final data = await call(
            delegated
                ? 'academyDelegatedEnterpriseReport'
                : 'foundationEnterpriseReport',
            {'institutionId': id, 'days': days});
        final report = AcademyEnterpriseReport.parse(data, id, days);
        if (mounted && same && institution.text.trim() == id && _days == days) {
          setState(() => _report = report);
        }
      });
  Future<void> _copy() async {
    final r = _report;
    if (!same || r == null || busy) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('نسخ التقرير CSV'),
                content: const Text(
                    'ينسخ التقرير التجميعي إلى الحافظة. لا يحتوي أسماء أو معرفات الطلاب. قد تكون بعض العدادات غير متاحة أو متعارضة. هل تريد المتابعة؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('نسخ'))
                ]));
    if (ok != true || !mounted || !same || _report != r) return;
    try {
      await Clipboard.setData(ClipboardData(
          text: AcademyEnterpriseReportCsv.render(r,
              group: _group == 'all' ? null : _group)));
      if (mounted && same) {
        setState(() => message = 'تم نسخ CSV؛ ألصقه في ملف نصي بترميز UTF-8.');
      }
    } catch (_) {
      if (mounted && same) setState(() => message = 'تعذر النسخ إلى الحافظة.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    final theme = FoundationReportDesign.theme(context);
    return Theme(
        data: theme,
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('التقارير التشغيلية المؤسسية'),
                actions: [
                  if (delegated && _healthAllowed)
                    IconButton(
                        tooltip: 'المراقبة التشغيلية المفوضة',
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        FoundationOperationsHealthScreen(
                                            delegatedInstitution:
                                                widget.delegatedInstitution))),
                        icon: const Icon(Icons.monitor_heart_outlined)),
                  if (!delegated || _archiveAllowed)
                    IconButton(
                        tooltip: 'الأرشيف والمقارنة',
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        FoundationReportArchiveScreen(
                                            delegatedInstitution:
                                                widget.delegatedInstitution,
                                            maxReportDays: _maxDays))),
                        icon: const Icon(Icons.history))
                ]),
            body: !same
                ? const Center(child: Text('أعد تسجيل الدخول.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (delegated)
                      Card(
                          child: ListTile(
                              title: const Text('عرض مفوض للقراءة فقط'),
                              subtitle: Text(institution.text)))
                    else
                      institutionField(),
                    const SizedBox(height: 12),
                    AcademyDropdownFormField<int>(
                        isExpanded: true,
                        key: ValueKey('$_days:$_maxDays'),
                        initialValue: _days,
                        decoration: const InputDecoration(
                            labelText: 'فترة الإصدارات والترحيل والطلبات'),
                        items: [
                          for (final n in [7, 30, 90]
                              .where((n) => !delegated || n <= _maxDays))
                            DropdownMenuItem(value: n, child: Text('$n يومًا'))
                        ],
                        onChanged: busy
                            ? null
                            : (v) => setState(() {
                                  _days = v!;
                                  clearData();
                                })),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                        onPressed: busy ? null : _load,
                        icon: const Icon(Icons.analytics_outlined),
                        label: const Text('تحميل عدادات المؤسسة')),
                    if (busy) const LinearProgressIndicator(),
                    if (message != null) Text(message!),
                    if (delegated)
                      OutlinedButton.icon(
                          onPressed: busy ? null : _permissions,
                          icon: const Icon(Icons.refresh),
                          label: const Text('تحديث صلاحيات التفويض')),
                    if (delegated)
                      const Text(
                          'قد تُحجب أقسام أو فترات حسب التفويض. الأجزاء غير المتاحة لا تعني أن قيمها صفر.'),
                    const Text(
                        'العدادات من كامل مجموعات المؤسسة؛ ليست نتائج تدقيق، ولا تثبت سريان الإفادات أو الرموز. الاستعلامات مستقلة زمنيًا.'),
                    if (r != null) ...[
                      Text(
                          'الفترة UTC: ${DateTime.fromMillisecondsSinceEpoch(r.fromMs, isUtc: true).toIso8601String()} — ${DateTime.fromMillisecondsSinceEpoch(r.toMs, isUtc: true).toIso8601String()}'),
                      if (r.partial)
                        const Text(
                            'التقرير جزئي؛ راجع الأقسام غير المتاحة أو المتعارضة.'),
                      AcademyDropdownFormField<String>(
                          isExpanded: true,
                          initialValue: _group,
                          decoration:
                              const InputDecoration(labelText: 'قسم التقرير'),
                          items: [
                            const DropdownMenuItem(
                                value: 'all', child: Text('الكل')),
                            for (final e
                                in AcademyEnterpriseReport.groupLabels.entries)
                              DropdownMenuItem(
                                  value: e.key, child: Text(e.value))
                          ],
                          onChanged:
                              busy ? null : (v) => setState(() => _group = v!)),
                      OutlinedButton.icon(
                          onPressed: busy ? null : _copy,
                          icon: const Icon(Icons.copy),
                          label: const Text('نسخ CSV للقسم المحدد')),
                      for (final key in AcademyEnterpriseReport.groupLabels.keys
                          .where((k) => _group == 'all' || k == _group))
                        FoundationEnterpriseReportPanel(report: r, group: key)
                    ]
                  ])));
  }
}
