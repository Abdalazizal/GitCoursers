import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/errors/academy_error_text.dart';

/// Only institution-approved administrators with live department 'approve' access
/// can retrieve this report. Each page's statistics are explicitly incomplete
/// until all document cursors have been traversed; never label them official.
class AcademyAttendanceInsightsScreen extends StatefulWidget {
  const AcademyAttendanceInsightsScreen(
      {super.key, required this.institutionId, required this.departmentId});
  final String institutionId, departmentId;
  @override
  State<AcademyAttendanceInsightsScreen> createState() => _InsightsState();
}

class _InsightsState extends State<AcademyAttendanceInsightsScreen> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _cohort = TextEditingController();
  final _session = TextEditingController();
  final _prior = <String?>[];
  String? _cursor, _error;
  bool _busy = false;
  Map<String, dynamic> _page = {};
  void _invalidateFilters(String value) {
    if (_page.isNotEmpty || _cursor != null || _prior.isNotEmpty) {
      setState(() {
        _page = {};
        _cursor = null;
        _prior.clear();
      });
    }
  }

  int get _currentPage => _prior.length + 1;
  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to.text = now.toIso8601String().substring(0, 10);
    _from.text = now
        .subtract(const Duration(days: 30))
        .toIso8601String()
        .substring(0, 10);
  }

  @override
  void dispose() {
    for (final c in [_from, _to, _cohort, _session]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _map(dynamic value) =>
      Map<String, dynamic>.from(value as Map);
  List<Map<String, dynamic>> _maps(dynamic value) => (value as List? ?? [])
      .whereType<Map>()
      .map((value) => Map<String, dynamic>.from(value))
      .toList();
  Future<Map<String, dynamic>> _fetch(
      {String? cursor, String format = 'summary'}) async {
    final response = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyDepartmentAttendanceInsights')
        .call({
      'institutionId': widget.institutionId,
      'departmentId': widget.departmentId,
      'from': _from.text.trim(),
      'to': _to.text.trim(),
      if (_cohort.text.trim().isNotEmpty) 'cohortId': _cohort.text.trim(),
      if (_session.text.trim().isNotEmpty) 'sessionId': _session.text.trim(),
      if (cursor != null) 'cursor': cursor,
      'pageSize': 30,
      'format': format,
    });
    return _map(response.data);
  }

  Future<void> _load({String? cursor, bool reset = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _fetch(cursor: cursor);
      if (!mounted) return;
      setState(() {
        if (reset) _prior.clear();
        _cursor = cursor;
        _page = result;
      });
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر تحميل بيانات الحضور المعتمدة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _next() async {
    if (_busy || _page.isEmpty) return;
    final page = _map(_page['page']);
    final next = page['nextCursor']?.toString();
    if (next == null || next.isEmpty) return;
    final old = _cursor;
    await _load(cursor: next);
    if (mounted && _cursor == next) setState(() => _prior.add(old));
  }

  Future<void> _previous() async {
    if (_busy || _prior.isEmpty) return;
    final cursor = _prior.last;
    await _load(cursor: cursor);
    if (mounted && _cursor == cursor) setState(() => _prior.removeLast());
  }

  Future<void> _export() async {
    if (_busy || _page.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _fetch(cursor: _cursor, format: 'csv');
      final csv = data['csv']?.toString();
      if (csv == null || csv.isEmpty) throw StateError('تقرير CSV فارغ');
      final file = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ تقرير الحضور المدقق للصفحة الحالية',
          fileName: 'attendance_${widget.departmentId}_page_$_currentPage.csv',
          type: FileType.custom,
          allowedExtensions: const ['csv'],
          bytes: Uint8List.fromList(utf8.encode(csv)));
      if (file != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'أُرسل التقرير للحفظ. يغطي الصفحة الحالية فقط وليس كل الطلاب.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تصدير CSV: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final insight = _page['insights'] is Map
        ? _map(_page['insights'])
        : <String, dynamic>{};
    final page =
        _page['page'] is Map ? _map(_page['page']) : <String, dynamic>{};
    final states = insight['states'] is Map
        ? _map(insight['states'])
        : <String, dynamic>{};
    final complete = page['isComplete'] == true;
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('مركز مؤشرات الحضور والغياب'),
                actions: [
                  IconButton(
                      tooltip: 'إعادة التحميل',
                      onPressed: _busy ? null : () => _load(cursor: _cursor),
                      icon: const Icon(Icons.refresh_outlined)),
                ]),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                'تقارير داخلية معتمدة • قسم ${widget.departmentId}',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 6),
                            const Text(
                                'التحليل يعتمد على كشوف ذات إيصالات تدقيق سليمة. '
                                'كل صفحة تُحسب مستقلة؛ لا تُعتبر نسبة جميع المسجلين أو كشف درجات رسميًا.'),
                            const SizedBox(height: 12),
                            Wrap(spacing: 12, runSpacing: 8, children: [
                              SizedBox(
                                  width: 150,
                                  child: TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: _from,
                                      onChanged: _invalidateFilters,
                                      decoration: const InputDecoration(
                                          labelText: 'من YYYY-MM-DD'))),
                              SizedBox(
                                  width: 150,
                                  child: TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: _to,
                                      onChanged: _invalidateFilters,
                                      decoration: const InputDecoration(
                                          labelText: 'إلى YYYY-MM-DD'))),
                              SizedBox(
                                  width: 165,
                                  child: TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: _cohort,
                                      onChanged: _invalidateFilters,
                                      decoration: const InputDecoration(
                                          labelText: 'الشعبة (اختياري)'))),
                              SizedBox(
                                  width: 165,
                                  child: TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: _session,
                                      onChanged: _invalidateFilters,
                                      decoration: const InputDecoration(
                                          labelText: 'الحصة (اختياري)'))),
                            ]),
                            const SizedBox(height: 8),
                            HorizonFlow(spacing: 8, runSpacing: 8, children: [
                              FilledButton.icon(
                                  onPressed:
                                      _busy ? null : () => _load(reset: true),
                                  icon: const Icon(Icons.analytics_outlined),
                                  label: const Text('تحليل الكشوف')),
                              OutlinedButton.icon(
                                  onPressed:
                                      _busy || _page.isEmpty ? null : _export,
                                  icon:
                                      const Icon(Icons.file_download_outlined),
                                  label: const Text('تصدير CSV للصفحة')),
                            ]),
                          ]))),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_error!))),
              if (_page.isNotEmpty) ...[
                const SizedBox(height: 10),
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  'الصفحة $_currentPage • تم فحص ${page['scanned']} كشف • '
                                  'مطابق للفلاتر: ${page['matched']}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              Text(complete
                                  ? 'هذه نهاية السجلات بعد هذا المؤشر.'
                                  : 'توجد صفحات إضافية؛ النتائج الحالية جزئية.'),
                              Text('كشف معتمد: ${states['approved'] ?? 0} • '
                                  'معتمد مع تعديل معلّق: ${states['approvedPendingReview'] ?? 0} • '
                                  'غير معتمد: ${states['awaitingApproval'] ?? 0} • '
                                  'مسحوب: ${states['revoked'] ?? 0}'),
                              Row(children: [
                                OutlinedButton(
                                    onPressed: _busy || _prior.isEmpty
                                        ? null
                                        : _previous,
                                    child: const Text('الصفحة السابقة')),
                                const SizedBox(width: 8),
                                FilledButton(
                                    onPressed:
                                        _busy || page['nextCursor'] == null
                                            ? null
                                            : _next,
                                    child: const Text('الصفحة التالية')),
                              ]),
                            ]))),
                const SizedBox(height: 10),
                Text('الشعب في الصفحة',
                    style: Theme.of(context).textTheme.titleMedium),
                if (_maps(insight['cohorts']).isEmpty)
                  const Card(
                      child: ListTile(
                          title: Text('لا توجد كشوف مطابقة لهذه الصفحة.'))),
                for (final row in _maps(insight['cohorts']))
                  Card(
                      child: ListTile(
                          title: Text('الشعبة: ${row['cohortId']}'),
                          subtitle: Text(row['status'] == 'suppressed'
                              ? 'البيانات محجوبة لصغر عدد الطلاب المختلفين في الصفحة.'
                              : 'حصص: ${row['classes']} • طلاب مرصودون: ${row['uniqueObservedStudents']}\n'
                                  'حضور: ${row['present']} • تأخر: ${row['late']} • غياب: ${row['absent']} • '
                                  'بعذر: ${row['excused']} • انتظام مرصود: ${row['attendanceRate'] ?? 'غير متاح'}٪'),
                          isThreeLine: true)),
                const SizedBox(height: 8),
                Text('الحالات التي تتطلب مراجعة بشرية',
                    style: Theme.of(context).textTheme.titleMedium),
                for (final row in _maps(insight['studentsRequiringReview']))
                  Card(
                      child: ListTile(
                          leading: const Icon(Icons.warning_amber_outlined),
                          title: Text('الطالب ${row['studentUid']}'),
                          subtitle: Text(
                              'الشعبة: ${row['cohortId']} • الغياب: ${row['absences']} • '
                              'التأخر: ${row['lateness']} • الانتظام المرصود: ${row['attendanceRate']}٪'))),
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                            'المراجعة البشرية ليست قرارًا تأديبيًا. الاستثناءات والعذر تُستبعد من '
                            'مقام نسبة الانتظام. لا تُعمّم نتائج صفحة واحدة على الشعبة كاملة.'))),
              ],
            ])));
  }
}
