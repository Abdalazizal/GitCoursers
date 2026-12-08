import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../app/widgets/academy_dropdown.dart';
import '../../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import '../../../core/export/safe_csv.dart';
import '../../../app/widgets/horizon_motion_list.dart';
import 'dart:convert';
import 'package:printing/printing.dart';
import '../../../core/calendar/academic_cloud_sync.dart';
import 'package:file_picker/file_picker.dart';
import '../../../core/content/book_pdf_export.dart';
import '../../../core/calendar/calendar_reminder_rules.dart';
import '../../../core/notifications/local_reminders.dart';
import 'package:flutter/material.dart';
import '../../../core/calendar/academic_calendar.dart';
import '../../../core/storage/local_store.dart';

import '../../../core/errors/academy_error_text.dart';

/// V4.39 — an interactive, RTL academic appointments hub embedded in Day Plan.
/// All records are supplied by the existing calendar store; no demo records.
class AcademicAppointmentsHub extends StatefulWidget {
  const AcademicAppointmentsHub(
      {super.key,
      required this.events,
      required this.selectedDate,
      required this.onDateChanged,
      required this.onOpenCalendar,
      required this.onRefresh,
      required this.store});
  final LocalStore store;
  final List<Map<String, dynamic>> events;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateChanged;
  final VoidCallback onOpenCalendar;
  final VoidCallback onRefresh;
  @override
  State<AcademicAppointmentsHub> createState() =>
      _AcademicAppointmentsHubState();
}

class _AcademicAppointmentsHubState extends State<AcademicAppointmentsHub> {
  static const navy = Color(0xFF073A8A);
  static const blue = Color(0xFF087DF4);
  static const cyan = Color(0xFF00CFEF);
  static const violet = Color(0xFF7542F5);
  String filter = 'all';
  String query = '';
  bool showMonth = true;
  final Set<String> enabledTypes = {
    'study',
    'exam',
    'project',
    'meeting',
    'other'
  };
  bool onlyUpcoming = false;
  bool showWeek = true;
  bool showTable = true;
  static const _reminderKey = 'calendar_android_reminders_v404';
  bool _reminderBusy = false;
  AcademicCloudSync? _cloud;
  bool _cloudBusy = false;
  static const _cloudKey = 'academic_cloud_sync_enabled_v443';

  @override
  void initState() {
    super.initState();
    if (widget.store.read(_cloudKey) == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _enableCloud(silent: true);
      });
    }
  }

  @override
  void dispose() {
    _cloud?.stop();
    super.dispose();
  }

  Future<void> _enableCloud({bool silent = false}) async {
    if (_cloudBusy) return;
    setState(() => _cloudBusy = true);
    try {
      final service = AcademicCloudSync(widget.store, widget.onRefresh);
      await service.start();
      _cloud = service;
      await widget.store.write(_cloudKey, '1');
      if (!silent) {
        _message('تم تفعيل المزامنة بين أجهزتك المرتبطة بالحساب الأكاديمي.');
      }
    } catch (e) {
      _message('تعذر تفعيل المزامنة: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _cloudBusy = false);
    }
  }

  Future<void> _cloudSettings() async {
    final enabled = widget.store.read(_cloudKey) == '1';
    final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('مزامنة المواعيد عبر الحساب'),
                content: Text(enabled
                    ? 'المزامنة مفعّلة بين الأجهزة المسجلة بالحساب نفسه. قد تحل نسخة السحابة محل المواعيد المحلية عند الاتصال.'
                    : 'تفعيل المزامنة يرفع المواعيد إلى حسابك السحابي. إذا كانت هناك نسخة سحابية سابقة فستحل محل النسخة المحلية. هذه ليست مزامنة Google Calendar.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, !enabled),
                      child:
                          Text(enabled ? 'إيقاف المزامنة' : 'تفعيل المزامنة'))
                ]));
    if (choice == null || !mounted) return;
    if (choice) {
      await _enableCloud();
    } else {
      await _cloud?.stop();
      _cloud = null;
      await widget.store.write(_cloudKey, '0');
      _message('تم إيقاف المزامنة التلقائية.');
    }
  }

  Future<void> _printDirect() async {
    try {
      final rows = _monthExport;
      if (rows.isEmpty) {
        _message('لا توجد مواعيد للطباعة.');
        return;
      }
      final lines = <String>[
        '# المواعيد الأكاديمية',
        'تقرير شهر ${widget.selectedDate.month}/${widget.selectedDate.year}',
        '',
        for (final e in rows)
          '${e['title']} — ${AcademicCalendar.types['${e['type']}'] ?? 'موعد'}\n'
              '${e['instanceStartUtc'] ?? e['startUtc']} — ${e['instanceEndUtc'] ?? e['endUtc']}\n',
      ];
      final pdf = await BookPdfExport.render(lines.join('\n'));
      await Printing.layoutPdf(
          onLayout: (_) async => pdf, name: 'academic_appointments');
    } catch (e) {
      _message('تعذر فتح نافذة الطباعة: ${describeError(e)}');
    }
  }

  DateTime get _monthStart =>
      DateTime(widget.selectedDate.year, widget.selectedDate.month);
  List<Map<String, dynamic>> _between(DateTime a, DateTime b) =>
      AcademicCalendar.occurrences(widget.events, a, b);
  DateTime? _start(Map<String, dynamic> e) =>
      DateTime.tryParse('${e['instanceStartUtc'] ?? e['startUtc'] ?? ''}')
          ?.toLocal();
  List<Map<String, dynamic>> _visible(List<Map<String, dynamic>> source) =>
      source.where((e) {
        final type = '${e['type'] ?? 'other'}';
        final title = '${e['title'] ?? ''}'.toLowerCase();
        return enabledTypes.contains(type) &&
            (filter == 'all' || type == filter) &&
            title.contains(query.toLowerCase().trim()) &&
            (!onlyUpcoming || (_start(e)?.isAfter(DateTime.now()) ?? false));
      }).toList()
        ..sort((a, b) => (_start(a) ?? DateTime(2100))
            .compareTo(_start(b) ?? DateTime(2100)));

  @override
  Widget build(BuildContext context) {
    final day = DateTime(widget.selectedDate.year, widget.selectedDate.month,
        widget.selectedDate.day);
    final daily = _visible(_between(day, day.add(const Duration(days: 1))));
    final weekStart = day.subtract(Duration(days: (day.weekday + 1) % 7));
    final weekly =
        _visible(_between(weekStart, weekStart.add(const Duration(days: 7))));
    final monthly = _between(_monthStart, DateTime(day.year, day.month + 1));
    final upcoming =
        _between(DateTime.now(), DateTime.now().add(const Duration(days: 7)));
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              gradient: const LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    Color(0xFFE7F7FF),
                    Color(0xFFE7ECFF),
                    Color(0xFFF8FBFF)
                  ]),
              borderRadius: AcademyDesignMetrics.scaled(context, 25),
              border:
                  Border.all(color: cyan.withValues(alpha: .65), width: 1.4),
              boxShadow: [
                BoxShadow(
                    color: blue.withValues(alpha: .12),
                    blurRadius: 22,
                    offset: const Offset(0, 7))
              ]),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                    gradient:
                        const LinearGradient(colors: [navy, blue, violet]),
                    borderRadius: AcademyDesignMetrics.scaled(context, 20)),
                child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      const Icon(Icons.calendar_month_rounded,
                          color: Colors.white, size: 32),
                      const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('المواعيد الأكاديمية',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 21)),
                            Text('تقويمك ومواعيدك في مكان واحد',
                                style: TextStyle(
                                    color: Color(0xFFDCF7FF), fontSize: 12)),
                          ]),
                      OutlinedButton.icon(
                          onPressed: () => _edit(),
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white70)),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('إضافة موعد')),
                    ])),
            const SizedBox(height: 13),
            _navigationTabs(),
            const SizedBox(height: 12),
            HorizonFlow(spacing: 9, runSpacing: 9, children: [
              _stat('هذا الشهر', '${monthly.length}', Icons.event_note_rounded,
                  blue),
              _stat('اليوم', '${daily.length}', Icons.today_rounded, violet),
              _stat(
                  'الأسبوع', '${weekly.length}', Icons.view_week_rounded, cyan),
              _stat('القادمة', '${upcoming.length}',
                  Icons.notifications_active_outlined, const Color(0xFF08A968)),
            ]),
            const SizedBox(height: 14),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                    hintText: 'ابحث عن موعد أو محاضرة أو اختبار',
                    prefixIcon: const Icon(Icons.search_rounded, color: blue),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                        borderRadius: AcademyDesignMetrics.scaled(context, 15),
                        borderSide: BorderSide.none))),
            const SizedBox(height: 10),
            _typeFilters(),
            const SizedBox(height: 10),
            SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _chip('الكل', 'all'),
                  _chip('المذاكرة', 'study'),
                  _chip('الاختبارات', 'exam'),
                  _chip('المشاريع', 'project'),
                  _chip('الاجتماعات', 'meeting'),
                  _chip('أخرى', 'other'),
                ])),
            const SizedBox(height: 12),
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: () => setState(() => showMonth = !showMonth),
                  icon: Icon(showMonth
                      ? Icons.expand_less_rounded
                      : Icons.calendar_month_rounded),
                  label: Text(showMonth ? 'إخفاء التقويم' : 'إظهار التقويم')),
              OutlinedButton.icon(
                  onPressed: widget.onRefresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('تحديث')),
              OutlinedButton.icon(
                  onPressed: widget.onOpenCalendar,
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('إدارة المواعيد')),
            ]),
            if (showMonth) ...[const SizedBox(height: 12), _calendar(monthly)],
            const SizedBox(height: 10),
            _quickActions(),
            const SizedBox(height: 8),
            _advancedActions(),
            const SizedBox(height: 14),
            _section('الجدول الزمني لليوم', Icons.schedule_rounded, daily),
            const SizedBox(height: 12),
            _section('مواعيد الأسبوع', Icons.date_range_rounded, weekly),
            if (showWeek) ...[
              const SizedBox(height: 12),
              _weekGrid(weekStart, weekly)
            ],
            if (showTable) ...[
              const SizedBox(height: 12),
              _appointmentsTable(_visible(monthly))
            ],
            const SizedBox(height: 10),
            FilledButton.icon(
                onPressed: widget.onOpenCalendar,
                style: FilledButton.styleFrom(
                    backgroundColor: violet,
                    padding: const EdgeInsets.symmetric(vertical: 15)),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('فتح التقويم الأكاديمي الكامل')),
          ]),
        ));
  }

  Widget _navigationTabs() => Wrap(spacing: 7, runSpacing: 7, children: [
        _tab('خطة اليوم', Icons.today,
            () => widget.onDateChanged(DateTime.now())),
        _tab('المواعيد الأكاديمية', Icons.event_available, () {}),
        _tab('التقويم', Icons.calendar_month,
            () => setState(() => showMonth = !showMonth)),
        _tab('الجدول الأسبوعي', Icons.view_week,
            () => setState(() => showWeek = !showWeek)),
        _tab('قائمة المواعيد', Icons.table_rows,
            () => setState(() => showTable = !showTable)),
      ]);

  Widget _tab(String label, IconData icon, VoidCallback action) =>
      OutlinedButton.icon(
          onPressed: action,
          icon: Icon(icon, size: 18),
          label: Text(label),
          style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: navy,
              side: const BorderSide(color: Color(0xFF9AD9FF)),
              shape: RoundedRectangleBorder(
                  borderRadius: AcademyDesignMetrics.scaled(context, 14))));

  Widget _typeFilters() => Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .84),
          borderRadius: AcademyDesignMetrics.scaled(context, 16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.filter_alt_outlined, color: blue),
          SizedBox(width: 8),
          Text('فلترة وعرض المواعيد',
              style: TextStyle(fontWeight: FontWeight.w900, color: navy))
        ]),
        Wrap(spacing: 3, runSpacing: 0, children: [
          for (final entry in AcademicCalendar.types.entries)
            FilterChip(
                label: Text(entry.value),
                selected: enabledTypes.contains(entry.key),
                onSelected: (on) => setState(() {
                      if (on) {
                        enabledTypes.add(entry.key);
                      } else {
                        enabledTypes.remove(entry.key);
                      }
                    })),
          FilterChip(
              label: const Text('القادمة فقط'),
              selected: onlyUpcoming,
              onSelected: (v) => setState(() => onlyUpcoming = v)),
        ]),
      ]));

  Widget _quickActions() => HorizonFlow(spacing: 8, runSpacing: 7, children: [
        FilledButton.icon(
            onPressed: _busy ? null : () => _edit(),
            style: FilledButton.styleFrom(backgroundColor: violet),
            icon: const Icon(Icons.add),
            label: const Text('إضافة موعد')),
        OutlinedButton.icon(
            onPressed: widget.onRefresh,
            icon: const Icon(Icons.sync),
            label: const Text('تحديث المواعيد')),
        OutlinedButton.icon(
            onPressed: () => setState(() {
                  showMonth = true;
                  showWeek = true;
                  showTable = true;
                }),
            icon: const Icon(Icons.dashboard_customize),
            label: const Text('إظهار كل العروض')),
        OutlinedButton.icon(
            onPressed: () => _showSummary(),
            icon: const Icon(Icons.summarize_outlined),
            label: const Text('ملخص المواعيد')),
      ]);

  Widget _advancedActions() =>
      HorizonFlow(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
            onPressed: _busy ? null : () => _export('ics'),
            icon: const Icon(Icons.sync_alt),
            label: const Text('مزامنة التقويم (ICS)')),
        OutlinedButton.icon(
            onPressed: _busy ? null : () => _export('csv'),
            icon: const Icon(Icons.file_download_outlined),
            label: const Text('تصدير CSV')),
        OutlinedButton.icon(
            onPressed: _busy ? null : () => _export('pdf'),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('PDF للطباعة')),
        OutlinedButton.icon(
            onPressed: _busy ? null : _printDirect,
            icon: const Icon(Icons.print_rounded),
            label: const Text('طباعة مباشرة')),
        OutlinedButton.icon(
            onPressed: _cloudBusy ? null : _cloudSettings,
            icon: const Icon(Icons.cloud_sync_rounded),
            label: const Text('مزامنة الأجهزة')),
        OutlinedButton.icon(
            onPressed: _reminderBusy ? null : _reminderSettings,
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('تذكيرات الهاتف')),
      ]);

  List<Map<String, dynamic>> get _monthExport {
    final start = _monthStart;
    return _visible(_between(start, DateTime(start.year, start.month + 1)));
  }

  String _csvField(Object? value) => SafeCsv.cell(value);

  Future<void> _export(String format) async {
    try {
      final rows = _monthExport;
      if (rows.isEmpty) {
        _message('لا توجد مواعيد مطابقة للتصدير في الشهر المحدد.');
        return;
      }
      late Uint8List bytes;
      late String extension;
      if (format == 'ics') {
        // iCalendar is the supported cross-app synchronization format.
        // Export the canonical records, not expanded occurrences with duplicate IDs.
        final ids = rows.map((e) => e['id']).toSet();
        bytes = Uint8List.fromList(utf8.encode(AcademicCalendar.toIcs(
            widget.events.where((e) => ids.contains(e['id'])).toList())));
        extension = 'ics';
      } else if (format == 'csv') {
        final lines = <String>[
          [
            'العنوان',
            'النوع',
            'البداية',
            'النهاية',
            'الحالة',
            'الأولوية',
            'الملاحظات'
          ].map(_csvField).join(','),
          for (final e in rows)
            [
              e['title'],
              AcademicCalendar.types['${e['type']}'],
              e['instanceStartUtc'] ?? e['startUtc'],
              e['instanceEndUtc'] ?? e['endUtc'],
              AcademicCalendar.statuses['${e['status']}'],
              e['priority'],
              e['notes']
            ].map(_csvField).join(','),
        ];
        bytes = Uint8List.fromList(utf8.encode('\uFEFF${lines.join('\r\n')}'));
        extension = 'csv';
      } else {
        final lines = <String>[
          '# المواعيد الأكاديمية',
          'تقرير شهر ${widget.selectedDate.month}/${widget.selectedDate.year}',
          '',
          for (final e in rows)
            '${e['title']} — ${AcademicCalendar.types['${e['type']}'] ?? 'موعد'}\n'
                '${e['instanceStartUtc'] ?? e['startUtc']} — ${e['instanceEndUtc'] ?? e['endUtc']}\n'
                '${AcademicCalendar.statuses['${e['status']}'] ?? ''}\n',
        ];
        bytes = await BookPdfExport.render(lines.join('\n'));
        extension = 'pdf';
      }
      final result = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ المواعيد الأكاديمية',
          fileName:
              'academic_appointments_${widget.selectedDate.year}_${widget.selectedDate.month}.$extension',
          type: FileType.custom,
          allowedExtensions: [extension],
          bytes: bytes);
      if (!mounted) return;
      _message(result == null
          ? 'أُلغيت عملية التصدير.'
          : 'تم تصدير ملف $extension بنجاح.');
    } catch (e) {
      _message('تعذر تصدير الملف: ${describeError(e)}');
    }
  }

  Future<void> _reminderSettings() async {
    if (_reminderBusy) return;
    final enabled = widget.store.read(_reminderKey) == '1';
    final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تذكيرات المواعيد'),
                content:
                    Text('تنبيهات Android: ${enabled ? 'مفعّلة' : 'متوقفة'}\n'
                        'يمكن اختيار حتى ثلاثة تنبيهات مختلفة لكل موعد. '
                        'تفعيل تنبيهات الجهاز متاح على Android فقط.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, !enabled),
                      child:
                          Text(enabled ? 'إيقاف التنبيهات' : 'تفعيل التنبيهات'))
                ]));
    if (choice == null || !mounted) return;
    if (choice && !LocalReminders.instance.supported) {
      _message('تنبيهات النظام غير مدعومة على هذا الجهاز.');
      return;
    }
    setState(() => _reminderBusy = true);
    try {
      await LocalReminders.instance
          .syncCalendarReminders(widget.events, enabled: choice);
      await widget.store.write(_reminderKey, choice ? '1' : '0');
      _message(
          choice ? 'تمت جدولة تذكيرات Android.' : 'تم إيقاف تذكيرات Android.');
    } catch (e) {
      _message('تعذر تحديث التذكيرات: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _reminderBusy = false);
    }
  }

  void _showSummary() {
    final from = DateTime(widget.selectedDate.year, widget.selectedDate.month);
    final entries =
        _visible(_between(from, DateTime(from.year, from.month + 1)));
    showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('ملخص المواعيد لهذا الشهر'),
                content: Text('إجمالي المواعيد المعروضة: ${entries.length}\n'
                    '${AcademicCalendar.types.entries.map((e) => '${e.value}: ${entries.where((x) => x['type'] == e.key).length}').join('\n')}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  Widget _weekGrid(DateTime start, List<Map<String, dynamic>> entries) {
    const days = [
      'السبت',
      'الأحد',
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة'
    ];
    return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .94),
            borderRadius: AcademyDesignMetrics.scaled(context, 18)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('الجدول الأسبوعي',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w900, color: navy)),
          const SizedBox(height: 9),
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                  width: 700,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < 7; i++)
                          Expanded(
                              child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  child: Column(children: [
                                    Text(
                                        '${days[i]} ${start.add(Duration(days: i)).day}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: navy,
                                            fontSize: 11)),
                                    const SizedBox(height: 6),
                                    for (final e in entries.where((e) {
                                      final d = _start(e);
                                      final day = start.add(Duration(days: i));
                                      return d != null &&
                                          d.year == day.year &&
                                          d.month == day.month &&
                                          d.day == day.day;
                                    }).take(8))
                                      InkWell(
                                          onTap: () => _edit(e),
                                          child: Container(
                                              width: double.infinity,
                                              margin: const EdgeInsets.only(
                                                  bottom: 5),
                                              padding: const EdgeInsets.all(7),
                                              decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFD6ECFF),
                                                  borderRadius:
                                                      AcademyDesignMetrics
                                                          .scaled(context, 8)),
                                              child:
                                                  Text('${e['title']}',
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          fontSize: 10,
                                                          color: navy,
                                                          fontWeight: FontWeight
                                                              .w700)))),
                                  ]))),
                      ]))),
        ]));
  }

  Widget _appointmentsTable(List<Map<String, dynamic>> entries) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .94),
          borderRadius: AcademyDesignMetrics.scaled(context, 18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(
              child: Text('قائمة المواعيد الأكاديمية',
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w900, color: navy))),
          Text('${entries.length} موعد', style: const TextStyle(color: violet))
        ]),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          const HorizonInlineEmpty('لا توجد مواعيد مطابقة في هذا الشهر.'),
        if (entries.isNotEmpty)
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                  headingRowColor:
                      WidgetStateProperty.all(const Color(0xFFD5EAFF)),
                  columns: const [
                    DataColumn(label: Text('العنوان')),
                    DataColumn(label: Text('النوع')),
                    DataColumn(label: Text('التاريخ')),
                    DataColumn(label: Text('الوقت')),
                    DataColumn(label: Text('الحالة')),
                    DataColumn(label: Text('الإجراءات'))
                  ],
                  rows: [
                    for (final e in entries.take(60))
                      DataRow(cells: [
                        DataCell(ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 210),
                            child: Text('${e['title']}',
                                maxLines: 2, overflow: TextOverflow.ellipsis))),
                        DataCell(Text(
                            AcademicCalendar.types['${e['type']}'] ?? 'موعد')),
                        DataCell(Text(_start(e) == null
                            ? '—'
                            : '${_start(e)!.day}/${_start(e)!.month}/${_start(e)!.year}')),
                        DataCell(Text(_start(e) == null
                            ? '—'
                            : '${_start(e)!.hour.toString().padLeft(2, '0')}:${_start(e)!.minute.toString().padLeft(2, '0')}')),
                        DataCell(Text(
                            AcademicCalendar.statuses['${e['status']}'] ??
                                'قادم')),
                        DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                              tooltip: 'تعديل',
                              onPressed: () => _edit(e),
                              icon: const Icon(Icons.edit, color: blue)),
                          IconButton(
                              tooltip: 'حذف',
                              onPressed: () => _delete(e),
                              icon: Icon(Icons.delete_outline,
                                  color: Theme.of(context).colorScheme.error)),
                          IconButton(
                              tooltip: 'إنجاز',
                              onPressed: () => _status(e, 'done'),
                              icon: const Icon(Icons.check_circle_outline,
                                  color: Colors.green)),
                        ])),
                      ])
                  ])),
        if (entries.length > 60)
          const Text(
              'يُعرض أول 60 موعدًا؛ استخدم البحث والفلاتر لتضييق النتائج.'),
      ]));

  Widget _stat(String title, String value, IconData icon, Color color) =>
      Container(
          constraints: const BoxConstraints(minWidth: 125),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .91),
              borderRadius: AcademyDesignMetrics.scaled(context, 16),
              border: Border.all(color: color.withValues(alpha: .27))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: color),
            const SizedBox(width: 9),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value,
                  style: const TextStyle(
                      color: navy, fontSize: 20, fontWeight: FontWeight.w900)),
              Text(title, style: const TextStyle(color: navy, fontSize: 11)),
            ]),
          ]));

  Widget _chip(String label, String id) => Padding(
      padding: const EdgeInsets.only(left: 7),
      child: ChoiceChip(
          label: Text(label),
          selected: filter == id,
          selectedColor: const Color(0xFFBCEFFF),
          onSelected: (_) => setState(() => filter = id)));

  Widget _calendar(List<Map<String, dynamic>> monthItems) {
    final first = _monthStart;
    final leading = (first.weekday + 1) % 7;
    final days = DateTime(first.year, first.month + 1, 0).day;
    final marked = <int>{};
    for (final item in monthItems) {
      final start = _start(item);
      if (start != null &&
          start.year == first.year &&
          start.month == first.month) {
        marked.add(start.day);
      }
    }
    const weekdays = [
      'السبت',
      'الأحد',
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة'
    ];
    return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .88),
            borderRadius: AcademyDesignMetrics.scaled(context, 20)),
        child: Column(children: [
          Row(children: [
            IconButton(
                tooltip: 'الشهر السابق',
                onPressed: () => widget
                    .onDateChanged(DateTime(first.year, first.month - 1, 1)),
                icon: const Icon(Icons.chevron_right_rounded, color: blue)),
            Expanded(
                child: Text('${first.month}/${first.year}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: navy,
                        fontWeight: FontWeight.w900,
                        fontSize: 17))),
            IconButton(
                tooltip: 'الشهر التالي',
                onPressed: () => widget
                    .onDateChanged(DateTime(first.year, first.month + 1, 1)),
                icon: const Icon(Icons.chevron_left_rounded, color: blue)),
          ]),
          Row(children: [
            for (final name in weekdays)
              Expanded(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: navy)))
          ]),
          const SizedBox(height: 6),
          LayoutBuilder(
              builder: (context, constraints) => GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      childAspectRatio: 1.3,
                      mainAxisSpacing: 3,
                      crossAxisSpacing: 3),
                  itemCount: leading + days,
                  itemBuilder: (context, index) {
                    if (index < leading) return const SizedBox.shrink();
                    final number = index - leading + 1;
                    final selected = number == widget.selectedDate.day &&
                        first.month == widget.selectedDate.month;
                    return InkWell(
                        onTap: () => widget.onDateChanged(
                            DateTime(first.year, first.month, number)),
                        borderRadius: AcademyDesignMetrics.scaled(context, 10),
                        child: Container(
                            decoration: BoxDecoration(
                                color:
                                    selected ? blue : const Color(0xFFF0F7FF),
                                borderRadius:
                                    AcademyDesignMetrics.scaled(context, 10)),
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text('$number',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color:
                                              selected ? Colors.white : navy)),
                                  if (marked.contains(number))
                                    Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                            color: selected
                                                ? Colors.white
                                                : violet,
                                            shape: BoxShape.circle)),
                                ])));
                  })),
        ]));
  }

  Widget _section(
          String title, IconData icon, List<Map<String, dynamic>> entries) =>
      Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .90),
              borderRadius: AcademyDesignMetrics.scaled(context, 18)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icon, color: blue),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          color: navy,
                          fontWeight: FontWeight.w900,
                          fontSize: 16))),
              Text('${entries.length}',
                  style: const TextStyle(
                      color: violet, fontWeight: FontWeight.bold))
            ]),
            const SizedBox(height: 8),
            if (entries.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text('لا توجد مواعيد مطابقة في هذه الفترة.',
                      style: TextStyle(color: navy))),
            for (final e in entries.take(12)) _appointment(e),
            if (entries.length > 12)
              TextButton(
                  onPressed: widget.onOpenCalendar,
                  child: Text('عرض جميع المواعيد (${entries.length})')),
          ]));

  Widget _appointment(Map<String, dynamic> e) {
    final date = _start(e);
    final kind = AcademicCalendar.types['${e['type']}'] ?? 'موعد';
    final color = e['type'] == 'exam'
        ? violet
        : e['type'] == 'meeting'
            ? const Color(0xFFEE9A14)
            : blue;
    final hour = date == null
        ? '—'
        : '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
            color: color.withValues(alpha: .075),
            borderRadius: AcademyDesignMetrics.scaled(context, 12),
            child: ListTile(
                dense: true,
                onTap: () => _edit(e),
                leading: CircleAvatar(
                    backgroundColor: color.withValues(alpha: .16),
                    child: Icon(Icons.event_available_rounded, color: color)),
                title: Text('${e['title'] ?? 'موعد أكاديمي'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: navy, fontWeight: FontWeight.w800)),
                subtitle: Text(
                    '$kind • ${date?.day ?? '—'}/${date?.month ?? '—'} • $hour'),
                trailing: PopupMenuButton<String>(
                    tooltip: 'إجراءات الموعد',
                    onSelected: (action) {
                      if (action == 'edit') _edit(e);
                      if (action == 'delete') _delete(e);
                      if (action == 'done') _status(e, 'done');
                    },
                    itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'edit', child: Text('تعديل الموعد')),
                          PopupMenuItem(
                              value: 'done', child: Text('تحديد كمنجز')),
                          PopupMenuItem(
                              value: 'delete', child: Text('حذف الموعد')),
                        ]))));
  }

  bool _busy = false;

  void _message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> _commit(
      List<Map<String, dynamic>> Function(List<Map<String, dynamic>>)
          change) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final raw = widget.store.read(AcademicCalendar.key);
      final current = widget.store.readRecords(AcademicCalendar.key);
      final existingErrors = AcademicCalendar.validate(current);
      if (existingErrors.isNotEmpty) {
        throw FormatException(existingErrors.first);
      }
      final next = change(current);
      final errors = AcademicCalendar.validate(next);
      if (errors.isNotEmpty) throw FormatException(errors.first);
      await widget.store.writeRecordsBatch({AcademicCalendar.key: next},
          expectedRaw: {AcademicCalendar.key: raw});
      widget.onRefresh();
      if (widget.store.read(_cloudKey) == '1' && _cloud != null) {
        try {
          await _cloud!.push();
        } catch (e) {
          _message(
              'حُفظ الموعد محلياً، لكن فشلت المزامنة السحابية: ${describeError(e)}');
        }
      }
      if (widget.store.read(_reminderKey) == '1' &&
          LocalReminders.instance.supported) {
        try {
          await LocalReminders.instance
              .syncCalendarReminders(next, enabled: true);
        } catch (e) {
          _message(
              'حُفظ الموعد، لكن تعذرت مزامنة التذكيرات: ${describeError(e)}');
        }
      }
      _message('تم حفظ التغييرات بنجاح');
    } catch (e) {
      _message('لم يتم الحفظ، ولم تُستبدل البيانات: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _status(Map<String, dynamic> item, String status) async {
    final id = item['id'];
    await _commit((rows) => [
          for (final row in rows)
            if (row['id'] == id)
              {
                ...row,
                'status': status,
                'updatedAt': DateTime.now().toUtc().toIso8601String()
              }
            else
              row
        ]);
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حذف الموعد'),
                content: Text(
                    'هل تريد حذف «${item['title']}»؟ سيتم حذف جميع تكرارات هذا الموعد.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (confirm != true) return;
    await _commit((rows) => rows.where((e) => e['id'] != item['id']).toList());
  }

  Future<void> _edit([Map<String, dynamic>? occurrence]) async {
    if (_busy) return;
    final id = occurrence?['id'];
    final source = id == null
        ? null
        : widget.events.where((e) => e['id'] == id).firstOrNull;
    final title = TextEditingController(text: '${source?['title'] ?? ''}');
    final notes = TextEditingController(text: '${source?['notes'] ?? ''}');
    var start = source == null
        ? DateTime(widget.selectedDate.year, widget.selectedDate.month,
            widget.selectedDate.day, 9)
        : DateTime.parse(source['startUtc'] as String).toLocal();
    var end = source == null
        ? start.add(const Duration(hours: 1))
        : DateTime.parse(source['endUtc'] as String).toLocal();
    var type = '${source?['type'] ?? 'study'}';
    var repeat = '${source?['repeat'] ?? 'none'}';
    var priority = '${source?['priority'] ?? 'normal'}';
    var mode = '${source?['meetingMode'] ?? 'none'}';
    final reminders = <int>{
      ...((source?['reminderMinutes'] as List?) ?? []).whereType<int>()
    };
    String? error;
    String format(DateTime date) =>
        '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [title, notes],
            child: StatefulBuilder(
                builder: (ctx, update) => Directionality(
                    textDirection: TextDirection.rtl,
                    child: AlertDialog(
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              AcademyDesignMetrics.scaled(context, 22)),
                      title: Text(source == null
                          ? 'إضافة موعد أكاديمي'
                          : 'تعديل الموعد الأكاديمي'),
                      content: SizedBox(
                          width: 520,
                          child: SingleChildScrollView(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                TextField(
                                    controller: title,
                                    maxLength: 180,
                                    decoration: const InputDecoration(
                                        labelText: 'عنوان الموعد *',
                                        prefixIcon: Icon(Icons.title))),
                                const SizedBox(height: 8),
                                AcademyDropdownFormField<String>(
                                    isExpanded: true,
                                    initialValue: type,
                                    decoration: const InputDecoration(
                                        labelText: 'نوع الموعد'),
                                    items: [
                                      for (final e
                                          in AcademicCalendar.types.entries)
                                        DropdownMenuItem(
                                            value: e.key, child: Text(e.value))
                                    ],
                                    onChanged: (v) =>
                                        update(() => type = v ?? type)),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                    onPressed: () async {
                                      final day = await showDatePicker(
                                          context: ctx,
                                          initialDate: start,
                                          firstDate: DateTime(2000),
                                          lastDate: DateTime(2100));
                                      if (day == null || !ctx.mounted) return;
                                      final time = await horizonShowTimePicker(
                                          context: ctx,
                                          initialTime:
                                              TimeOfDay.fromDateTime(start));
                                      if (time != null) {
                                        update(() {
                                          final duration =
                                              end.difference(start);
                                          start = DateTime(day.year, day.month,
                                              day.day, time.hour, time.minute);
                                          end = start.add(duration);
                                        });
                                      }
                                    },
                                    icon: const Icon(Icons.event),
                                    label: Text('البداية: ${format(start)}')),
                                OutlinedButton.icon(
                                    onPressed: () async {
                                      final day = await showDatePicker(
                                          context: ctx,
                                          initialDate: end,
                                          firstDate: DateTime(2000),
                                          lastDate: DateTime(2100));
                                      if (day == null || !ctx.mounted) return;
                                      final time = await horizonShowTimePicker(
                                          context: ctx,
                                          initialTime:
                                              TimeOfDay.fromDateTime(end));
                                      if (time != null) {
                                        update(() => end = DateTime(
                                            day.year,
                                            day.month,
                                            day.day,
                                            time.hour,
                                            time.minute));
                                      }
                                    },
                                    icon: const Icon(Icons.schedule),
                                    label: Text('النهاية: ${format(end)}')),
                                AcademyDropdownFormField<String>(
                                    isExpanded: true,
                                    initialValue: repeat,
                                    decoration: const InputDecoration(
                                        labelText: 'التكرار'),
                                    items: [
                                      for (final e
                                          in AcademicCalendar.repeats.entries)
                                        DropdownMenuItem(
                                            value: e.key, child: Text(e.value))
                                    ],
                                    onChanged: (v) =>
                                        update(() => repeat = v ?? repeat)),
                                AcademyDropdownFormField<String>(
                                    isExpanded: true,
                                    initialValue: priority,
                                    decoration: const InputDecoration(
                                        labelText: 'الأولوية'),
                                    items: [
                                      for (final e in AcademicCalendar
                                          .priorities.entries)
                                        DropdownMenuItem(
                                            value: e.key, child: Text(e.value))
                                    ],
                                    onChanged: (v) =>
                                        update(() => priority = v ?? priority)),
                                AcademyDropdownFormField<String>(
                                    isExpanded: true,
                                    initialValue: mode,
                                    decoration: const InputDecoration(
                                        labelText: 'طريقة الحضور'),
                                    items: [
                                      for (final e in AcademicCalendar
                                          .meetingModes.entries)
                                        DropdownMenuItem(
                                            value: e.key, child: Text(e.value))
                                    ],
                                    onChanged: (v) =>
                                        update(() => mode = v ?? mode)),
                                const SizedBox(height: 8),
                                const Text('التذكيرات (حتى ثلاثة)',
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold)),
                                Wrap(spacing: 6, runSpacing: 4, children: [
                                  for (final entry
                                      in CalendarReminderRules.choices.entries)
                                    FilterChip(
                                        label: Text(entry.value),
                                        selected: reminders.contains(entry.key),
                                        onSelected: (selected) => update(() {
                                              if (selected &&
                                                  reminders.length < 3) {
                                                reminders.add(entry.key);
                                              }
                                              if (!selected) {
                                                reminders.remove(entry.key);
                                              }
                                            })),
                                ]),
                                TextField(
                                    controller: notes,
                                    maxLength: 3000,
                                    maxLines: 3,
                                    decoration: const InputDecoration(
                                        labelText: 'الملاحظات والتفاصيل')),
                                if (error != null)
                                  Text(error!,
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error)),
                              ]))),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إلغاء')),
                        FilledButton(
                            onPressed: () {
                              if (title.text.trim().isEmpty ||
                                  !end.isAfter(start) ||
                                  end.difference(start) >
                                      const Duration(days: 7)) {
                                update(() => error =
                                    'أدخل عنواناً صحيحاً، واجعل النهاية بعد البداية بمدة لا تتجاوز 7 أيام.');
                                return;
                              }
                              Navigator.pop(ctx, {
                                'title': title.text.trim(),
                                'notes': notes.text.trim(),
                                'start': start,
                                'end': end,
                                'type': type,
                                'repeat': repeat,
                                'priority': priority,
                                'meetingMode': mode,
                                'reminderMinutes': reminders.toList()..sort()
                              });
                            },
                            child: const Text('حفظ الموعد'))
                      ],
                    )))));
    title.dispose();
    notes.dispose();
    if (result == null) return;
    await _commit((rows) {
      final existing = source;
      final updated = existing == null
          ? AcademicCalendar.create(
              id: 'appointment_${DateTime.now().microsecondsSinceEpoch}',
              title: result['title'] as String,
              startsAt: result['start'] as DateTime,
              endsAt: result['end'] as DateTime,
              type: result['type'] as String,
              repeat: result['repeat'] as String,
              priority: result['priority'] as String,
              meetingMode: result['meetingMode'] as String,
              notes: result['notes'] as String,
              reminderMinutes: result['reminderMinutes'] as List<int>)
          : {
              ...AcademicCalendar.reschedule(existing,
                  result['start'] as DateTime, result['end'] as DateTime),
              'title': result['title'],
              'type': result['type'],
              'repeat': result['repeat'],
              'priority': result['priority'],
              'meetingMode': result['meetingMode'],
              'notes': result['notes'],
              'reminderMinutes': result['reminderMinutes'],
              'untilUtc':
                  result['repeat'] == 'none' ? null : existing['untilUtc']
            };
      return [
        for (final row in rows)
          if (row['id'] == id) updated else row,
        if (existing == null) updated
      ];
    });
  }
}
