import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_action_toolbar.dart';
import '../../app/widgets/academy_filter_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/services.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'widgets/calendar_pro_ui.dart';
import 'widgets/calendar_view_controls.dart';
import 'widgets/calendar_insight_strip.dart';
import 'widgets/calendar_reminder_strip.dart';
import 'widgets/calendar_date_shortcuts.dart';
import '../notifications/notification_center.dart';
import '../../core/calendar/calendar_view_preferences.dart';
import '../../core/calendar/academic_calendar.dart';
import '../../core/calendar/calendar_reminder_rules.dart';
import '../../core/calendar/calendar_attachments.dart';
import '../library/local_files_screen.dart';
import '../../core/notifications/local_reminders.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// A real offline timetable: UTC events, bounded recurrence, conflict check,
/// safe rescheduling history and interoperable iCalendar export (clipboard).
class AcademicCalendarScreen extends StatefulWidget {
  const AcademicCalendarScreen(
      {super.key, required this.store, this.initialTab = 0});
  final LocalStore store;
  final int initialTab;
  @override
  State<AcademicCalendarScreen> createState() => _AcademicCalendarScreenState();
}

class _AcademicCalendarScreenState extends State<AcademicCalendarScreen> {
  static const tabs = [
    'اليوم',
    'الأسبوع',
    'الشهر',
    'الخطط',
    'المواعيد',
    'تسليم المشاريع',
    'الاختبارات',
    'التكرار',
    'إعادة الجدولة',
    'المنطقة الزمنية'
  ];
  late int tab = widget.initialTab.clamp(0, 9).toInt();
  List<Map<String, dynamic>> events = [];
  // Recurring-event expansion is expensive with large offline calendars.
  // Keep only a handful of date windows until the event collection changes.
  final Map<String, List<Map<String, dynamic>>> _occurrenceCache = {};

  List<Map<String, dynamic>> _occurrences(DateTime start, DateTime end) {
    final key =
        '${start.toUtc().toIso8601String()}|${end.toUtc().toIso8601String()}';
    final cached = _occurrenceCache[key];
    if (cached != null) return cached;
    final expanded = AcademicCalendar.occurrences(events, start, end);
    // Avoid retaining huge repeated-event windows when a catalogue is large.
    if (expanded.length <= 5000) {
      if (_occurrenceCache.length >= 4) {
        _occurrenceCache.remove(_occurrenceCache.keys.first);
      }
      _occurrenceCache[key] = expanded;
    }
    return expanded;
  }

  String? raw, readError;
  DateTime? _lastCalendarReload;
  int _lastCalendarReloadCount = 0;
  DateTime anchor = DateTime.now();
  String query = '';
  String type = 'all';
  String priorityFilter = 'all';
  String meetingFilter = 'all';
  bool archived = false, busy = false;
  bool advancedViews = false;
  static const _calendarMiniMapKey = 'calendar_show_month_map_v400';
  CalendarViewPreferences _view = const CalendarViewPreferences();
  bool showMiniMap = true;
  bool _displayBusy = false;
  bool _showViewControls = false;
  static const _androidReminderKey = 'calendar_android_reminders_v404';
  bool _androidReminders = false, _reminderBusy = false;
  Timer? _searchDelay;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchDelay?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    try {
      _androidReminders = widget.store.read(_androidReminderKey) == '1';
      final saved = widget.store.read(CalendarViewPreferences.key);
      _view = CalendarViewPreferences.decode(saved);
      // Respect earlier calendar settings until a user explicitly saves v403.
      if (saved == null && widget.store.read(_calendarMiniMapKey) == '0') {
        _view = _view.copyWith(showMiniMap: false);
      }
      if (widget.initialTab == 0) tab = _view.initialTab;
      showMiniMap = _view.showMiniMap;
    } catch (_) {
      _view = const CalendarViewPreferences();
    }
    _load();
  }

  Future<void> _changeView(CalendarViewPreferences value) async {
    if (_displayBusy) return;
    final previous = _view;
    setState(() {
      _view = value;
      showMiniMap = value.showMiniMap;
      _displayBusy = true;
    });
    try {
      await widget.store.write(CalendarViewPreferences.key, value.encode());
    } catch (_) {
      if (mounted) {
        setState(() {
          _view = previous;
          showMiniMap = previous.showMiniMap;
        });
      }
      _notice('تعذر حفظ شكل التقويم؛ لم تُمس سجلات المواعيد.');
    } finally {
      if (mounted) setState(() => _displayBusy = false);
    }
  }

  Future<void> _toggleAndroidReminders() async {
    if (_reminderBusy || readError != null) return;
    final next = !_androidReminders;
    setState(() => _reminderBusy = true);
    try {
      if (next && !LocalReminders.instance.supported) {
        _notice(
            'إشعارات النظام متاحة على Android فقط؛ تنبيهات التقويم الداخلية متاحة عبر مركز التنبيهات.');
        return;
      }
      await LocalReminders.instance
          .syncCalendarReminders(events, enabled: next);
      await widget.store.write(_androidReminderKey, next ? '1' : '0');
      if (mounted) {
        setState(() => _androidReminders = next);
        _notice(next
            ? 'تم تفعيل تنبيهات التقويم على Android للمواعيد القادمة.'
            : 'تم إيقاف تنبيهات التقويم الخاصة بالتطبيق.');
      }
    } catch (e) {
      _notice('تعذر تحديث تنبيهات الهاتف: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _reminderBusy = false);
    }
  }

  /// Optional native scheduling must never roll back a successfully saved
  /// calendar event. Failure is surfaced without claiming notification delivery.
  Future<void> _syncRemindersAfterSave() async {
    if (!_androidReminders || !LocalReminders.instance.supported) return;
    try {
      await LocalReminders.instance
          .syncCalendarReminders(events, enabled: true);
    } catch (e) {
      _notice(
          'تم حفظ الموعد، لكن تعذرت مزامنة تنبيه الهاتف: ${describeError(e)}');
    }
  }

  Future<void> _toggleMiniMap() =>
      _changeView(_view.copyWith(showMiniMap: !showMiniMap));

  void _searchChanged(String value) {
    _searchDelay?.cancel();
    _searchDelay = Timer(const Duration(milliseconds: 210), () {
      if (mounted && query != value) setState(() => query = value);
    });
  }

  Future<void> _jumpToDate() async {
    final date = await horizonShowDatePicker(
        context: context,
        initialDate: anchor,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100));
    if (date != null && mounted) {
      setState(() {
        anchor = date;
        tab = 0;
      });
    }
  }

  Future<void> _exportIcsFile() async {
    if (readError != null) return;
    try {
      final data =
          Uint8List.fromList(utf8.encode(AcademicCalendar.toIcs(events)));
      final destination = await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير التقويم الأكاديمي',
          fileName: 'smart_horizons_academic_calendar.ics',
          type: FileType.custom,
          allowedExtensions: const ['ics'],
          bytes: data);
      if (!mounted) return;
      _notice(destination == null
          ? 'تم إلغاء حفظ التقويم.'
          : 'تم حفظ ملف iCalendar.');
    } catch (e) {
      _notice('تعذر تصدير ملف التقويم: ${describeError(e)}');
    }
  }

  void _reload() {
    if (busy) {
      _notice('انتظر انتهاء حفظ الموعد قبل إعادة تحميل التقويم.');
      return;
    }
    setState(_load);
    if (readError == null) {
      _notice('تم تحديث ${events.length} موعدًا من التخزين المحلي بنجاح');
    } else {
      _notice(
          'فشل تحديث التقويم. بقيت المواعيد السابقة دون حذف؛ راجع رسالة الخطأ.');
    }
  }

  void _load() {
    try {
      final rows = widget.store.readRecords(AcademicCalendar.key);
      final errors = AcademicCalendar.validate(rows);
      if (errors.isNotEmpty) throw FormatException(errors.first);
      events = rows;
      _occurrenceCache.clear();
      raw = widget.store.read(AcademicCalendar.key);
      readError = null;
      _lastCalendarReload = DateTime.now();
      _lastCalendarReloadCount = rows.length;
    } catch (e) {
      readError =
          'تعذّر قراءة التقويم؛ لم تُستبدل البيانات: ${describeError(e)}';
    }
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<bool> _save(List<Map<String, dynamic>> next) async {
    if (busy || readError != null) return false;
    final errors = AcademicCalendar.validate(next);
    if (errors.isNotEmpty) {
      _notice(errors.first);
      return false;
    }
    setState(() => busy = true);
    try {
      await widget.store.writeRecordsBatch({AcademicCalendar.key: next},
          expectedRaw: {AcademicCalendar.key: raw});
      if (mounted) {
        setState(() {
          events = next;
          raw = widget.store.read(AcademicCalendar.key);
          _occurrenceCache.clear();
        });
      }
      // Native notification scheduling can take seconds on Android. Do not
      // block the save button/route while the plugin schedules alarms.
      unawaited(_syncRemindersAfterSave());
      return true;
    } catch (e) {
      _notice(
          'تعذر الحفظ؛ لم تُستبدل بياناتك: ${describeError(e)}. أعد فتح التقويم.');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  DateTime get _dayStart => DateTime(anchor.year, anchor.month, anchor.day);
  DateTime get _windowStart {
    if (tab == 0) return _dayStart;
    if (tab == 1) return _dayStart.subtract(Duration(days: anchor.weekday - 1));
    return DateTime(anchor.year, anchor.month);
  }

  DateTime get _windowEnd {
    if (tab == 0) return _windowStart.add(const Duration(days: 1));
    if (tab == 1) return _windowStart.add(const Duration(days: 7));
    return DateTime(anchor.year, anchor.month + 1);
  }

  String _time(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}  ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  DateTime _join(DateTime day, TimeOfDay time) =>
      DateTime(day.year, day.month, day.day, time.hour, time.minute);

  Future<DateTime?> _pickDateTime(DateTime original) async {
    final date = await horizonShowDatePicker(
        context: context,
        initialDate: original,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100));
    if (date == null || !mounted) return null;
    final time = await horizonShowTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(original));
    return time == null ? null : _join(date, time);
  }

  Future<Set<String>?> _chooseAttachments(
      Set<String> current, List<Map<String, dynamic>> library) async {
    final chosen = {...current};
    final search = TextEditingController();
    try {
      return await horizonShowDialog<Set<String>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [search],
              child: StatefulBuilder(builder: (ctx, refresh) {
                final term = search.text.trim().toLowerCase();
                final filtered = library
                    .where((file) =>
                        file['name'].toString().toLowerCase().contains(term))
                    .toList();
                return AlertDialog(
                  title: const Text('اختر ملفات الموعد من المكتبة'),
                  content: SizedBox(
                      width: 490,
                      height: 430,
                      child: Column(children: [
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: search,
                            onChanged: (_) => refresh(() {}),
                            decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: 'ابحث عن ملف PDF أو نصي...')),
                        const SizedBox(height: 8),
                        Expanded(
                            child: ListView.builder(
                                itemCount: filtered.length,
                                itemBuilder: (_, index) {
                                  final file = filtered[index];
                                  final id = file['id'] as String;
                                  return CheckboxListTile(
                                      value: chosen.contains(id),
                                      title: Text(file['name'] as String,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis),
                                      subtitle: Text(
                                          file['extension']?.toString() ??
                                              'ملف محلي'),
                                      onChanged: (v) => refresh(() {
                                            if (v == true &&
                                                chosen.length <
                                                    CalendarAttachments
                                                        .maxPerEvent) {
                                              chosen.add(id);
                                            } else if (v == false) {
                                              chosen.remove(id);
                                            }
                                          }));
                                })),
                        Text(
                            'المحدد: ${chosen.length} / ${CalendarAttachments.maxPerEvent}'),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, chosen),
                        child: const Text('تطبيق اختيار الملفات'))
                  ],
                );
              })));
    } finally {
      search.dispose();
    }
  }

  Future<void> _openAttachments(Map<String, dynamic> event) async {
    final linked = CalendarAttachments.linked(event);
    if (linked.isEmpty) return;
    try {
      final files = widget.store.readRecords(CalendarAttachments.libraryKey);
      final byId = {
        for (final f in files)
          if (f['id'] is String) f['id'] as String: f
      };
      if (!mounted) return;
      final selected = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('مرفقات الموعد المحفوظة في المكتبة'),
                content: SizedBox(
                    width: 460,
                    child: ListView(shrinkWrap: true, children: [
                      for (final id in linked)
                        ListTile(
                            leading: Icon(byId[id]?['extension'] == 'pdf'
                                ? Icons.picture_as_pdf_outlined
                                : Icons.description_outlined),
                            title: Text(byId[id]?['name']?.toString() ??
                                'الملف غير موجود على هذا الجهاز'),
                            subtitle: Text(byId[id] == null
                                ? 'المرجع محفوظ، لكن الملف الأصلي غير متوفر'
                                : 'ملف محلي محفوظ في مكتبة الأكاديمية'),
                            enabled: byId[id] != null,
                            onTap: () => Navigator.pop(ctx, id)),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ],
              ));
      if (selected == null || !mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => LocalFilesScreen(
              store: widget.store,
              initialFileId:
                  byId[selected]?['extension'] == 'pdf' ? selected : null)));
    } catch (e) {
      _notice(
          'تعذر قراءة مرفقات الموعد؛ لم تتغير الملفات: ${describeError(e)}');
    }
  }

  Future<void> _edit(
      [Map<String, dynamic>? existing,
      bool rescheduleOnly = false,
      String initialType = 'study',
      Map<String, dynamic>? template]) async {
    if (busy || readError != null) return;
    final source = existing ?? template;
    final title =
        TextEditingController(text: source?['title']?.toString() ?? '');
    final notes =
        TextEditingController(text: source?['notes']?.toString() ?? '');
    final link =
        TextEditingController(text: source?['linkId']?.toString() ?? '');
    var category = source?['type']?.toString() ?? initialType;
    var repeat = source?['repeat']?.toString() ?? 'none';
    var priority = source?['priority']?.toString() ?? 'normal';
    var meetingMode = source?['meetingMode']?.toString() ?? 'none';
    var labelColor = source?['labelColor']?.toString() ?? 'blue';
    final reminderMinutes = CalendarReminderRules.offsets(source ?? const {});
    final linkedIds = CalendarAttachments.linked(source ?? const {}).toSet();
    // Avoid decoding a potentially 60 MB local file library on every
    // appointment form. The file list is read only when the picker opens.
    List<Map<String, dynamic>> libraryFiles = [];
    String? attachmentError;

    var start = source == null
        ? (DateUtils.isSameDay(anchor, DateTime.now())
            ? DateTime.now().add(const Duration(hours: 1))
            : DateTime(anchor.year, anchor.month, anchor.day, 9))
        : DateTime.parse(source['startUtc'] as String).toLocal();
    var end = source == null
        ? start.add(const Duration(minutes: 45))
        : DateTime.parse(source['endUtc'] as String).toLocal();
    // Avoid accidental unbounded repetition: by default repeat for 30 days.
    var repeatUntil = source?['untilUtc'] == null
        ? null
        : DateTime.parse(source!['untilUtc'] as String).toLocal();
    String? formError;
    try {
      final result = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, notes, link],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        insetPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 20),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                AcademyDesignMetrics.scaled(context, 25)),
                        titlePadding: EdgeInsets.zero,
                        title: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 21),
                            decoration: const BoxDecoration(
                                gradient: LinearGradient(colors: [
                                  Color(0xFF053A81),
                                  Color(0xFF126CE6),
                                  Color(0xFF17B9D2)
                                ]),
                                borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(25))),
                            child: Row(children: [
                              const Icon(Icons.event_available_rounded,
                                  color: Colors.white, size: 31),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                    Text(
                                        existing == null
                                            ? 'إضافة موعد جديد'
                                            : rescheduleOnly
                                                ? 'إعادة جدولة الموعد'
                                                : 'تعديل الموعد',
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                                fontWeight: FontWeight.w900,
                                                color: Colors.white)),
                                    const SizedBox(height: 4),
                                    const Text(
                                        'التقويم الذكي · تنظيم المواعيد والمهام',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.white70)),
                                  ])),
                              IconButton(
                                  tooltip: 'إغلاق دون حفظ',
                                  onPressed: () => Navigator.pop(ctx),
                                  icon: const Icon(Icons.close_rounded,
                                      color: Colors.white)),
                            ])),
                        content: SizedBox(
                            width: 650,
                            child: SingleChildScrollView(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  const Text(
                                      'كل تغيير يُحفظ في التقويم المحلي. يمكنك العودة وتعديل الموعد لاحقًا.'),
                                  const SizedBox(height: 14),
                                  if (!rescheduleOnly) ...[
                                    TextField(
                                        controller: title,
                                        maxLength: 180,
                                        autofocus: existing == null,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'عنوان المهمة أو الموعد *',
                                            prefixIcon:
                                                Icon(Icons.edit_note_rounded))),
                                    const SizedBox(height: 7),
                                    Text('التصنيف',
                                        style:
                                            Theme.of(ctx).textTheme.titleSmall),
                                    const SizedBox(height: 6),
                                    Wrap(spacing: 8, runSpacing: 8, children: [
                                      for (final entry
                                          in AcademicCalendar.types.entries)
                                        ChoiceChip(
                                            label: Text(entry.value),
                                            selected: category == entry.key,
                                            onSelected: (_) => update(
                                                () => category = entry.key)),
                                    ]),
                                    const SizedBox(height: 10),
                                    TextField(
                                        controller: notes,
                                        maxLines: 3,
                                        maxLength: 3000,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'ملاحظاتك وتفاصيل الموعد',
                                            prefixIcon:
                                                Icon(Icons.notes_rounded))),
                                    TextField(
                                        controller: link,
                                        maxLength: 150,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'معرف الدرس أو المشروع المرتبط (اختياري)')),
                                    const SizedBox(height: 10),
                                    Text('الأولوية',
                                        style:
                                            Theme.of(ctx).textTheme.titleSmall),
                                    Wrap(spacing: 6, runSpacing: 6, children: [
                                      for (final item in AcademicCalendar
                                          .priorities.entries)
                                        ChoiceChip(
                                            label: Text(item.value),
                                            selected: priority == item.key,
                                            onSelected: (_) => update(
                                                () => priority = item.key)),
                                    ]),
                                    const SizedBox(height: 10),
                                    Text('طريقة الاجتماع',
                                        style:
                                            Theme.of(ctx).textTheme.titleSmall),
                                    Wrap(spacing: 6, runSpacing: 6, children: [
                                      for (final item in AcademicCalendar
                                          .meetingModes.entries)
                                        ChoiceChip(
                                            label: Text(item.value),
                                            selected: meetingMode == item.key,
                                            onSelected: (_) => update(
                                                () => meetingMode = item.key)),
                                    ]),
                                    const SizedBox(height: 10),
                                    Text('اللون التعريفي',
                                        style:
                                            Theme.of(ctx).textTheme.titleSmall),
                                    Wrap(spacing: 6, runSpacing: 6, children: [
                                      for (final item in AcademicCalendar
                                          .labelColors.entries)
                                        ChoiceChip(
                                            label: Text(item.value),
                                            selected: labelColor == item.key,
                                            onSelected: (_) => update(
                                                () => labelColor = item.key)),
                                    ]),
                                  ],
                                  if (!rescheduleOnly) ...[
                                    const Divider(height: 20),
                                    Row(children: [
                                      const Icon(
                                          Icons.notifications_active_outlined,
                                          color: Color(0xFF126CE6)),
                                      const SizedBox(width: 8),
                                      Text('التذكير بالموعد',
                                          style: Theme.of(ctx)
                                              .textTheme
                                              .titleMedium)
                                    ]),
                                    const SizedBox(height: 8),
                                    Wrap(spacing: 6, runSpacing: 6, children: [
                                      for (final option in CalendarReminderRules
                                          .choices.entries)
                                        FilterChip(
                                            label: Text(option.value),
                                            selected: reminderMinutes
                                                .contains(option.key),
                                            onSelected: (selected) =>
                                                update(() {
                                                  if (selected &&
                                                      reminderMinutes.length <
                                                          3) {
                                                    reminderMinutes
                                                        .add(option.key);
                                                  } else if (!selected) {
                                                    reminderMinutes
                                                        .remove(option.key);
                                                  }
                                                })),
                                    ]),
                                    const SizedBox(height: 5),
                                    Text(
                                        'اختر حتى ثلاثة تذكيرات. تظهر في مركز التنبيهات؛ وإشعارات الهاتف تحتاج تفعيلًا وإذن Android.',
                                        style:
                                            Theme.of(ctx).textTheme.bodySmall),
                                  ],
                                  if (!rescheduleOnly) ...[
                                    const Divider(height: 20),
                                    Row(children: [
                                      const Icon(Icons.attach_file_rounded,
                                          color: Color(0xFF126CE6)),
                                      const SizedBox(width: 8),
                                      Expanded(
                                          child: Text(
                                              'مرفقات من المكتبة المحلية',
                                              style: Theme.of(ctx)
                                                  .textTheme
                                                  .titleMedium))
                                    ]),
                                    if (attachmentError != null)
                                      Text(
                                          'تعذر قراءة المكتبة: $attachmentError',
                                          style: TextStyle(
                                              color: Theme.of(ctx)
                                                  .colorScheme
                                                  .error)),
                                    Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          OutlinedButton.icon(
                                              icon: const Icon(
                                                  Icons.attach_file_rounded),
                                              label: Text(
                                                  'اختيار الملفات (${linkedIds.length})'),
                                              onPressed: () async {
                                                try {
                                                  final loaded = widget.store
                                                      .readRecords(
                                                          CalendarAttachments
                                                              .libraryKey);
                                                  if (loaded.any((f) =>
                                                      f['id'] is! String ||
                                                      f['name'] is! String ||
                                                      f['data'] is! String)) {
                                                    throw const FormatException(
                                                        'ملفات المكتبة غير سليمة');
                                                  }
                                                  if (loaded.isEmpty) {
                                                    if (ctx.mounted) {
                                                      update(() => attachmentError =
                                                          'لا توجد ملفات؛ أضف PDF أو نصًا من المكتبة أولًا.');
                                                    }
                                                    return;
                                                  }
                                                  final selected =
                                                      await _chooseAttachments(
                                                          linkedIds, loaded);
                                                  if (selected != null &&
                                                      ctx.mounted) {
                                                    update(() {
                                                      libraryFiles = loaded;
                                                      attachmentError = null;
                                                      linkedIds
                                                        ..clear()
                                                        ..addAll(selected);
                                                    });
                                                  }
                                                } catch (e) {
                                                  if (ctx.mounted) {
                                                    update(() =>
                                                        attachmentError =
                                                            describeError(e));
                                                  }
                                                }
                                              }),
                                          for (final id in linkedIds)
                                            Text(
                                                libraryFiles
                                                        .where((f) =>
                                                            f['id'] == id)
                                                        .map((f) => f['name']
                                                            .toString())
                                                        .firstOrNull ??
                                                    'ملف مرتبط برقم $id',
                                                style: Theme.of(ctx)
                                                    .textTheme
                                                    .bodySmall),
                                        ]),
                                    Text(
                                        'حتى ${CalendarAttachments.maxPerEvent} ملفات لكل موعد؛ تُحفظ روابط الملفات فقط دون نسخ الملف أو رفعه للخارج.',
                                        style:
                                            Theme.of(ctx).textTheme.bodySmall),
                                  ],
                                  const Divider(height: 20),
                                  Row(children: [
                                    const Icon(Icons.schedule_rounded,
                                        color: Color(0xFF148FDF)),
                                    const SizedBox(width: 8),
                                    Text('وقت الموعد',
                                        style:
                                            Theme.of(ctx).textTheme.titleMedium)
                                  ]),
                                  const SizedBox(height: 8),
                                  Wrap(spacing: 7, runSpacing: 5, children: [
                                    for (final minutes in [
                                      15,
                                      30,
                                      45,
                                      60,
                                      90,
                                      120,
                                      180
                                    ])
                                      ActionChip(
                                          label: Text('$minutes دقيقة'),
                                          avatar: const Icon(
                                              Icons.timer_outlined,
                                              size: 17),
                                          onPressed: () => update(() => end =
                                              start.add(
                                                  Duration(minutes: minutes)))),
                                  ]),
                                  const SizedBox(height: 8),
                                  Wrap(spacing: 7, runSpacing: 6, children: [
                                    ActionChip(
                                        avatar: const Icon(Icons.access_time),
                                        label: const Text('ابدأ الآن'),
                                        onPressed: () => update(() {
                                              final length =
                                                  end.difference(start);
                                              start = DateTime.now();
                                              end = start.add(length
                                                          .isNegative ||
                                                      length == Duration.zero
                                                  ? const Duration(minutes: 45)
                                                  : length);
                                            })),
                                    ActionChip(
                                        avatar: const Icon(Icons.skip_next),
                                        label: const Text('بداية +15 د'),
                                        onPressed: () => update(() {
                                              start = start.add(
                                                  const Duration(minutes: 15));
                                              end = end.add(
                                                  const Duration(minutes: 15));
                                            })),
                                    ActionChip(
                                        avatar:
                                            const Icon(Icons.replay_rounded),
                                        label: const Text('بداية −15 د'),
                                        onPressed: () => update(() {
                                              start = start.subtract(
                                                  const Duration(minutes: 15));
                                              end = end.subtract(
                                                  const Duration(minutes: 15));
                                            })),
                                  ]),
                                  const SizedBox(height: 7),
                                  HorizonListRow(
                                      leading:
                                          const Icon(Icons.play_circle_outline),
                                      title: const Text('البداية'),
                                      subtitle: Text(_time(start)),
                                      trailing: const Icon(Icons.edit_calendar),
                                      onTap: () async {
                                        final value =
                                            await _pickDateTime(start);
                                        if (value != null) {
                                          update(() {
                                            final length =
                                                end.difference(start);
                                            start = value;
                                            end = start.add(length <=
                                                    Duration.zero
                                                ? const Duration(minutes: 45)
                                                : length);
                                          });
                                        }
                                      }),
                                  HorizonListRow(
                                      leading: const Icon(
                                          Icons.stop_circle_outlined),
                                      title: const Text('النهاية'),
                                      subtitle: Text(_time(end)),
                                      trailing: const Icon(Icons.edit_calendar),
                                      onTap: () async {
                                        final value = await _pickDateTime(end);
                                        if (value != null) {
                                          update(() => end = value);
                                        }
                                      }),
                                  if (!rescheduleOnly)
                                    AcademySelectField<String>(
                                        label: 'التكرار (توقيت ثابت UTC)',
                                        icon: Icons.repeat_rounded,
                                        value: repeat,
                                        options: AcademicCalendar.repeats,
                                        onChanged: (v) => update(() {
                                              repeat = v ?? repeat;
                                              if (repeat == 'none') {
                                                repeatUntil = null;
                                              }
                                            })),
                                  if (!rescheduleOnly && repeat != 'none')
                                    Container(
                                        margin: const EdgeInsets.only(
                                            top: 10, bottom: 10),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .primaryContainer
                                                .withValues(alpha: .40),
                                            borderRadius:
                                                AcademyDesignMetrics.scaled(
                                                    context, 16)),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text('إدارة تكرار الموعد',
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800)),
                                              const SizedBox(height: 4),
                                              Text(
                                                  'يتكرر الموعد: ${AcademicCalendar.repeats[repeat] ?? repeat}',
                                                  style: Theme.of(ctx)
                                                      .textTheme
                                                      .bodyMedium),
                                              const SizedBox(height: 6),
                                              Text(repeatUntil == null
                                                  ? 'بدون تاريخ انتهاء. يُعرض عدد محدود من التكرارات في كل مرة.'
                                                  : 'آخر موعد للتكرار: ${_time(repeatUntil!)}'),
                                              HorizonFlow(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  children: [
                                                    OutlinedButton.icon(
                                                        icon: const Icon(Icons
                                                            .event_rounded),
                                                        label: Text(repeatUntil ==
                                                                null
                                                            ? 'تحديد نهاية التكرار'
                                                            : 'تعديل تاريخ النهاية'),
                                                        onPressed: () async {
                                                          final value =
                                                              await _pickDateTime(
                                                                  repeatUntil ??
                                                                      start.add(
                                                                          const Duration(
                                                                              days: 30)));
                                                          if (value != null &&
                                                              ctx.mounted) {
                                                            update(() =>
                                                                repeatUntil =
                                                                    value);
                                                          }
                                                        }),
                                                    if (repeatUntil != null)
                                                      TextButton.icon(
                                                          onPressed: () =>
                                                              update(() =>
                                                                  repeatUntil =
                                                                      null),
                                                          icon: const Icon(Icons
                                                              .close_rounded),
                                                          label: const Text(
                                                              'إزالة تاريخ النهاية')),
                                                  ]),
                                              Text(
                                                  'التوقيت الصيفي: التكرارات تستخدم إزاحة UTC ثابتة.',
                                                  style: Theme.of(ctx)
                                                      .textTheme
                                                      .bodySmall),
                                            ])),
                                  if (formError != null)
                                    Text(formError!,
                                        style: TextStyle(
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .error)),
                                ]))),
                        actions: [
                          TextButton.icon(
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close_rounded),
                              label: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                if (title.text.trim().isEmpty ||
                                    !end.isAfter(start) ||
                                    end.difference(start) >
                                        const Duration(days: 7) ||
                                    (repeatUntil != null &&
                                        repeatUntil!.isBefore(start))) {
                                  update(() => formError =
                                      'يلزم عنوان ووقت بداية قبل النهاية، ومدة ≤ 7 أيام، ونهاية تكرار سليمة.');
                                  return;
                                }
                                Navigator.pop(ctx, {
                                  'start': start,
                                  'end': end,
                                  'title': title.text.trim(),
                                  'type': category,
                                  'repeat': repeat,
                                  'until': repeatUntil,
                                  'notes': notes.text,
                                  'link': link.text,
                                  'priority': priority,
                                  'meetingMode': meetingMode,
                                  'labelColor': labelColor,
                                  'reminderMinutes':
                                      List<int>.from(reminderMinutes),
                                  'attachmentIds': linkedIds.toList()
                                });
                              },
                              child: const Text('حفظ الموعد'))
                        ],
                      ))));
      if (result == null || !mounted) return;
      try {
        final now = DateTime.now();
        final candidate = existing == null
            ? AcademicCalendar.create(
                id: 'event_${now.microsecondsSinceEpoch}',
                title: result['title'] as String,
                startsAt: result['start'] as DateTime,
                endsAt: result['end'] as DateTime,
                type: result['type'] as String,
                repeat: result['repeat'] as String,
                until: result['until'] as DateTime?,
                notes: result['notes'] as String,
                linkId: result['link'] as String,
                priority: result['priority'] as String,
                meetingMode: result['meetingMode'] as String,
                labelColor: result['labelColor'] as String,
                reminderMinutes: result['reminderMinutes'] as List<int>,
                attachmentIds: result['attachmentIds'] as List<String>,
                now: now)
            : <String, dynamic>{
                ...AcademicCalendar.reschedule(existing,
                    result['start'] as DateTime, result['end'] as DateTime,
                    now: now),
                if (!rescheduleOnly) ...{
                  'title': result['title'],
                  'type': result['type'],
                  'repeat': result['repeat'],
                  'untilUtc':
                      (result['until'] as DateTime?)?.toUtc().toIso8601String(),
                  'notes': result['notes'],
                  'linkId': result['link'],
                  'priority': result['priority'],
                  'meetingMode': result['meetingMode'],
                  'labelColor': result['labelColor'],
                  'reminderMinutes': result['reminderMinutes'],
                  'attachmentIds': result['attachmentIds'],
                }
              };
        final issues = AcademicCalendar.validate([candidate]);
        if (issues.isNotEmpty) {
          _notice(issues.first);
          return;
        }
        final collisions = AcademicCalendar.conflicts(events, candidate);
        if (collisions.isNotEmpty && mounted) {
          final proceed = await horizonShowDialog<bool>(
              context: context,
              builder: (warningCtx) => AlertDialog(
                      title: const Text('تعارض مواعيد'),
                      content: Text(
                          'هناك ${collisions.length} موعداً متداخلاً ضمن 90 يوماً من بداية الموعد. هل تريد الحفظ مع التعارض؟'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(warningCtx, false),
                            child: const Text('مراجعة')),
                        FilledButton(
                            onPressed: () => Navigator.pop(warningCtx, true),
                            child: const Text('حفظ مع التعارض'))
                      ]));
          if (proceed != true || !mounted) return;
        }
        await _save(existing == null
            ? [...events, candidate]
            : [
                for (final e in events)
                  if (e['id'] == existing['id']) candidate else e
              ]);
      } catch (e) {
        _notice('تعذّر تعديل الموعد: ${describeError(e)}');
      }
    } finally {
      title.dispose();
      notes.dispose();
      link.dispose();
    }
  }

  Future<void> _state(Map<String, dynamic> event, String action) async {
    final message = action == 'archive'
        ? 'أرشفة الموعد؟'
        : action == 'restore'
            ? 'استعادة الموعد؟'
            : action == 'done'
                ? 'تأكيد الإنجاز؟'
                : 'إلغاء الموعد؟';
    final approved = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(message),
                content: const Text(
                    'تُحفظ المعلومات محلياً، ويمكن الرجوع إلى سجل إعادة الجدولة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (approved != true || !mounted) return;
    await _save([
      for (final e in events)
        if (e['id'] == event['id'])
          {
            ...e,
            'archived': action == 'archive'
                ? true
                : action == 'restore'
                    ? false
                    : e['archived'],
            'status': action == 'done'
                ? 'done'
                : action == 'cancel'
                    ? 'cancelled'
                    : e['status'],
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          }
        else
          e
    ]);
  }

  Widget _calendarRefreshStatus(ColorScheme scheme) {
    final stamp = _lastCalendarReload;
    String two(int n) => n.toString().padLeft(2, '0');
    final details = stamp == null
        ? 'لم يتم تحديث التقويم بعد'
        : 'آخر تحديث محلي: ${two(stamp.hour)}:${two(stamp.minute)} • '
            '$_lastCalendarReloadCount موعد محفوظ';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: .38),
        borderRadius: AcademyDesignMetrics.scaled(context, 16),
        border: Border.all(color: scheme.primary.withValues(alpha: .15)),
      ),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(children: [
            Icon(Icons.verified_outlined, color: scheme.primary, size: 18),
            const SizedBox(width: 8),
            Expanded(
                child: Text(details,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 12))),
            // The tooltip sits inside the button so it also labels it for
            // screen readers (an outer Tooltip labels the row instead).
            IconButton.filledTonal(
              tooltip: 'إعادة قراءة المواعيد المحفوظة دون مسحها',
              onPressed: busy ? null : _reload,
              icon: const Icon(Icons.sync_rounded),
            ),
          ])),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final search = query.trim().toLowerCase();
    bool matchEvent(Map<String, dynamic> e) =>
        (type == 'all' || type == e['type']) &&
        (priorityFilter == 'all' ||
            (e['priority'] ?? 'normal') == priorityFilter) &&
        (meetingFilter == 'all' ||
            (e['meetingMode'] ?? 'none') == meetingFilter) &&
        '${e['title']} ${e['notes']} ${e['linkId']}'
            .toLowerCase()
            .contains(search);
    final occurrences =
        _occurrences(_windowStart, _windowEnd).where(matchEvent).toList();
    final originals = archived
        ? events.where((e) => e['archived'] == true).toList()
        : events
            .where((e) => e['archived'] != true && e['status'] != 'cancelled')
            .toList();
    final filtered = (archived || (tab >= 3 && tab <= 9))
        ? originals
            .where((e) =>
                (tab == 5
                    ? e['type'] == 'project'
                    : tab == 6
                        ? e['type'] == 'exam'
                        : tab == 7
                            ? e['repeat'] != 'none'
                            : tab == 8
                                ? (e['history'] as List).isNotEmpty
                                : true) &&
                matchEvent(e))
            .toList()
        : occurrences;
    final byId = {for (final event in events) event['id']: event};
    final focused = CalendarViewPreferences.sortOccurrences(filtered,
        newestFirst: _view.newestFirst, showCompleted: _view.showCompleted);
    final calendarCount = events
        .where((e) => e['archived'] != true && e['status'] == 'scheduled')
        .length;
    final completed = events
        .where((e) => e['status'] == 'done' && e['archived'] != true)
        .length;
    // A recurring series may start long ago while still having future
    // occurrences. Count distinct series in the next month, not stale base dates.
    final upcomingCount = _occurrences(now, now.add(const Duration(days: 30)))
        .where((e) => e['status'] == 'scheduled')
        .map((e) => e['id'])
        .toSet()
        .length;
    // Only one-off appointments can be conclusively called overdue here.
    // Recurring sessions need occurrence-level completion tracking.
    final overdueCount = events
        .where((e) =>
            e['archived'] != true &&
            e['repeat'] == 'none' &&
            e['status'] == 'scheduled' &&
            DateTime.parse(e['endUtc'] as String).toLocal().isBefore(now))
        .length;
    final urgentCount = events
        .where((e) =>
            e['archived'] != true &&
            e['status'] == 'scheduled' &&
            e['priority'] == 'urgent')
        .length;
    // Hidden reminder panels must not expand extra recurring windows during
    // every filter or tab change. The user can re-enable this at any time.
    // Include appointments that start one day after the preview window:
    // their 24-hour-before reminder can still fall inside the selected range.
    final upcomingReminders = _view.showReminderPanel
        ? CalendarReminderRules.upcoming(
            _occurrences(
                now.subtract(const Duration(days: 1)),
                now.add(
                    Duration(days: _view.reminderHorizonDays + 1, seconds: 1))),
            now,
            horizonDays: _view.reminderHorizonDays)
        : <CalendarReminder>[];
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('التقويم والتخطيط الأكاديمي'),
            actions: [
              IconButton(
                  tooltip: _androidReminders
                      ? 'إيقاف تذكيرات التقويم على Android'
                      : 'تفعيل تذكيرات التقويم على Android',
                  onPressed: _reminderBusy || readError != null
                      ? null
                      : _toggleAndroidReminders,
                  icon: Icon(_androidReminders
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_none_rounded)),
              IconButton(
                  tooltip: 'حفظ التقويم كملف ICS',
                  icon: const Icon(Icons.download_rounded),
                  onPressed: readError != null ? null : _exportIcsFile),
              IconButton(
                  tooltip: 'تصدير iCalendar إلى الحافظة',
                  icon: const Icon(Icons.ios_share),
                  onPressed: readError != null
                      ? null
                      : () async {
                          await Clipboard.setData(ClipboardData(
                              text: AcademicCalendar.toIcs(events)));
                          _notice(
                              'تم نسخ ملف iCalendar النصي؛ الصقه في ملف بامتداد .ics. لم يُرسل إلى أي خدمة.');
                        }),
              IconButton(
                  tooltip: 'تحديث التقويم من التخزين',
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh))
            ]),
        floatingActionButton: autoHideFab(busy || readError != null
            ? null
            : FloatingActionButton.extended(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('موعد جديد'))),
        body: readError != null
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.event_busy_outlined, size: 48),
                      const SizedBox(height: 12),
                      SelectableText(readError!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                          onPressed: _reload,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('إعادة المحاولة دون حذف المواعيد')),
                    ])))
            : SafeArea(
                child: CustomScrollView(slivers: [
                SliverToBoxAdapter(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              CalendarProHero(
                                  scheduled: calendarCount,
                                  completed: completed,
                                  onToday: () => setState(() {
                                        anchor = DateTime.now();
                                        tab = 0;
                                      }),
                                  onNew: () => _edit()),
                              const SizedBox(height: 10),
                              _calendarRefreshStatus(scheme),
                              const SizedBox(height: 12),
                              CalendarInsightStrip(
                                  upcoming: upcomingCount,
                                  overdue: overdueCount,
                                  urgent: urgentCount,
                                  finished: completed,
                                  onUpcoming: () => setState(() {
                                        tab = 4;
                                        priorityFilter = 'all';
                                        archived = false;
                                      }),
                                  onUrgent: () => setState(() {
                                        tab = 4;
                                        priorityFilter = 'urgent';
                                        archived = false;
                                      })),
                              const SizedBox(height: 12),
                              if (_view.showReminderPanel)
                                CalendarReminderStrip(
                                    reminders: upcomingReminders,
                                    horizonDays: _view.reminderHorizonDays,
                                    onHorizonChanged: (days) => _changeView(
                                        _view.copyWith(
                                            reminderHorizonDays: days)),
                                    onOpenReminder: (reminder) => setState(() {
                                          _searchDelay?.cancel();
                                          anchor =
                                              reminder.occurrenceUtc.toLocal();
                                          tab = 0;
                                          archived = false;
                                          query = '';
                                          _searchController.clear();
                                          type = 'all';
                                        }),
                                    onShowAll: () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                            builder: (_) => NotificationCenter(
                                                store: widget.store))),
                                    onToggleAndroid: _toggleAndroidReminders,
                                    androidEnabled: _androidReminders,
                                    busy: _reminderBusy || _displayBusy,
                                    androidSupported:
                                        LocalReminders.instance.supported),
                              const SizedBox(height: 9),
                              if (events.any((e) =>
                                  CalendarReminderRules.offsets(e).isNotEmpty))
                                Padding(
                                    padding: const EdgeInsets.only(bottom: 5),
                                    child: Row(children: [
                                      Icon(Icons.notifications_active_outlined,
                                          size: 19, color: scheme.primary),
                                      const SizedBox(width: 7),
                                      Expanded(
                                          child: Text(
                                              'لديك تذكيرات مرتبطة بالمواعيد. تصلك داخل مركز التنبيهات؛ التنبيه الخارجي على Android اختياري.',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall)),
                                    ])),
                              const SizedBox(height: 14),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                for (var i = 0; i < 5; i++)
                                  ChoiceChip(
                                      avatar: Icon(
                                          const [
                                            Icons.today_rounded,
                                            Icons.date_range_rounded,
                                            Icons.calendar_month_rounded,
                                            Icons.layers_outlined,
                                            Icons.event_note_rounded
                                          ][i],
                                          size: 18),
                                      label: Text(tabs[i]),
                                      selected: tab == i,
                                      onSelected: (_) =>
                                          setState(() => tab = i)),
                                TextButton.icon(
                                    onPressed: () => setState(
                                        () => advancedViews = !advancedViews),
                                    icon: Icon(advancedViews || tab >= 5
                                        ? Icons.expand_less
                                        : Icons.expand_more),
                                    label: const Text('خيارات إضافية')),
                              ]),
                              if (advancedViews || tab >= 5)
                                Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          for (var i = 5; i < tabs.length; i++)
                                            ChoiceChip(
                                                avatar: Icon(
                                                    const [
                                                      Icons.assignment_outlined,
                                                      Icons.quiz_outlined,
                                                      Icons.repeat_rounded,
                                                      Icons.history_rounded,
                                                      Icons.public_rounded
                                                    ][i - 5],
                                                    size: 17),
                                                label: Text(tabs[i]),
                                                selected: tab == i,
                                                onSelected: (_) =>
                                                    setState(() => tab = i)),
                                        ])),
                              const SizedBox(height: 10),
                              AcademyActionToolbar(children: [
                                OutlinedButton.icon(
                                    onPressed: _reload,
                                    icon: const Icon(Icons.refresh_rounded),
                                    label: const Text('تحديث')),
                                FilledButton.tonalIcon(
                                    onPressed: busy ? null : () => _edit(),
                                    icon: const Icon(Icons.add_rounded),
                                    label: const Text('موعد جديد')),
                                OutlinedButton.icon(
                                    onPressed: busy
                                        ? null
                                        : () => _edit(null, false, 'study'),
                                    icon: const Icon(Icons.menu_book_outlined),
                                    label: const Text('جلسة دراسة')),
                                OutlinedButton.icon(
                                    onPressed: () =>
                                        setState(() => anchor = DateTime.now()),
                                    icon: const Icon(Icons.today_outlined),
                                    label: const Text('تاريخ اليوم')),
                                OutlinedButton.icon(
                                    onPressed:
                                        _displayBusy ? null : _toggleMiniMap,
                                    icon: Icon(showMiniMap
                                        ? Icons.visibility_off_outlined
                                        : Icons.calendar_view_month_outlined),
                                    label: Text(showMiniMap
                                        ? 'إخفاء التقويم المصغر'
                                        : 'إظهار التقويم المصغر')),
                                OutlinedButton.icon(
                                    onPressed: _jumpToDate,
                                    icon: const Icon(
                                        Icons.edit_calendar_outlined),
                                    label: const Text('الانتقال إلى تاريخ')),
                                FilledButton.tonalIcon(
                                    onPressed: () => setState(() =>
                                        _showViewControls = !_showViewControls),
                                    icon: const Icon(Icons.tune_rounded),
                                    label: Text(_showViewControls
                                        ? 'إغلاق تخصيص العرض'
                                        : 'تخصيص عرض التقويم')),
                              ]),
                              if (_showViewControls)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: CalendarViewControls(
                                      value: _view,
                                      busy: _displayBusy,
                                      onChanged: _changeView,
                                      onRestore: () => _changeView(
                                          const CalendarViewPreferences())),
                                ),
                              const SizedBox(height: 12),
                              if (tab == 9)
                                HorizonListRow(
                                    leading: const Icon(Icons.public),
                                    title: const Text(
                                        'الوقت بحسب المنطقة الزمنية للجهاز'),
                                    subtitle: Text(
                                        'المنطقة الحالية: UTC${now.timeZoneOffset.isNegative ? '-' : '+'}'
                                        '${now.timeZoneOffset.inHours.abs()} · ${now.timeZoneName}\n'
                                        'تُحفظ المواعيد بتوقيت UTC. التكرار يستخدم إزاحة ثابتة؛ لا يعالج التوقيت الصيفي آلياً.')),
                              if (tab == 0 || tab == 1 || tab == 2)
                                Row(children: [
                                  IconButton(
                                      tooltip: 'السابق',
                                      onPressed: () => setState(() => anchor =
                                          tab == 0
                                              ? anchor.subtract(
                                                  const Duration(days: 1))
                                              : tab == 1
                                                  ? anchor.subtract(
                                                      const Duration(days: 7))
                                                  : DateTime(anchor.year,
                                                      anchor.month - 1)),
                                      icon: const Icon(Icons.chevron_right)),
                                  Expanded(
                                      child: Center(
                                          child: Text(
                                              '${_time(_windowStart)} — ${_time(_windowEnd)}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                              textAlign: TextAlign.center))),
                                  IconButton(
                                      tooltip: 'التالي',
                                      onPressed: () => setState(() => anchor =
                                          tab == 0
                                              ? anchor
                                                  .add(const Duration(days: 1))
                                              : tab == 1
                                                  ? anchor.add(
                                                      const Duration(days: 7))
                                                  : DateTime(anchor.year,
                                                      anchor.month + 1)),
                                      icon: const Icon(Icons.chevron_left)),
                                  TextButton(
                                      onPressed: () => setState(
                                          () => anchor = DateTime.now()),
                                      child: const Text('اليوم')),
                                ]),
                              if (tab <= 4 && !archived)
                                Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: CalendarDateShortcuts(
                                        selected: anchor,
                                        onChoose: (date) => setState(() {
                                              anchor = date;
                                              tab = 0;
                                            }))),
                              Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                      color: scheme.primary
                                          .withValues(alpha: .055),
                                      borderRadius: AcademyDesignMetrics.scaled(
                                          context, 18),
                                      border: Border.all(
                                          color: scheme.primary
                                              .withValues(alpha: .19))),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(children: [
                                          Icon(Icons.travel_explore_rounded,
                                              color: scheme.primary),
                                          const SizedBox(width: 9),
                                          const Expanded(
                                              child: Text(
                                                  'البحث في المواعيد والملاحظات'))
                                        ]),
                                        const SizedBox(height: 9),
                                        TextField(
                                            inputFormatters: [
                                              LengthLimitingTextInputFormatter(
                                                  TextLimits.short)
                                            ],
                                            controller: _searchController,
                                            decoration: InputDecoration(
                                                hintText:
                                                    'اسم الموعد، ملاحظاتك، أو المرجع المرتبط...',
                                                prefixIcon: const Icon(Icons
                                                    .manage_search_rounded),
                                                suffixIcon: _searchController
                                                        .text.isEmpty
                                                    ? null
                                                    : IconButton(
                                                        tooltip: 'مسح البحث',
                                                        icon: const Icon(Icons
                                                            .close_rounded),
                                                        onPressed: () {
                                                          _searchDelay
                                                              ?.cancel();
                                                          _searchController
                                                              .clear();
                                                          setState(
                                                              () => query = '');
                                                        }),
                                                border:
                                                    const OutlineInputBorder()),
                                            onChanged: _searchChanged),
                                      ])),
                              const SizedBox(height: 8),
                              AcademyActionToolbar(spacing: 7, children: [
                                FilterChip(
                                    label: const Text('المؤرشفة'),
                                    selected: archived,
                                    onSelected: (v) =>
                                        setState(() => archived = v)),
                                AcademyFilterMenu<String>(
                                    tooltip: 'نوع النشاط',
                                    icon: Icons.category_outlined,
                                    value: type,
                                    options: {
                                      'all': 'كل الأنشطة',
                                      ...AcademicCalendar.types
                                    },
                                    onSelected: (v) =>
                                        setState(() => type = v)),
                                AcademyFilterMenu<String>(
                                    tooltip: 'تصفية حسب الأولوية',
                                    icon: Icons.flag_outlined,
                                    value: priorityFilter,
                                    options: {
                                      'all': 'كل الأولويات',
                                      ...AcademicCalendar.priorities
                                    },
                                    onSelected: (v) =>
                                        setState(() => priorityFilter = v)),
                                AcademyFilterMenu<String>(
                                    tooltip: 'تصفية بحسب الاجتماع',
                                    icon: Icons.groups_outlined,
                                    value: meetingFilter,
                                    options: {
                                      'all': 'كل أوضاع الاجتماع',
                                      ...AcademicCalendar.meetingModes
                                    },
                                    onSelected: (v) =>
                                        setState(() => meetingFilter = v)),
                                if (query.isNotEmpty ||
                                    type != 'all' ||
                                    priorityFilter != 'all' ||
                                    meetingFilter != 'all' ||
                                    archived)
                                  TextButton.icon(
                                      onPressed: () => setState(() {
                                            type = 'all';
                                            priorityFilter = 'all';
                                            meetingFilter = 'all';
                                            archived = false;
                                            query = '';
                                            _searchController.clear();
                                          }),
                                      icon: const Icon(
                                          Icons.filter_alt_off_rounded),
                                      label: const Text('مسح الفلاتر')),
                              ]),
                              if (tab <= 4 && !archived && showMiniMap) ...[
                                const SizedBox(height: 12),
                                LayoutBuilder(builder: (context, bounds) {
                                  final monthStart =
                                      DateTime(anchor.year, anchor.month);
                                  final monthEnd =
                                      DateTime(anchor.year, anchor.month + 1);
                                  final monthEvents =
                                      _occurrences(monthStart, monthEnd);
                                  final todayStart = DateTime(
                                      anchor.year, anchor.month, anchor.day);
                                  final dayEvents = _occurrences(todayStart,
                                      todayStart.add(const Duration(days: 1)));
                                  final monthPanel = CalendarProMonth(
                                      month: anchor,
                                      selected: anchor,
                                      events: monthEvents,
                                      onSelect: (day) => setState(() {
                                            anchor = day;
                                            tab = 0;
                                          }),
                                      onMonthChanged: (date) =>
                                          setState(() => anchor = date));
                                  final agendaPanel = CalendarProAgenda(
                                      key: ValueKey(
                                          'agenda-${todayStart.year}-${todayStart.month}-${todayStart.day}'),
                                      events: dayEvents,
                                      onNew: () => _edit(),
                                      onOpen: (event) {
                                        final original = events
                                            .where(
                                                (e) => e['id'] == event['id'])
                                            .firstOrNull;
                                        if (original != null) _edit(original);
                                      });
                                  return bounds.maxWidth >= 780
                                      ? Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                              SizedBox(
                                                  width: 335,
                                                  child: monthPanel),
                                              const SizedBox(width: 12),
                                              Expanded(child: agendaPanel)
                                            ])
                                      : Column(children: [
                                          monthPanel,
                                          const SizedBox(height: 12),
                                          agendaPanel
                                        ]);
                                }),
                              ],
                              if (archived)
                                const Padding(
                                    padding: EdgeInsets.all(8),
                                    child: Text(
                                        'عرض الأرشيف: المواعيد محفوظة ولكنها لا تظهر ضمن الجدول النشط.')),
                            ]))),
                if (focused.isEmpty)
                  SliverToBoxAdapter(
                      child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Center(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                const Icon(Icons.event_available_outlined,
                                    size: 42),
                                const SizedBox(height: 9),
                                Text(events.isEmpty
                                    ? 'لا توجد مواعيد مسجلة حتى الآن'
                                    : 'لا توجد مواعيد مطابقة للفترة والفلاتر الحالية'),
                                const SizedBox(height: 12),
                                HorizonFlow(
                                    spacing: 8,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      if (events.isNotEmpty)
                                        OutlinedButton.icon(
                                            onPressed: () {
                                              _searchDelay?.cancel();
                                              _searchController.clear();
                                              setState(() {
                                                query = '';
                                                type = 'all';
                                                priorityFilter = 'all';
                                                meetingFilter = 'all';
                                                archived = false;
                                                anchor = DateTime.now();
                                                tab = 4;
                                              });
                                            },
                                            icon: const Icon(
                                                Icons.filter_alt_off_outlined),
                                            label: const Text(
                                                'إزالة الفلاتر وعرض المواعيد')),
                                      FilledButton.tonalIcon(
                                          onPressed: () => _edit(),
                                          icon: const Icon(Icons.add),
                                          label: Text(events.isEmpty
                                              ? 'إنشاء أول موعد'
                                              : 'موعد جديد')),
                                    ]),
                              ]))))
                else
                  SliverPadding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
                      sliver: SliverList.builder(
                          itemCount: focused.length,
                          itemBuilder: (ctx, index) {
                            final occurrence = focused[index];
                            final id = occurrence['id'];
                            final event = byId[id]!;
                            final begin = DateTime.parse(
                                    (occurrence['instanceStartUtc'] ??
                                        occurrence['startUtc']) as String)
                                .toLocal();
                            final finish = DateTime.parse(
                                    (occurrence['instanceEndUtc'] ??
                                        occurrence['endUtc']) as String)
                                .toLocal();
                            return HorizonPanel(
                                padding: EdgeInsets.zero,
                                margin: EdgeInsets.symmetric(
                                    vertical: _view.compactRows ? 3 : 6),
                                clipBehavior: Clip.antiAlias,
                                child: Padding(
                                    padding: EdgeInsets.all(
                                        _view.compactRows ? 6 : 10),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          HorizonListRow(
                                              leading: CircleAvatar(
                                                  child: Icon(event['type'] ==
                                                          'exam'
                                                      ? Icons.quiz_outlined
                                                      : event['type'] ==
                                                              'project'
                                                          ? Icons
                                                              .assignment_outlined
                                                          : Icons
                                                              .event_note_outlined)),
                                              title: Text(
                                                  event['title'] as String),
                                              subtitle: Text(
                                                  '${AcademicCalendar.types[event['type']]} · ${_time(begin)} ← ${_time(finish)}\n'
                                                  '${AcademicCalendar.statuses[event['status']]} · ${AcademicCalendar.repeats[event['repeat']]}'),
                                              trailing: PopupMenuButton<String>(
                                                  constraints:
                                                      const BoxConstraints(
                                                          minWidth: 210,
                                                          maxWidth: 350,
                                                          maxHeight: 430),
                                                  position:
                                                      PopupMenuPosition.under,
                                                  tooltip: 'إجراءات الموعد',
                                                  onSelected: (action) {
                                                    switch (action) {
                                                      case 'edit':
                                                        _edit(event);
                                                        break;
                                                      case 'reschedule':
                                                        _edit(event, true);
                                                        break;
                                                      case 'duplicate':
                                                        _edit(
                                                            null,
                                                            false,
                                                            event['type']
                                                                as String,
                                                            event);
                                                        break;
                                                      case 'done':
                                                        _state(event, 'done');
                                                        break;
                                                      case 'cancel':
                                                        _state(event, 'cancel');
                                                        break;
                                                      case 'archive':
                                                        _state(
                                                            event,
                                                            event['archived'] ==
                                                                    true
                                                                ? 'restore'
                                                                : 'archive');
                                                        break;
                                                    }
                                                  },
                                                  itemBuilder: (_) => [
                                                        AcademyPremiumMenu.action<
                                                                String>(
                                                            'edit',
                                                            'تحرير',
                                                            Icons
                                                                .edit_note_rounded),
                                                        AcademyPremiumMenu.action<
                                                                String>(
                                                            'reschedule',
                                                            'إعادة الجدولة',
                                                            Icons
                                                                .event_repeat_rounded),
                                                        AcademyPremiumMenu.action<
                                                                String>(
                                                            'duplicate',
                                                            'نسخ كموعد جديد',
                                                            Icons
                                                                .content_copy_rounded),
                                                        AcademyPremiumMenu.action<
                                                                String>(
                                                            'done',
                                                            'تعليم كمنجز',
                                                            Icons
                                                                .task_alt_rounded),
                                                        AcademyPremiumMenu.action<
                                                                String>(
                                                            'cancel',
                                                            'إلغاء الموعد',
                                                            Icons
                                                                .event_busy_rounded),
                                                        AcademyPremiumMenu.action<
                                                                String>(
                                                            'archive',
                                                            event['archived'] ==
                                                                    true
                                                                ? 'استعادة'
                                                                : 'أرشفة',
                                                            Icons
                                                                .archive_outlined),
                                                      ])),
                                          if (!_view.compactRows)
                                            Padding(
                                                padding:
                                                    const EdgeInsetsDirectional
                                                        .only(
                                                        start: 14, bottom: 6),
                                                child: HorizonFlow(
                                                    spacing: 6,
                                                    runSpacing: 4,
                                                    children: [
                                                      HorizonInfoChip(
                                                          avatar: const Icon(
                                                              Icons
                                                                  .flag_outlined,
                                                              size: 15),
                                                          label: Text(AcademicCalendar
                                                                  .priorities[event[
                                                                      'priority'] ??
                                                                  'normal'] ??
                                                              'متوسطة')),
                                                      if ((event['meetingMode'] ??
                                                              'none') !=
                                                          'none')
                                                        HorizonInfoChip(
                                                            avatar: const Icon(
                                                                Icons
                                                                    .groups_outlined,
                                                                size: 15),
                                                            label: Text(AcademicCalendar
                                                                        .meetingModes[
                                                                    event[
                                                                        'meetingMode']] ??
                                                                'بدون اجتماع')),
                                                    ])),
                                          if ((event['notes'] as String)
                                              .isNotEmpty)
                                            Padding(
                                                padding: const EdgeInsets.only(
                                                    right: 14, bottom: 6),
                                                child: Text(
                                                    event['notes'] as String,
                                                    maxLines: 3)),
                                          if (CalendarAttachments.linked(event)
                                              .isNotEmpty)
                                            Padding(
                                                padding:
                                                    const EdgeInsetsDirectional
                                                        .only(start: 14),
                                                child: TextButton.icon(
                                                    onPressed: () =>
                                                        _openAttachments(event),
                                                    icon: const Icon(Icons
                                                        .attach_file_outlined),
                                                    label: Text(
                                                        'مرفقات الموعد (${CalendarAttachments.linked(event).length})'))),
                                          if ((event['linkId'] as String)
                                              .isNotEmpty)
                                            Padding(
                                                padding: const EdgeInsets.only(
                                                    right: 14),
                                                child: Text(
                                                    'مرجع المحتوى: ${event['linkId']}')),
                                          if ((event['history'] as List)
                                              .isNotEmpty)
                                            Padding(
                                                padding: const EdgeInsets.only(
                                                    right: 14),
                                                child: Text(
                                                    'عدد عمليات إعادة الجدولة: ${(event['history'] as List).length}',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall)),
                                        ])));
                          })),
              ])));
  }
}
