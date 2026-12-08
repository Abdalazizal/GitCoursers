import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'academy_attendance_insights_screen.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../core/errors/academy_error_text.dart';

/// Internal classroom register. It cannot issue certified grades or SIS records.
class AcademyAttendanceScreen extends StatefulWidget {
  const AcademyAttendanceScreen(
      {super.key,
      required this.institutionId,
      required this.departmentId,
      required this.role,
      this.initialSessionId,
      this.initialDate});
  final String institutionId;
  final String departmentId;
  final String role;
  final String? initialSessionId, initialDate;
  @override
  State<AcademyAttendanceScreen> createState() =>
      _AcademyAttendanceScreenState();
}

class _AcademyAttendanceScreenState extends State<AcademyAttendanceScreen> {
  final _session = TextEditingController();
  final _date = TextEditingController();
  final _coverageEnd = TextEditingController();
  final _reference = TextEditingController();
  final _reason = TextEditingController();
  final Map<String, String> _attendance = {};
  final _statuses = const <String, String>{
    'present': 'حاضر',
    'late': 'متأخر',
    'absent': 'غائب',
    'excused': 'غياب بعذر'
  };
  static const _coverageLabels = <String, String>{
    'scheduled': 'الحصص المجدولة',
    'approved': 'المعتمدة',
    'missing': 'دون كشف حضور',
    'awaitingApproval': 'بانتظار الاعتماد',
    'approvedPendingAmendment': 'معتمدة مع تصحيح معلّق',
    'revoked': 'المسحوبة',
    'rescheduledAfterRecord': 'نُقلت بعد إعداد الكشف',
    'scheduleChangedAfterApproval': 'تغيّر وقت/كادر/قاعة بعد الاعتماد',
    'awaiting_approval': 'بانتظار الاعتماد',
    'approved_pending_amendment': 'معتمد مع تعديل معلق',
    'rescheduled_after_record': 'نُقلت بعد التسجيل',
    'schedule_changed_after_approval': 'تغيّر جدولها بعد الاعتماد',
  };
  Set<String> _rights = {};
  List<Map<String, dynamic>> _sheets = [];
  List<Map<String, dynamic>> _mySheets = [];
  List<Map<String, dynamic>> _audit = [];
  Map<String, dynamic> _summary = {};
  Map<String, dynamic> _coverage = {};
  Map<String, dynamic> _occurrence = {};
  String? _recordId;
  String _mode = 'record', _status = 'new';
  String? _message;
  int _revision = 0;
  bool _busy = false;
  bool get _admin => widget.role == 'admin';
  bool get _canSchedule => _rights.contains('schedule');
  bool get _canReview => _admin && _rights.contains('approve');
  @override
  void initState() {
    super.initState();
    _date.text =
        widget.initialDate ?? DateTime.now().toIso8601String().substring(0, 10);
    _session.text = widget.initialSessionId ?? '';
    _coverageEnd.text = DateTime.now()
        .add(const Duration(days: 14))
        .toIso8601String()
        .substring(0, 10);
    _loadAccess();
  }

  @override
  void dispose() {
    _session.dispose();
    _date.dispose();
    _coverageEnd.dispose();
    _reference.dispose();
    _reason.dispose();
    super.dispose();
  }

  Map<String, dynamic> _map(dynamic value) =>
      Map<String, dynamic>.from(value as Map);
  List<Map<String, dynamic>> _maps(dynamic value) =>
      (value as List? ?? []).map((v) => _map(v)).toList();
  Future<Map<String, dynamic>> _call(
      String endpoint, Map<String, dynamic> value) async {
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(endpoint)
        .call(<String, dynamic>{
      'institutionId': widget.institutionId,
      'departmentId': widget.departmentId,
      ...value
    });
    return _map(result.data);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        setState(() => _message = 'رفض العملية: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadAccess() => _run(() async {
        final data = await _call('academyDepartmentAccess', {});
        if (mounted) {
          setState(() {
            _rights = Set<String>.from(data['rights'] as List? ?? []);
            _message = 'الصلاحيات الفعلية: ${_rights.join('، ')}';
          });
        }
      });
  Future<void> _prepare() => _run(() async {
        if (!_canSchedule) throw StateError('صلاحية إعداد الحضور غير متاحة.');
        final response = await _call('academyDepartmentAttendancePrepare',
            {'sessionId': _session.text.trim(), 'date': _date.text.trim()});
        final uids = List<String>.from(response['students'] as List);
        if (mounted) {
          setState(() {
            _occurrence = _map(response['occurrence']);
            _recordId = response['recordId']?.toString();
            final previous = Map<String, String>.from(_attendance);
            _attendance
              ..clear()
              ..addEntries(
                  uids.map((uid) => MapEntry(uid, previous[uid] ?? 'present')));
            _message =
                'حُضّر كشف ${uids.length} طالب من عضوية الشعبة المعتمدة. '
                'اختر الحالة لكل طالب ثم احفظ المسودة.';
          });
        }
      });
  Future<void> _save() => _run(() async {
        if (!_canSchedule) throw StateError('لا تملك صلاحية الجدولة.');
        if (_recordId == null) {
          throw StateError('حضّر كشف الحصة أولًا أو اختر سجلًا للمراجعة.');
        }
        if (_mode != 'revoke' && _attendance.isEmpty) {
          throw StateError('الكشف فارغ؛ أعد تحميل قائمة الطلاب من الخادم.');
        }
        final result = await _call('academyDepartmentAttendanceSave', {
          'recordId': _recordId,
          'sessionId': _session.text.trim(),
          'date': _date.text.trim(),
          'mode': _mode,
          'expectedRevision': _revision,
          if (_mode != 'revoke')
            'entries': [
              for (final row in _attendance.entries)
                {'studentUid': row.key, 'status': row.value}
            ],
          if (_mode != 'revoke') 'evidenceReference': _reference.text.trim(),
          if (_mode != 'record') 'reason': _reason.text.trim(),
        });
        if (mounted) {
          setState(() {
            _recordId = result['recordId']?.toString();
            _revision = (result['revision'] as num).toInt();
            _status = result['status']?.toString() ?? 'draft';
            _message =
                'حُفظت المسودة رقم $_revision. تحتاج إلى تقديم واعتماد مستقل.';
          });
        }
      });
  Future<void> _decide(String action, {Map<String, dynamic>? sheet}) =>
      _run(() async {
        final id = sheet?['recordId']?.toString() ?? _recordId;
        if (id == null) throw StateError('لا يوجد سجل محدد.');
        final revision = (sheet?['revision'] as num?)?.toInt() ?? _revision;
        final result = await _call('academyDepartmentAttendanceDecision',
            {'recordId': id, 'expectedRevision': revision, 'action': action});
        if (mounted) {
          setState(() {
            if (id == _recordId) {
              _revision = (result['revision'] as num).toInt();
              _status = result['status']?.toString() ?? _status;
            }
            _message =
                'قرار $action: ${result['status']} • النسخة ${result['revision']}';
          });
        }
      });
  Future<void> _loadSheets() => _run(() async {
        if (!_canReview) {
          throw StateError('الكشوف التفصيلية محصورة بالمراجعين الإداريين.');
        }
        final result = await _call('academyDepartmentAttendanceList', {});
        if (mounted) {
          setState(() {
            _sheets = _maps(result['records']);
            _message = 'كشوف قابلة للتدقيق: ${_sheets.length}';
          });
        }
      });
  Future<void> _loadMySheets() => _run(() async {
        final result = await _call('academyDepartmentAttendanceMySheets', {});
        if (mounted) setState(() => _mySheets = _maps(result['records']));
      });
  Future<void> _loadSummary() => _run(() async {
        if (!_canReview) throw StateError('التقرير مخصص لمسؤول القسم المخوّل.');
        final result = await _call('academyDepartmentAttendanceSummary', {});
        if (mounted) setState(() => _summary = result);
      });
  Future<void> _loadCoverage() => _run(() async {
        final result = await _call('academyDepartmentAttendanceCoverage',
            {'from': _date.text.trim(), 'to': _coverageEnd.text.trim()});
        if (mounted) setState(() => _coverage = result);
      });
  Future<void> _loadAudit(Map<String, dynamic> sheet) => _run(() async {
        final result = await _call('academyDepartmentAttendanceAudit',
            {'recordId': sheet['recordId']});
        if (mounted) {
          setState(() {
            _audit = _maps(result['events']);
            _message = 'تدقيق السجل: ${result['latestIntegrity']} • '
                'أحداث مفقودة: ${result['missingEvents']}';
          });
        }
      });
  void _edit(Map<String, dynamic> sheet, String mode) {
    final current =
        sheet['current'] is Map ? _map(sheet['current']) : <String, dynamic>{};
    final pending =
        sheet['pending'] is Map ? _map(sheet['pending']) : <String, dynamic>{};
    final data =
        sheet['workflowStatus'] == 'draft' && pending['entries'] is List
            ? pending
            : current;
    setState(() {
      _recordId = sheet['recordId']?.toString();
      _revision = (sheet['revision'] as num?)?.toInt() ?? 0;
      _status = sheet['workflowStatus']?.toString() ?? 'new';
      _mode = mode;
      _session.text = sheet['sessionId']?.toString() ?? '';
      _date.text = sheet['date']?.toString() ?? '';
      _reference.text = data['evidenceReference']?.toString() ?? '';
      _reason.clear();
      _attendance
        ..clear()
        ..addEntries(_maps(data['entries']).map((row) =>
            MapEntry(row['studentUid'].toString(), row['status'].toString())));
      _occurrence =
          current['occurrence'] is Map ? _map(current['occurrence']) : {};
    });
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    return Scaffold(
        appBar: AcademyAppBar(title: const Text('سجل الحصص والحضور المؤسسي')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(
              'القسم: ${widget.departmentId} • صلاحيات: ${_rights.join('، ')}'),
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'الحضور هنا سجل إداري للحصة مرتبط بالجدول والتسجيلات المعتمدة، وليس '
                      'تقييمًا أكاديميًا رسميًا أو شهادة إنجاز أو إثباتًا من SIS خارجي. '
                      'يلزم موظف مخوّل لاعتماده بصورة مستقلة.'))),
          if (_message != null) SelectableText(_message!),
          if (_canSchedule) ...[
            OutlinedButton(
                onPressed: _busy ? null : _loadMySheets,
                child: const Text('استعادة كشوفي السابقة من الخادم')),
            for (final sheet in _mySheets)
              ListTile(
                  title: Text('${sheet['sessionId']} • ${sheet['date']}'),
                  subtitle: Text(
                      '${sheet['workflowStatus']} • النسخة ${sheet['revision']}'),
                  trailing: TextButton(
                      onPressed: _busy
                          ? null
                          : () => _edit(sheet,
                              sheet['current'] is Map ? 'correct' : 'record'),
                      child: const Text('فتح الكشف'))),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _session,
                decoration: const InputDecoration(
                    labelText: 'معرّف الحصة الأسبوعية المعتمدة')),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _date,
                decoration: const InputDecoration(
                    labelText: 'تاريخ التنفيذ الفعلي YYYY-MM-DD')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
                onPressed: _busy ? null : _prepare,
                icon: const Icon(Icons.groups),
                label: const Text('تحضير كشف الطلاب وجدول الحصة من الخادم')),
            if (_occurrence.isNotEmpty)
              Text('الشعبة: ${_occurrence['cohortId']} • '
                  'التاريخ الأصلي: ${_occurrence['originalDate'] ?? _occurrence['date']} • '
                  'إعادة جدولة: ${_occurrence['rescheduled'] == true ? 'نعم' : 'لا'}'),
            if (_recordId != null)
              Text('معرّف الكشف: $_recordId • المراجعة $_revision • $_status'),
            if (_revision > 0)
              AcademyDropdownFormField<String>(
                  isExpanded: true,
                  initialValue: _mode,
                  decoration: const InputDecoration(labelText: 'نوع الطلب'),
                  items: const [
                    DropdownMenuItem(
                        value: 'record', child: Text('تسجيل أولي')),
                    DropdownMenuItem(
                        value: 'correct', child: Text('تصحيح الحضور المعتمد')),
                    DropdownMenuItem(
                        value: 'revoke', child: Text('سحب اعتماد كشف الحضور'))
                  ],
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _mode = v ?? 'record')),
            if (_mode != 'revoke') ...[
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _reference,
                  decoration: const InputDecoration(
                      labelText:
                          'مرجع كشف الحضور الورقي / مصدر الإثبات الداخلي')),
              for (final uid in _attendance.keys)
                Card(
                    child: ListTile(
                        title: Text('الطالب: $uid'),
                        trailing: AcademyDropdown<String>(
                            value: _attendance[uid],
                            items: [
                              for (final entry in _statuses.entries)
                                DropdownMenuItem(
                                    value: entry.key, child: Text(entry.value))
                            ],
                            onChanged: _busy
                                ? null
                                : (v) => setState(
                                    () => _attendance[uid] = v ?? 'present')))),
            ],
            if (_mode != 'record')
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.long)
                  ],
                  controller: _reason,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText:
                          'سبب التصحيح/السحب وأثره (12 حرفًا على الأقل)')),
            FilledButton(
                onPressed: _busy ? null : _save,
                child: const Text('حفظ مسودة ذريًا دون اعتماد تلقائي')),
            if (_status == 'draft' && _recordId != null)
              OutlinedButton(
                  onPressed: _busy ? null : () => _decide('submit'),
                  child: const Text('إرسال الكشف إلى مسؤول آخر للمراجعة')),
          ],
          if (_canReview) ...[
            const Divider(),
            Text('مكتب المراجعة المستقلة',
                style: Theme.of(context).textTheme.titleMedium),
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(
                  onPressed: _busy ? null : _loadSheets,
                  child: const Text('تحميل الكشوف المعتمدة والمسودات')),
              FilledButton(
                  onPressed: _busy ? null : _loadSummary,
                  child: const Text('تقرير انتظام الحضور والتنبيهات')),
              OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => AcademyAttendanceInsightsScreen(
                                  institutionId: widget.institutionId,
                                  departmentId: widget.departmentId))),
                  icon: const Icon(Icons.insert_chart_outlined),
                  label: const Text('مركز تحليل الحضور والغياب والصفحات')),
            ]),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _coverageEnd,
                decoration: const InputDecoration(
                    labelText: 'نهاية فترة فحص تغطية الحصص (بحد 31 يومًا)')),
            OutlinedButton(
                onPressed: _busy ? null : _loadCoverage,
                child: const Text(
                    'كشف الحصص التي لم يسجّل لها حضور أو لم تُعتمد')),
            if (_coverage.isNotEmpty) ...[
              for (final entry in _map(_coverage['totals']).entries)
                ListTile(
                    title: Text(_coverageLabels[entry.key] ?? entry.key),
                    trailing: Text('${entry.value}')),
              for (final event in _maps(_coverage['events']))
                ListTile(
                    title: Text('${event['date']} • ${event['sessionId']}'),
                    subtitle: Text('الشعبة ${event['cohortId']} • '
                        '${_coverageLabels[event['state']] ?? event['state']}'),
                    leading: Icon(event['state'] == 'approved'
                        ? Icons.check_circle
                        : Icons.warning_amber)),
            ],
            if (_summary.isNotEmpty) ...[
              Text(
                  'فُحص ${_summary['recordsScanned']} كشف • ${_summary['asOf']}'),
              for (final group in _maps(_summary['cohorts']))
                Card(
                    child: ListTile(
                        title: Text('الشعبة: ${group['cohortId']}'),
                        subtitle: Text(group['status'] == 'suppressed'
                            ? 'المؤشرات محجوبة لأن الشعبة أقل من خمسة طلاب'
                            : 'انتظام ${group['attendanceRate']}٪ • حصص ${group['classes']} • '
                                'غياب ${group['absent']} • عذر ${group['excused']} • تأخر ${group['late']}'),
                        trailing: group['alert'] == 'low_attendance'
                            ? const Icon(Icons.warning_amber,
                                color: Colors.orange)
                            : null)),
            ],
            for (final sheet in _sheets)
              Card(
                  child: Column(children: [
                ListTile(
                    title: Text('${sheet['sessionId']} • ${sheet['date']}'),
                    subtitle: Text(
                        '${sheet['workflowStatus']} • النسخة ${sheet['revision']} '
                        '• كاتب المسودة ${sheet['lastEditorUid']}')),
                Wrap(spacing: 8, children: [
                  if (sheet['workflowStatus'] == 'submitted') ...[
                    TextButton(
                        onPressed: _busy
                            ? null
                            : () => _decide('approve', sheet: sheet),
                        child: const Text('اعتماد مستقل')),
                    TextButton(
                        onPressed: _busy
                            ? null
                            : () => _decide('reject', sheet: sheet),
                        child: const Text('إرجاع للتعديل')),
                  ],
                  if (_canSchedule &&
                      sheet['workflowStatus'] == 'approved') ...[
                    TextButton(
                        onPressed: _busy ? null : () => _edit(sheet, 'correct'),
                        child: const Text('طلب تصحيح')),
                    TextButton(
                        onPressed: _busy ? null : () => _edit(sheet, 'revoke'),
                        child: const Text('طلب سحب')),
                  ],
                  TextButton(
                      onPressed: _busy ? null : () => _loadAudit(sheet),
                      child: const Text('فحص تدقيق الإصدارات')),
                ]),
              ])),
            for (final event in _audit)
              ListTile(
                  title: Text(
                      'المراجعة ${event['revision']} • ${event['action']}'),
                  subtitle:
                      Text('المنفذ: ${event['actorUid']} • ${event['at']}')),
          ],
        ]));
  }
}
