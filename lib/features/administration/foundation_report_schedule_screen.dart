import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_report_design.dart';
import 'foundation_report_alerts_screen.dart';
import 'foundation_report_policy_history_screen.dart';
import 'foundation_report_trash_screen.dart';
import 'widgets/foundation_report_clock_panel.dart';
import '../../core/academy/academy_report_schedule.dart';
import '../../core/academy/academy_report_scheduler_monitor.dart';
import 'widgets/foundation_report_scheduler_monitor_panel.dart';
import '../../core/academy/academy_report_schedule_history.dart';
import '../../core/academy/academy_report_retention.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_report_schedule_policy_panel.dart';
import 'widgets/foundation_report_schedule_status_panel.dart';
import 'widgets/foundation_report_schedule_history_panel.dart';
import 'widgets/foundation_report_retention_panel.dart';

class FoundationReportScheduleScreen extends StatelessWidget {
  const FoundationReportScheduleScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'جدولة التقارير والاحتفاظ',
      builder: (_) => _FoundationReportScheduleScreenBody());
}

class _FoundationReportScheduleScreenBody extends StatefulWidget {
  const _FoundationReportScheduleScreenBody();

  @override
  State<_FoundationReportScheduleScreenBody> createState() => _ScheduleState();
}

class _ScheduleState extends FoundationInstitutionAdminState<
    _FoundationReportScheduleScreenBody> {
  int _days = 30, _interval = 7, _retention = 0;
  int? _minute;
  bool _enabled = false, _historyLoaded = false;
  AcademyReportSchedulerMonitor? _monitor;
  AcademyReportSchedule? _policy;
  AcademyReportRetentionPlan? _plan;
  String? _next;
  final _runs = <AcademyReportScheduleRun>[];
  @override
  void clearData() {
    _monitor = null;
    _policy = null;
    _plan = null;
    _runs.clear();
    _historyLoaded = false;
    _next = null;
    _enabled = false;
    _interval = 7;
    _retention = 0;
    _minute = null;
  }

  Future<Map<String, dynamic>> _request(String name, String action,
          [Map<String, dynamic> args = const {}]) =>
      call(name, {
        'institutionId': institution.text.trim(),
        'days': _days,
        'action': action,
        ...args
      });
  void _accept(AcademyReportSchedule p) {
    _policy = p;
    _enabled = p.enabled;
    _interval = p.intervalDays;
    _retention = p.retentionDays;
    _minute = p.minuteOfDayUtc;
    _plan = null;
  }

  Future<void> _load() => run(() async {
        final p = AcademyReportSchedule.parse(
            await _request('foundationReportSchedule', 'get'),
            institution.text.trim(),
            _days);
        if (mounted && same) setState(() => _accept(p));
      });
  Future<void> _save() async {
    final before = _policy;
    if (before == null) return;
    final reason = await reasonDialog('تعديل سياسة الجدولة',
        'سيُلغى أي حجز تشغيل قديم. سياسة الاحتفاظ لا تحذف تلقائيًا.');
    if (reason == null || before != _policy) return;
    await run(() async {
      final p = AcademyReportSchedule.parse(
          await _request('foundationReportSchedule', 'save', {
            'expectedRevision': before.revision,
            'enabled': _enabled,
            'intervalDays': _interval,
            'retentionDays': _retention,
            'minuteOfDayUtc': _minute,
            'reason': reason
          }),
          institution.text.trim(),
          _days);
      if (mounted && same) {
        setState(() {
          _accept(p);
          message = 'حُفظت السياسة.';
        });
      }
    });
  }

  Future<void> _runNow() async {
    final p = _policy;
    if (p == null) return;
    final reason = await reasonDialog('طلب تشغيل عند أقرب دورة',
        'لا يتجاوز الطلب الحجز الجاري أو الحد الزمني للحفظ.');
    if (reason == null || p != _policy) return;
    await run(() async {
      final n = AcademyReportSchedule.parse(
          await _request('foundationReportSchedule', 'runNow',
              {'expectedRevision': p.revision, 'reason': reason}),
          institution.text.trim(),
          _days);
      if (mounted && same) {
        setState(() {
          _accept(n);
          message = 'سُجل طلب التشغيل؛ ليس ضمانًا للتنفيذ الفوري.';
        });
      }
    });
  }

  Future<void> _history({bool more = false}) => run(() async {
        final h = AcademyReportScheduleHistory.parse(
            await _request('foundationReportSchedule', 'history',
                {'cursor': more ? _next : null}),
            institution.text.trim(),
            _days);
        if (more && h.items.any((r) => _runs.any((old) => old.id == r.id))) {
          throw const FormatException('duplicate runs');
        }
        if (mounted && same) {
          setState(() {
            if (!more) _runs.clear();
            _runs.addAll(h.items);
            _next = h.next;
            _historyLoaded = true;
          });
        }
      });
  Future<void> _loadMonitor() => run(() async {
        final m = AcademyReportSchedulerMonitor.parse(
            await _request('foundationReportSchedule', 'monitor'),
            institution.text.trim(),
            _days);
        if (mounted && same) setState(() => _monitor = m);
      });
  Future<void> _preview() => run(() async {
        setState(() => _plan = null);
        final p = AcademyReportRetentionPlan.parse(
            await _request('foundationReportRetention', 'preview'),
            institution.text.trim(),
            _days);
        if (mounted && same) setState(() => _plan = p);
      });
  Future<void> _apply() async {
    final p = _plan;
    if (p == null || p.items.isEmpty) return;
    final reason = await reasonDialog('نقل اللقطات إلى سلة الاستعادة',
        'سيتم نقل ${p.items.length} لقطة إلى السلة بعد التحقق من أن المعاينة والسياسة لم تتغيرا. يمكن فقد إمكانية المقارنة بهذه اللقطات.');
    if (reason == null || p != _plan) return;
    await run(() async {
      setState(() => _plan = null);
      final data = await _request('foundationReportRetention', 'move',
          {'cutoffMs': p.cutoffMs, 'digest': p.digest, 'reason': reason});
      if (data['scope'] != 'institution_report_retention' ||
          data['institutionId'] != institution.text.trim() ||
          data['days'] != _days ||
          data['deleted'] != p.items.length ||
          data['trashed'] != p.items.length) {
        throw const FormatException('retention result');
      }
      if (mounted && same) {
        setState(
            () => message = 'نُقلت ${p.items.length} لقطة إلى سلة الاستعادة.');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _policy;
    final theme = FoundationReportDesign.theme(context);
    return Theme(
        data: theme,
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('جدولة التقارير والاحتفاظ'),
                actions: [
                  IconButton(
                      tooltip: 'مراجعات السياسة',
                      onPressed: busy || !same
                          ? null
                          : () async {
                              await Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          FoundationReportPolicyHistoryScreen(
                                              initialInstitution:
                                                  institution.text.trim(),
                                              initialDays: _days)));
                              if (mounted && same) setState(clearData);
                            },
                      icon: const Icon(Icons.history)),
                  IconButton(
                      tooltip: 'تنبيهات الجدولة',
                      onPressed: busy || !same
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) => FoundationReportAlertsScreen(
                                      initialInstitution:
                                          institution.text.trim(),
                                      initialDays: _days))),
                      icon: const Icon(Icons.notifications_outlined)),
                  IconButton(
                      tooltip: 'سلة التقارير',
                      onPressed: busy || !same
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) => FoundationReportTrashScreen(
                                      initialInstitution:
                                          institution.text.trim(),
                                      initialDays: _days))),
                      icon: const Icon(Icons.restore_from_trash))
                ]),
            body: !same
                ? const Center(child: Text('أعد تسجيل الدخول.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    institutionField(),
                    const SizedBox(height: 12),
                    AcademyDropdownFormField<int>(
                        isExpanded: true,
                        initialValue: _days,
                        decoration:
                            const InputDecoration(labelText: 'فترة التقرير'),
                        items: [
                          for (final d in [7, 30, 90])
                            DropdownMenuItem(value: d, child: Text('$d يومًا'))
                        ],
                        onChanged: busy
                            ? null
                            : (v) => setState(() {
                                  _days = v!;
                                  clearData();
                                })),
                    FilledButton(
                        onPressed: busy ? null : _load,
                        child: const Text('تحميل سياسة الفترة')),
                    if (busy) const LinearProgressIndicator(),
                    if (message != null) Text(message!),
                    if (p != null) ...[
                      FoundationReportScheduleStatusPanel(policy: p),
                      FoundationReportSchedulerMonitorPanel(
                          monitor: _monitor, busy: busy, onLoad: _loadMonitor),
                      FoundationReportClockPanel(
                          minute: _minute,
                          busy: busy,
                          onChange: (v) => setState(() => _minute = v)),
                      OutlinedButton.icon(
                          onPressed: busy || !p.enabled ? null : _runNow,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('طلب تشغيل في أقرب دورة')),
                      FoundationReportSchedulePolicyPanel(
                          policy: p,
                          enabled: _enabled,
                          busy: busy,
                          interval: _interval,
                          retention: _retention,
                          onEnabled: (v) => setState(() => _enabled = v),
                          onInterval: (v) => setState(() => _interval = v),
                          onRetention: (v) => setState(() => _retention = v),
                          onSave: _save),
                      FoundationReportRetentionPanel(
                          plan: _plan,
                          busy: busy,
                          enabled: p.retentionDays > 0,
                          onPreview: _preview,
                          onApply: _apply),
                      FoundationReportScheduleHistoryPanel(
                          items: _runs,
                          loaded: _historyLoaded,
                          busy: busy,
                          hasMore: _next != null,
                          onLoad: () => _history(),
                          onMore: () => _history(more: true))
                    ]
                  ])));
  }
}
