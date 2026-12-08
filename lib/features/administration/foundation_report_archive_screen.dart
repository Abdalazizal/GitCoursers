import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_report_design.dart';
import 'package:flutter/services.dart';
import '../../core/academy/academy_report_archive.dart';
import '../../core/academy/academy_report_archive_difference.dart';
import '../../core/academy/academy_enterprise_report.dart';
import '../../core/academy/academy_enterprise_report_csv.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_schedule_screen.dart';
import 'foundation_report_trash_screen.dart';
import 'widgets/foundation_enterprise_report_panel.dart';
import 'widgets/foundation_report_archive_difference_panel.dart';

class FoundationReportArchiveScreen extends StatelessWidget {
  const FoundationReportArchiveScreen(
      {super.key, this.delegatedInstitution, this.maxReportDays = 90});

  final String? delegatedInstitution;
  final int maxReportDays;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'أرشيف التقارير والمقارنة',
      builder: (_) => _FoundationReportArchiveScreenBody(
          delegatedInstitution: delegatedInstitution,
          maxReportDays: maxReportDays));
}

class _FoundationReportArchiveScreenBody extends StatefulWidget {
  const _FoundationReportArchiveScreenBody(
      {required this.delegatedInstitution, required this.maxReportDays});

  final String? delegatedInstitution;
  final int maxReportDays;

  @override
  State<_FoundationReportArchiveScreenBody> createState() => _ArchiveState();
}

class _ArchiveState extends FoundationInstitutionAdminState<
    _FoundationReportArchiveScreenBody> {
  bool get delegated => widget.delegatedInstitution != null;
  String get scope => delegated
      ? 'institution_delegated_report_archive'
      : 'institution_enterprise_report_archive';
  @override
  void initState() {
    super.initState();
    if (delegated) {
      institution.text = widget.delegatedInstitution!;
      _days = 7;
    }
  }

  int _days = 30;
  final _rows = <AcademyReportArchiveEntry>[];
  String? _next;
  AcademyReportArchiveSnapshot? _snapshot;
  AcademyReportArchiveEntry? _before, _after;
  AcademyReportArchiveDifference? _diff;
  @override
  void clearData() {
    _rows.clear();
    _next = null;
    _snapshot = null;
    _before = null;
    _after = null;
    _diff = null;
  }

  Future<Map<String, dynamic>> _request(
      String action, Map<String, dynamic> fields) async {
    try {
      return await call(
          delegated
              ? 'academyDelegatedReportArchive'
              : 'foundationEnterpriseReportArchive',
          {
            'institutionId': institution.text.trim(),
            'action': action,
            ...fields
          });
    } catch (_) {
      if (delegated && mounted && same) setState(clearData);
      rethrow;
    }
  }

  Future<void> _load({bool more = false}) => run(() async {
        final data = await _request(
            'list', {'days': _days, 'cursor': more ? _next : null});
        if (data['scope'] != scope ||
            data['institutionId'] != institution.text.trim() ||
            data['items'] is! List ||
            data['nextCursor'] != null &&
                !AcademyReportArchiveEntry.validId(data['nextCursor'])) {
          throw const FormatException('archive list');
        }
        final rows = (data['items'] as List)
            .map((r) => AcademyReportArchiveEntry.parse(r as Map, _days))
            .toList();
        if (rows.length > 20 ||
            rows.map((e) => e.id).toSet().length != rows.length ||
            more && rows.any((e) => _rows.any((old) => old.id == e.id))) {
          throw const FormatException('archive list');
        }
        if (mounted && same) {
          setState(() {
            if (!more) clearData();
            _rows.addAll(rows);
            _next = data['nextCursor'] as String?;
          });
        }
      });
  Future<void> _save() async {
    final reason = await reasonDialog('حفظ تقرير جديد',
        'سيعيد الخادم جمع العدادات الحالية. قد يحفظ تقريرًا جزئيًا، ويمنع الحفظ المتكرر خلال خمس دقائق لنفس الفترة.');
    if (reason == null) return;
    await run(() async {
      final result = AcademyReportArchiveSnapshot.parse(
          await _request('save', {'days': _days, 'reason': reason}),
          institution.text.trim(),
          _days);
      if (mounted && same) {
        setState(() {
          clearData();
          _snapshot = result;
          message = 'حُفظ التقرير؛ حمّل السجل لاستعراضه.';
        });
      }
    });
  }

  Future<void> _open(AcademyReportArchiveEntry e) => run(() async {
        final s = AcademyReportArchiveSnapshot.parse(
            await _request('get', {'id': e.id}), institution.text.trim(), _days,
            delegated: delegated);
        if (s.entry.id != e.id || s.entry.digest != e.digest) {
          throw const FormatException('archive identity');
        }
        if (mounted && same) setState(() => _snapshot = s);
      });
  Future<void> _compare() => run(() async {
        final a = _before!, b = _after!;
        final d = AcademyReportArchiveDifference.parse(
            await _request('compare', {'beforeId': a.id, 'afterId': b.id}),
            institution.text.trim(),
            a,
            b,
            delegated: delegated);
        if (mounted && same) setState(() => _diff = d);
      });
  @override
  Widget build(BuildContext context) {
    final s = _snapshot;
    final theme = FoundationReportDesign.theme(context);
    return Theme(
        data: theme,
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('أرشيف التقارير والمقارنة'),
                actions: [
                  if (!delegated)
                    IconButton(
                        tooltip: 'سلة الاستعادة',
                        onPressed: busy || !same
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) => FoundationReportTrashScreen(
                                        initialInstitution:
                                            institution.text.trim(),
                                        initialDays: _days))),
                        icon: const Icon(Icons.restore_from_trash)),
                  if (!delegated)
                    IconButton(
                        tooltip: 'جدولة التقارير والاحتفاظ',
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const FoundationReportScheduleScreen())),
                        icon: const Icon(Icons.schedule))
                ]),
            body: !same
                ? const Center(child: Text('أعد تسجيل الدخول.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (delegated)
                      const Card(
                          child: ListTile(
                              title: Text('أرشيف مفوض للقراءة فقط'),
                              subtitle: Text(
                                  'تظهر الأقسام المسموحة فقط. بصمة العرض ليست بصمة التقرير الأصلي.')))
                    else
                      institutionField(),
                    AcademyDropdownFormField<int>(
                        isExpanded: true,
                        initialValue: _days,
                        items: [
                          for (final d in [7, 30, 90].where(
                              (d) => !delegated || d <= widget.maxReportDays))
                            DropdownMenuItem(value: d, child: Text('$d يومًا'))
                        ],
                        onChanged: busy
                            ? null
                            : (d) => setState(() {
                                  _days = d!;
                                  clearData();
                                })),
                    if (!delegated)
                      FilledButton(
                          onPressed: busy ? null : _save,
                          child: const Text('إنشاء لقطة تقرير جديدة')),
                    OutlinedButton(
                        onPressed: busy ? null : () => _load(),
                        child: const Text('تحميل الأرشيف')),
                    if (busy) const LinearProgressIndicator(),
                    if (message != null) Text(message!),
                    for (final r in _rows)
                      Card(
                          child: ListTile(
                              title: Text(DateTime.fromMillisecondsSinceEpoch(
                                      r.toMs,
                                      isUtc: true)
                                  .toIso8601String()),
                              subtitle: Text(
                                  '${r.partial ? 'جزئي' : 'متاح'} • ${r.reason}'),
                              onTap: busy ? null : () => _open(r),
                              trailing: PopupMenuButton<String>(
                                  enabled: !busy,
                                  onSelected: (v) => setState(() {
                                        if (v == 'before') {
                                          _before = r;
                                        } else {
                                          _after = r;
                                        }
                                        _diff = null;
                                      }),
                                  itemBuilder: (_) => const [
                                        PopupMenuItem(
                                            value: 'before',
                                            child: Text('اختيار كسابق')),
                                        PopupMenuItem(
                                            value: 'after',
                                            child: Text('اختيار كلاحق'))
                                      ]))),
                    if (_next != null)
                      OutlinedButton(
                          onPressed: busy ? null : () => _load(more: true),
                          child: const Text('المزيد')),
                    Text('السابق: ${_before?.id ?? 'غير محدد'}'),
                    Text('اللاحق: ${_after?.id ?? 'غير محدد'}'),
                    FilledButton(
                        onPressed: busy ||
                                _before == null ||
                                _after == null ||
                                _before!.toMs >= _after!.toMs
                            ? null
                            : _compare,
                        child: const Text('مقارنة الفروق')),
                    if (_diff != null)
                      FoundationReportArchiveDifferencePanel(
                          difference: _diff!),
                    if (s != null) ...[
                      Text('لقطة محفوظة: ${s.entry.id}'),
                      SelectableText(
                          '${delegated ? "بصمة العرض المحدود" : "بصمة الأصل"}: ${s.entry.digest}'),
                      OutlinedButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  if (same) {
                                    await Clipboard.setData(ClipboardData(
                                        text: AcademyEnterpriseReportCsv.render(
                                            s.report)));
                                  }
                                },
                          child: const Text('نسخ CSV للقطة')),
                      for (final k in AcademyEnterpriseReport.groupLabels.keys)
                        FoundationEnterpriseReportPanel(
                            report: s.report, group: k)
                    ]
                  ])));
  }
}
