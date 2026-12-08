import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'widgets/academy_snow_scope.dart';
import 'package:flutter/material.dart';

import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Read-only approved internal cohort timetable and the current student's own
/// attendance. Does not create official SIS attendance or exam eligibility.
class AcademyProgramWeekScreen extends StatefulWidget {
  const AcademyProgramWeekScreen(
      {super.key,
      required this.programId,
      required this.cohortId,
      required this.onRequest,
      this.studentUid,
      this.expectedRevision});

  final String programId;
  final String cohortId;
  final String? studentUid;
  final int? expectedRevision;
  final Future<Map<String, dynamic>> Function(
      String action, Map<String, dynamic> values) onRequest;

  @override
  State<AcademyProgramWeekScreen> createState() =>
      _AcademyProgramWeekScreenState();
}

class _AcademyProgramWeekScreenState extends State<AcademyProgramWeekScreen> {
  late DateTime _from;
  Map<String, dynamic>? _data;
  bool _loading = false;
  String? _error;
  int _requestSerial = 0;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    final offset = (today.weekday - DateTime.saturday + 7) % 7;
    _from = DateTime.utc(today.year, today.month, today.day)
        .subtract(Duration(days: offset));
    _load();
  }

  String _date(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static const _days = <String>[
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  Future<void> _load() async {
    final serial = ++_requestSerial;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.onRequest('cohortWeek', {
        'programId': widget.programId,
        'cohortId': widget.cohortId,
        'fromDate': _date(_from),
        if (widget.studentUid != null) 'studentUid': widget.studentUid,
        if (widget.expectedRevision != null)
          'expectedRevision': widget.expectedRevision,
      });
      if (!mounted || serial != _requestSerial) return;
      if (response['scope'] !=
              'approved_internal_cohort_timetable_and_own_attendance_only' ||
          response['readOnly'] != true ||
          response['items'] is! List ||
          response['fromDate'] != _date(_from) ||
          response['cohortId'] != widget.cohortId) {
        throw const FormatException('بيانات الجدول الواردة غير صالحة.');
      }
      setState(() {
        _data = response;
        _error = null;
      });
    } catch (error) {
      if (mounted && serial == _requestSerial) {
        setState(() {
          _data = null;
          _error = 'تعذر قراءة الجدول المعتمد: ${describeError(error)}';
        });
      }
    } finally {
      if (mounted && serial == _requestSerial) setState(() => _loading = false);
    }
  }

  void _move(int weeks) {
    if (_loading) return;
    setState(() => _from = _from.add(Duration(days: weeks * 7)));
    _load();
  }

  static String _clock(Object? minutes) {
    final n = minutes is int ? minutes : -1;
    if (n < 0 || n > 1440) return '—';
    return '${(n ~/ 60).toString().padLeft(2, '0')}:'
        '${(n % 60).toString().padLeft(2, '0')}';
  }

  static String _attendanceLabel(Map<String, dynamic> status) {
    switch (status['state']) {
      case 'approved':
      case 'approved_pending_amendment':
        final name = switch (status['studentStatus']) {
          'present' => 'حاضر',
          'late' => 'متأخر',
          'absent' => 'غائب',
          'excused' => 'بعذر',
          _ => 'غير محدد',
        };
        return status['state'] == 'approved_pending_amendment'
            ? '$name (يوجد تعديل قيد المراجعة)'
            : name;
      case 'unrecorded':
        return 'لم يسجل حضور هذه الحصة بعد';
      case 'not_approved':
        return 'الحضور غير معتمد';
      case 'schedule_changed':
        return 'تغير الجدول بعد اعتماد الحضور';
      case 'not_in_approved_roster':
        return 'لم يكن ضمن كشف الحضور المعتمد';
      default:
        return 'حالة الحضور غير متاحة';
    }
  }

  Widget _session(Map<String, dynamic> row) {
    final attendance = row['attendance'] is Map
        ? Map<String, dynamic>.from(row['attendance'] as Map)
        : <String, dynamic>{};
    final approved = attendance['state'] == 'approved' ||
        attendance['state'] == 'approved_pending_amendment';
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.menu_book_outlined,
                    color: AcademyProgramVisualIdentity.token(
                        context, AcademyProgramVisualIdentity.royalBlue),
                    size: 23),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(row['title']?.toString() ?? 'حصة تعليمية',
                        style: const TextStyle(fontWeight: FontWeight.w800))),
                if (row['rescheduled'] == true)
                  const Chip(
                      avatar: Icon(Icons.update_outlined, size: 16),
                      label: Text('مؤجلة')),
              ]),
              const SizedBox(height: 8),
              Text(
                  '${_clock(row['startMinute'])} – ${_clock(row['endMinute'])}',
                  style: TextStyle(
                      color: AcademyProgramVisualIdentity.token(
                          context, AcademyProgramVisualIdentity.muted))),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(approved ? Icons.verified_outlined : Icons.info_outline,
                    size: 18,
                    color: approved
                        ? AcademyProgramVisualIdentity.green
                        : AcademyProgramVisualIdentity.amber),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(_attendanceLabel(attendance),
                        style: const TextStyle(fontSize: 12))),
              ]),
            ],
          )),
    );
  }

  Widget _dayCard(
      DateTime date, List<Map<String, dynamic>> rows, double width) {
    return SizedBox(
        width: width,
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    CircleAvatar(
                        radius: 19,
                        backgroundColor: AcademyProgramVisualIdentity.token(
                            context, AcademyProgramVisualIdentity.mist),
                        child: Text('${date.day}',
                            style: TextStyle(
                                color: AcademyProgramVisualIdentity.token(
                                    context,
                                    AcademyProgramVisualIdentity.midnight),
                                fontWeight: FontWeight.bold))),
                    const SizedBox(width: 9),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(_days[date.weekday - 1],
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          Text(_date(date),
                              style: TextStyle(
                                  fontSize: 11,
                                  color: AcademyProgramVisualIdentity.token(
                                      context,
                                      AcademyProgramVisualIdentity.muted))),
                        ])),
                    Chip(label: Text('${rows.length} حصة')),
                  ]),
                  if (rows.isEmpty)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        child: Text('لا توجد حصص معتمدة في هذا اليوم.',
                            style: TextStyle(
                                color: AcademyProgramVisualIdentity.token(
                                    context,
                                    AcademyProgramVisualIdentity.muted)))),
                  for (final row in rows) _session(row),
                ],
              )),
        ));
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final items = (_data?['items'] as List? ?? const [])
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    final end = _from.add(const Duration(days: 6));
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AcademyAppBar(
          flexibleSpace: DecoratedBox(
              decoration: BoxDecoration(
                  gradient: AcademyProgramVisualIdentity.navigationFor(
                      Theme.of(context)))),
          title: const Text('جدول البرنامج ومتابعة الحضور'),
          actions: [
            IconButton(
                tooltip: 'تحديث الجدول',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_outlined))
          ],
        ),
        body: DecoratedBox(
          decoration: BoxDecoration(
              gradient: AcademyProgramVisualIdentity.backgroundFor(
                  Theme.of(context))),
          child: Column(children: [
            if (_loading) const LinearProgressIndicator(minHeight: 3),
            Expanded(
                child: LayoutBuilder(
              builder: (context, size) => SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                    child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1150),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                            gradient:
                                AcademyProgramVisualIdentity.navigationFor(
                                    Theme.of(context)),
                            borderRadius:
                                AcademyDesignMetrics.scaled(context, 23)),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.calendar_month_outlined,
                                  color:
                                      AcademyProgramVisualIdentity.brightCyan,
                                  size: 32),
                              const SizedBox(height: 10),
                              const Text('جدول شعبتك المعتمد',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 21)),
                              const SizedBox(height: 4),
                              Text(
                                  _data?['cohortTitle']?.toString() ??
                                      'الشعبة المعتمدة',
                                  style: const TextStyle(
                                      color: Color(0xFFDCF5FF))),
                              const SizedBox(height: 8),
                              const Text(
                                  'يعرض هذا الجدول جلسات القسم المعتمدة '
                                  'وحضور الطالب المحدد فقط. لا يثبت المزامنة '
                                  'مع SIS/LMS ولا يمنح أهلية الاختبارات.',
                                  style: TextStyle(color: Colors.white70)),
                            ]),
                      ),
                      const SizedBox(height: 12),
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 9,
                                  children: [
                                    OutlinedButton.icon(
                                        onPressed:
                                            _loading ? null : () => _move(-1),
                                        icon: const Icon(Icons.chevron_right),
                                        label: const Text('الأسبوع السابق')),
                                    Text('${_date(_from)} — ${_date(end)}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    OutlinedButton.icon(
                                        onPressed:
                                            _loading ? null : () => _move(1),
                                        icon: const Icon(Icons.chevron_left),
                                        label: const Text('الأسبوع التالي')),
                                    if (_data != null)
                                      Text(
                                          'التوقيت: '
                                          '${_data!['timeZone'] ?? 'UTC'}',
                                          style: const TextStyle(fontSize: 12)),
                                  ]))),
                      if (_error != null)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(children: [
                                  Text(_error!,
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error)),
                                  TextButton(
                                      onPressed: _load,
                                      child: const Text('إعادة المحاولة')),
                                ]))),
                      const SizedBox(height: 12),
                      if (_data != null)
                        Builder(builder: (context) {
                          final width = size.maxWidth > 850
                              ? ((size.maxWidth.clamp(0.0, 1150.0) - 56) / 2)
                                  .toDouble()
                              : (size.maxWidth.clamp(0.0, 1150.0) - 32)
                                  .toDouble();
                          return Wrap(spacing: 12, runSpacing: 12, children: [
                            for (var index = 0; index < 7; index++)
                              _dayCard(
                                  _from.add(Duration(days: index)),
                                  items
                                      .where((row) =>
                                          row['date'] ==
                                          _date(
                                              _from.add(Duration(days: index))))
                                      .toList(),
                                  width),
                          ]);
                        }),
                      if (_loading && _data == null)
                        const Center(
                            child: Padding(
                                padding: EdgeInsets.all(35),
                                child: CircularProgressIndicator())),
                    ],
                  ),
                )),
              ),
            )),
          ]),
        ),
      ),
    );
  }
}
