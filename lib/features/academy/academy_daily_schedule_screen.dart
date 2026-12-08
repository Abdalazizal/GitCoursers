import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import '../../core/academy/academy_schedule_placement.dart';
import 'widgets/academy_timetable_grid.dart';
import 'package:file_picker/file_picker.dart';
import 'package:printing/printing.dart';
import '../../core/content/book_pdf_export.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_attendance_screen.dart';
import 'academy_calendar_connect_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Course-week day planner. Writes are reviewed by an independent administrator.
/// A planned slot is not attendance, a grade, nor an authorization to read lessons.
class AcademyDailyScheduleScreen extends StatefulWidget {
  const AcademyDailyScheduleScreen(
      {super.key,
      required this.courseId,
      required this.weekId,
      required this.weekTitle,
      required this.weekLessonIds,
      required this.startOn,
      required this.endOn,
      this.cohortId});
  final String courseId, weekId, weekTitle, startOn, endOn;
  final List<String> weekLessonIds;
  final String? cohortId;
  @override
  State<AcademyDailyScheduleScreen> createState() => _DailyScheduleState();
}

class _DailyScheduleState extends State<AcademyDailyScheduleScreen> {
  static const _days = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد'
  ];
  static const _types = <String, String>{
    'lesson': 'درس',
    'review': 'مراجعة',
    'assignment': 'واجب',
    'quiz': 'اختبار تدريبي',
    'meeting': 'لقاء',
    'focus': 'جلسة تركيز',
    'break': 'استراحة',
    'personal': 'نشاط شخصي',
    'other': 'أخرى'
  };
  static const _colors = <String, Color>{
    'navy': Color(0xFF20375E),
    'gold': Color(0xFFC19A48),
    'violet': Color(0xFF7A58A8),
    'teal': Color(0xFF188B89),
    'blue': Color(0xFF4684DA),
    'green': Color(0xFF3F966F),
    'amber': Color(0xFFCA872E),
    'rose': Color(0xFFBC6886),
    'slate': Color(0xFF64748B)
  };
  final _cohort = TextEditingController();
  String? _inst, _role, _uid, _error, _departmentId;
  bool _busy = false, _dirty = false, _needsReview = false;
  bool _visualEditor = true, _fullDayGrid = false;
  int _gridStepSeconds = 900;
  int _weekRevision = 0, _scheduleRevision = 0, _selectedDay = 0;
  Map<String, dynamic> _plan = {};
  List<Map<String, dynamic>> _requests = [];
  final List<Map<String, dynamic>> _undo = [], _redo = [];
  bool get _staff => _role == 'teacher' || _role == 'admin';
  bool get _ready => _inst != null && _plan.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _cohort.text = widget.cohortId ?? '';
    _identity();
  }

  @override
  void dispose() {
    _cohort.dispose();
    super.dispose();
  }

  Map<String, dynamic> _clone(Map<String, dynamic> v) =>
      Map<String, dynamic>.from(jsonDecode(jsonEncode(v)) as Map);
  List<Map<String, dynamic>> _rows(dynamic value) =>
      (value as List? ?? const [])
          .whereType<Map>()
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
  List<Map<String, dynamic>> get _weekDays => _rows(_plan['days']);
  Map<String, dynamic> get _day => _weekDays[_selectedDay];
  List<Map<String, dynamic>> get _slots => _rows(_day['slots']);
  Map<String, dynamic>? get _dailyException {
    if (_staff || widget.startOn.isEmpty || widget.endOn.isEmpty) return null;
    final start = DateTime.tryParse(widget.startOn),
        end = DateTime.tryParse(widget.endOn);
    if (start == null || end == null) return null;
    for (var date = start;
        date.isBefore(end);
        date = date.add(const Duration(days: 1))) {
      if (date.weekday - 1 != _selectedDay) continue;
      final key = date.toIso8601String().substring(0, 10);
      for (final exception in _exceptions) {
        if (exception['date'] == key) return exception;
      }
    }
    return null;
  }

  List<Map<String, dynamic>> get _displaySlots {
    final exception = _dailyException;
    if (exception == null) return _slots;
    return exception['closed'] == true ? [] : _rows(exception['slots']);
  }

  List<Map<String, dynamic>> get _exceptions => _rows(_plan['exceptions']);
  String _kind(String? kind) => _types[kind] ?? 'نشاط';
  String _mode(String? mode) => switch (mode) {
        'draft' => 'مسودة',
        'published' => 'منشور للطلاب',
        'hidden' => 'مخفي',
        'archived' => 'مؤرشف',
        _ => 'غير معروف'
      };
  String _clock(int total) => '${(total ~/ 3600).toString().padLeft(2, '0')}:'
      '${((total % 3600) ~/ 60).toString().padLeft(2, '0')}:'
      '${(total % 60).toString().padLeft(2, '0')}';
  int? _parseClock(String text) {
    final m =
        RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$').firstMatch(text.trim());
    if (m == null) return null;
    final h = int.parse(m[1]!),
        min = int.parse(m[2]!),
        sec = int.parse(m[3] ?? '0');
    if (h > 24 || (h == 24 && (min > 0 || sec > 0)) || min > 59 || sec > 59) {
      return null;
    }
    return h * 3600 + min * 60 + sec;
  }

  String _newId() => 'item_${DateTime.now().microsecondsSinceEpoch}';
  Map<String, dynamic> _empty() => {
        'mode': 'draft',
        'title': 'جدول ${widget.weekTitle}',
        'timezone': 'Asia/Aden',
        'notes': '',
        'days': [
          for (var i = 0; i < 7; i++)
            {
              'day': i,
              'enabled': true,
              'title': _days[i],
              'notes': '',
              'slots': <Map<String, dynamic>>[]
            }
        ],
        'exceptions': <Map<String, dynamic>>[],
      };
  void _change(void Function(Map<String, dynamic>) edit) {
    if (!_staff || _busy) return;
    final copy = _clone(_plan);
    _undo.add(copy);
    if (_undo.length > 20) _undo.removeAt(0);
    _redo.clear();
    final next = _clone(_plan);
    edit(next);
    setState(() {
      _plan = next;
      _dirty = true;
      _error = null;
    });
  }

  void _undoRedo(bool backwards) {
    final src = backwards ? _undo : _redo;
    final dst = backwards ? _redo : _undo;
    if (src.isEmpty) return;
    dst.add(_clone(_plan));
    setState(() {
      _plan = src.removeLast();
      _dirty = true;
    });
  }

  Future<void> _identity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم حساب مؤسسي مؤكد');
      }
      final token = await user.getIdTokenResult();
      final inst = token.claims?['institutionId'], role = token.claims?['role'];
      if (inst is! String ||
          inst.isEmpty ||
          !const {'admin', 'teacher', 'student'}.contains(role)) {
        throw StateError('لا توجد عضوية مؤسسية صالحة');
      }
      if (!mounted) return;
      setState(() {
        _inst = inst;
        _role = role as String;
        _uid = user.uid;
      });
      if (_staff || _cohort.text.trim().isNotEmpty) await _load();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> fields = const {}]) async {
    if (_inst == null || FirebaseAuth.instance.currentUser?.uid != _uid) {
      throw StateError('انتهت جلسة المستخدم، أعد فتح الصفحة');
    }
    final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyDailySchedule')
        .call({
      'institutionId': _inst,
      'courseId': widget.courseId,
      'weekId': widget.weekId,
      'action': action,
      ...fields,
    });
    return Map<String, dynamic>.from(reply.data as Map);
  }

  Future<void> _reloadSafely() async {
    if (_dirty) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('هناك تعديلات محلية'),
                  content: const Text(
                      'إعادة التحميل ستستبدل التعديلات غير المرسلة. هل تريد المتابعة؟'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إبقاء تعديلاتي')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تحميل المعتمد'))
                  ]));
      if (confirmed != true) return;
    }
    await _load();
  }

  Future<void> _load() async {
    if (_busy || _inst == null) return;
    if (!_staff && _cohort.text.trim().isEmpty) {
      setState(() => _error = 'أدخل معرّف الشعبة المعتمدة أولًا');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final out = await _call(_staff ? 'list' : 'student',
          _staff ? {} : {'cohortId': _cohort.text.trim()});
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
      setState(() {
        _weekRevision = (out['weekRevision'] as num?)?.toInt() ?? 0;
        _scheduleRevision = (out['scheduleRevision'] as num?)?.toInt() ?? 0;
        _needsReview = out['needsReview'] == true;
        _requests = _rows(out['requests']);
        _departmentId = out['departmentId']?.toString();
        _plan = out['plan'] is Map
            ? Map<String, dynamic>.from(out['plan'] as Map)
            : _staff
                ? _empty()
                : {};
        _dirty = false;
        _undo.clear();
        _redo.clear();
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذّر فتح الجدول: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _planProperties() async {
    final title = TextEditingController(text: '${_plan['title'] ?? ''}');
    final timezone =
        TextEditingController(text: '${_plan['timezone'] ?? 'Asia/Aden'}');
    final notes = TextEditingController(text: '${_plan['notes'] ?? ''}');
    String mode = '${_plan['mode'] ?? 'draft'}';
    final changed = await showDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [title, timezone, notes],
            child: StatefulBuilder(
                builder: (ctx, refresh) => AlertDialog(
                        title: const Text('إعدادات الجدول الأسبوعي'),
                        content: SizedBox(
                            width: 520,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      controller: title,
                                      maxLength: 120,
                                      decoration: const InputDecoration(
                                          labelText: 'عنوان الجدول')),
                                  TextField(
                                      controller: timezone,
                                      maxLength: 64,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'المنطقة الزمنية IANA (مثل Asia/Aden)')),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: mode,
                                      items: [
                                        for (final m in const [
                                          'draft',
                                          'published',
                                          'hidden',
                                          'archived'
                                        ])
                                          DropdownMenuItem(
                                              value: m, child: Text(_mode(m)))
                                      ],
                                      onChanged: (m) {
                                        if (m != null) refresh(() => mode = m);
                                      },
                                      decoration: const InputDecoration(
                                          labelText: 'حالة نشر الجدول')),
                                  TextField(
                                      controller: notes,
                                      maxLength: 700,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                          labelText: 'ملاحظات عامة')),
                                  const Text(
                                      'ساعات الحصص أوقات محلية في المنطقة المحددة؛ الأوقات لا تُقرب إلى 5 دقائق.'),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('تطبيق محلي'))
                        ]))));
    if (changed == true && mounted) {
      _change((p) {
        p['title'] = title.text.trim();
        p['timezone'] = timezone.text.trim();
        p['notes'] = notes.text.trim();
        p['mode'] = mode;
      });
    }
    title.dispose();
    timezone.dispose();
    notes.dispose();
  }

  Future<void> _dayProperties() async {
    final current = _day;
    final title = TextEditingController(text: '${current['title']}');
    final notes = TextEditingController(text: '${current['notes']}');
    bool enabled = current['enabled'] == true;
    final changed = await showDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [title, notes],
            child: StatefulBuilder(
                builder: (ctx, refresh) => AlertDialog(
                        title: Text('تحرير يوم ${_days[_selectedDay]}'),
                        content: SizedBox(
                            width: 490,
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextField(
                                      controller: title,
                                      maxLength: 90,
                                      decoration: const InputDecoration(
                                          labelText: 'اسم اليوم المخصص')),
                                  TextField(
                                      controller: notes,
                                      maxLength: 400,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'الأهداف واليوميات والملاحظات')),
                                  SwitchListTile(
                                      title:
                                          const Text('تفعيل اليوم في الجدول'),
                                      value: enabled,
                                      onChanged: (v) =>
                                          refresh(() => enabled = v)),
                                ])),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('حفظ'))
                        ]))));
    if (changed == true && mounted) {
      _change((p) {
        final d = (p['days'] as List)[_selectedDay] as Map;
        d['enabled'] = enabled;
        d['title'] = title.text.trim();
        d['notes'] = notes.text.trim();
      });
    }
    title.dispose();
    notes.dispose();
  }

  Future<void> _slotDialog(
      {Map<String, dynamic>? source, int? exceptionIndex}) async {
    final current = source ?? {};
    final title = TextEditingController(text: '${current['title'] ?? ''}');
    final description =
        TextEditingController(text: '${current['description'] ?? ''}');
    final location =
        TextEditingController(text: '${current['location'] ?? ''}');
    final staffId = TextEditingController(text: '${current['staffId'] ?? ''}');
    final resourceId =
        TextEditingController(text: '${current['resourceId'] ?? ''}');
    final sessionId =
        TextEditingController(text: '${current['sessionId'] ?? ''}');
    final cohortId =
        TextEditingController(text: '${current['cohortId'] ?? ''}');
    final track = TextEditingController(text: '${current['track'] ?? 'main'}');
    final start = TextEditingController(
        text: _clock((current['startSecond'] as num?)?.toInt() ?? 32400));
    final end = TextEditingController(
        text: _clock((current['endSecond'] as num?)?.toInt() ?? 36000));
    final points = TextEditingController(text: '${current['points'] ?? 0}');
    final reminder =
        TextEditingController(text: '${current['reminderBeforeSeconds'] ?? 0}');
    String type = '${current['type'] ?? 'personal'}',
        color = '${current['color'] ?? 'navy'}';
    String lessonId = '${current['lessonId'] ?? ''}';
    bool visible = current['visible'] != false;
    String? validation;
    final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
                controllers: [
                  title,
                  description,
                  location,
                  staffId,
                  resourceId,
                  sessionId,
                  cohortId,
                  track,
                  start,
                  end,
                  points,
                  reminder
                ],
                child: StatefulBuilder(
                    builder: (ctx, refresh) => AlertDialog(
                            title: Text(source == null
                                ? 'إضافة نشاط إلى اليوم'
                                : 'تعديل الحصة أو النشاط'),
                            content: SizedBox(
                                width: 620,
                                child: SingleChildScrollView(
                                    child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                      if (validation != null)
                                        Text(validation!,
                                            style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .error)),
                                      TextField(
                                          controller: title,
                                          maxLength: 120,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'اسم الحصة أو النشاط')),
                                      AcademyDropdownFormField<String>(
                                          isExpanded: true,
                                          initialValue: type,
                                          decoration: const InputDecoration(
                                              labelText: 'نوع النشاط'),
                                          items: [
                                            for (final entry in _types.entries)
                                              DropdownMenuItem(
                                                  value: entry.key,
                                                  child: Text(entry.value))
                                          ],
                                          onChanged: (v) {
                                            if (v != null) {
                                              refresh(() => type = v);
                                            }
                                          }),
                                      Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          children: [
                                            SizedBox(
                                                width: 130,
                                                child: TextField(
                                                    inputFormatters: [
                                                      LengthLimitingTextInputFormatter(
                                                          TextLimits.short)
                                                    ],
                                                    controller: start,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'البداية HH:MM:SS'))),
                                            SizedBox(
                                                width: 130,
                                                child: TextField(
                                                    inputFormatters: [
                                                      LengthLimitingTextInputFormatter(
                                                          TextLimits.short)
                                                    ],
                                                    controller: end,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'النهاية HH:MM:SS'))),
                                            SizedBox(
                                                width: 180,
                                                child: TextField(
                                                    controller: track,
                                                    maxLength: 30,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'المسار / المجموعة'))),
                                          ]),
                                      if (widget.weekLessonIds.isNotEmpty)
                                        AcademyDropdownFormField<String>(
                                            isExpanded: true,
                                            initialValue: widget.weekLessonIds
                                                    .contains(lessonId)
                                                ? lessonId
                                                : '',
                                            decoration: const InputDecoration(
                                                labelText:
                                                    'ربط بدرس من الأسبوع (اختياري لغير الدرس)'),
                                            items: [
                                              const DropdownMenuItem(
                                                  value: '',
                                                  child: Text('لا يوجد ربط')),
                                              for (final id
                                                  in widget.weekLessonIds)
                                                DropdownMenuItem(
                                                    value: id, child: Text(id))
                                            ],
                                            onChanged: (v) => refresh(
                                                () => lessonId = v ?? '')),
                                      TextField(
                                          controller: description,
                                          maxLength: 350,
                                          maxLines: 2,
                                          decoration: const InputDecoration(
                                              labelText: 'تفاصيل النشاط')),
                                      TextField(
                                          controller: location,
                                          maxLength: 140,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'القاعة / الموقع / الرابط الوصفي')),
                                      const SizedBox(height: 8),
                                      const Text(
                                          'حجز مؤسسي اختياري: أدخل معرفات السجلات المعتمدة، وليس أسماء العرض. '
                                          'يُرفض الحجز المتداخل عند موافقة الإدارة. عدم إدخال أي معرف يعني أن النشاط تخطيطي فقط.'),
                                      Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          children: [
                                            SizedBox(
                                                width: 180,
                                                child: TextField(
                                                    controller: cohortId,
                                                    maxLength: 120,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'معرّف الشعبة الرسمي'))),
                                            SizedBox(
                                                width: 180,
                                                child: TextField(
                                                    controller: staffId,
                                                    maxLength: 120,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'معرّف المعلم المعتمد'))),
                                            SizedBox(
                                                width: 180,
                                                child: TextField(
                                                    controller: resourceId,
                                                    maxLength: 120,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'معرّف القاعة / المورد'))),
                                            SizedBox(
                                                width: 180,
                                                child: TextField(
                                                    controller: sessionId,
                                                    maxLength: 120,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'ربط حصة رسمية (اختياري)'))),
                                          ]),
                                      AcademyDropdownFormField<String>(
                                          isExpanded: true,
                                          initialValue: color,
                                          decoration: const InputDecoration(
                                              labelText: 'لون النشاط'),
                                          items: [
                                            for (final entry in _colors.entries)
                                              DropdownMenuItem(
                                                  value: entry.key,
                                                  child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(Icons.circle,
                                                            color: entry.value,
                                                            size: 16),
                                                        const SizedBox(
                                                            width: 8),
                                                        Text(entry.key)
                                                      ]))
                                          ],
                                          onChanged: (v) {
                                            if (v != null) {
                                              refresh(() => color = v);
                                            }
                                          }),
                                      Wrap(spacing: 12, children: [
                                        SizedBox(
                                            width: 130,
                                            child: TextField(
                                                inputFormatters: [
                                                  LengthLimitingTextInputFormatter(
                                                      TextLimits.short)
                                                ],
                                                controller: points,
                                                keyboardType:
                                                    TextInputType.number,
                                                decoration:
                                                    const InputDecoration(
                                                        labelText:
                                                            'نقاط تخطيطية'))),
                                        SizedBox(
                                            width: 165,
                                            child: TextField(
                                                inputFormatters: [
                                                  LengthLimitingTextInputFormatter(
                                                      TextLimits.short)
                                                ],
                                                controller: reminder,
                                                keyboardType:
                                                    TextInputType.number,
                                                decoration: const InputDecoration(
                                                    labelText:
                                                        'تنبيه قبل (ثانية)'))),
                                      ]),
                                      SwitchListTile(
                                          title: const Text(
                                              'إظهار النشاط في جدول الطالب'),
                                          value: visible,
                                          onChanged: (v) =>
                                              refresh(() => visible = v)),
                                      const Text(
                                          'قيمة التنبيه للجدولة فقط؛ لا تُرسل إشعارات Push من هذه الشاشة.'),
                                    ]))),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('إلغاء')),
                              FilledButton(
                                  onPressed: () {
                                    final a = _parseClock(start.text),
                                        b = _parseClock(end.text);
                                    if (a == null ||
                                        b == null ||
                                        b <= a ||
                                        title.text.trim().length < 2 ||
                                        track.text.trim().isEmpty ||
                                        (type == 'lesson' &&
                                            lessonId.isEmpty) ||
                                        (sessionId.text.trim().isNotEmpty &&
                                            (cohortId.text.trim().isEmpty ||
                                                staffId.text.trim().isEmpty ||
                                                resourceId.text
                                                    .trim()
                                                    .isEmpty)) ||
                                        int.tryParse(points.text) == null ||
                                        int.tryParse(reminder.text) == null ||
                                        int.parse(points.text) < 0 ||
                                        int.parse(points.text) > 1000 ||
                                        int.parse(reminder.text) < 0 ||
                                        int.parse(reminder.text) > 86400) {
                                      refresh(() => validation =
                                          'راجع الزمن والعنوان ورابط الدرس والنقاط؛ الحد الأدنى ثانية واحدة.');
                                      return;
                                    }
                                    Navigator.pop(ctx, true);
                                  },
                                  child: const Text('تطبيق التعديل'))
                            ]))));
    if (approved == true && mounted) {
      final item = <String, dynamic>{
        'id': source?['id'] ?? _newId(),
        'type': type,
        'startSecond': _parseClock(start.text)!,
        'endSecond': _parseClock(end.text)!,
        'track': track.text.trim(),
        'title': title.text.trim(),
        'description': description.text.trim(),
        'location': location.text.trim(),
        'lessonId': lessonId,
        'color': color,
        'visible': visible,
        'cohortId': cohortId.text.trim(),
        'staffId': staffId.text.trim(),
        'resourceId': resourceId.text.trim(),
        'sessionId': sessionId.text.trim(),
        'points': int.parse(points.text),
        'reminderBeforeSeconds': int.parse(reminder.text),
      };
      _change((p) {
        final target = exceptionIndex == null
            ? (p['days'] as List)[_selectedDay] as Map
            : (p['exceptions'] as List)[exceptionIndex] as Map;
        final entries = (target['slots'] as List).cast<dynamic>();
        final idx =
            entries.indexWhere((s) => s is Map && s['id'] == item['id']);
        if (idx < 0) {
          entries.add(item);
        } else {
          entries[idx] = item;
        }
        entries.sort((a, b) => ((a['startSecond'] as num).toInt())
            .compareTo((b['startSecond'] as num).toInt()));
      });
    }
    title.dispose();
    description.dispose();
    location.dispose();
    track.dispose();
    start.dispose();
    end.dispose();
    points.dispose();
    reminder.dispose();
    staffId.dispose();
    cohortId.dispose();
    resourceId.dispose();
    sessionId.dispose();
  }

  void _duplicateSlot(Map<String, dynamic> source, {int? exceptionIndex}) {
    final entries = exceptionIndex == null
        ? _slots
        : _rows(_exceptions[exceptionIndex]['slots']);
    final duration = (source['endSecond'] as num).toInt() -
        (source['startSecond'] as num).toInt();
    final occupied = entries
        .where((s) => s['track'] == source['track'])
        .toList()
      ..sort((a, b) =>
          (a['startSecond'] as num).compareTo(b['startSecond'] as num));
    var from = (source['endSecond'] as num).toInt();
    for (final entry in occupied) {
      final a = (entry['startSecond'] as num).toInt(),
          b = (entry['endSecond'] as num).toInt();
      if (from + duration <= a) break;
      if (from < b) from = b;
    }
    if (from + duration > 86400) {
      setState(() => _error = 'لا توجد مساحة زمنية كافية لنسخ هذه الحصة. '
          'يمكنك نسخها إلى يوم آخر من إعدادات اليوم.');
      return;
    }
    final item = _clone(source)
      ..['id'] = _newId()
      ..['startSecond'] = from
      ..['endSecond'] = from + duration
      ..['sessionId'] = '';
    _change((plan) {
      final target = exceptionIndex == null
          ? (plan['days'] as List)[_selectedDay] as Map
          : (plan['exceptions'] as List)[exceptionIndex] as Map;
      (target['slots'] as List).add(item);
      (target['slots'] as List).sort((a, b) =>
          (a['startSecond'] as num).compareTo(b['startSecond'] as num));
    });
  }

  Future<void> _shiftDay() async {
    final controller = TextEditingController(text: '0');
    final moved = await showDialog<int>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: const Text('تحريك جميع حصص اليوم بالثواني'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: controller,
                      keyboardType:
                          const TextInputType.numberWithOptions(signed: true),
                      decoration: const InputDecoration(
                          labelText: 'عدد الثواني (+ للتأخير، - للتقديم)'),
                      autofocus: true),
                  const Text(
                      'يحافظ التحريك على مدد الأنشطة والفروق الزمنية والمسارات. '
                      'لا يُسمح بخروج أي نشاط عن اليوم المحدد.'),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(
                          ctx, int.tryParse(controller.text.trim())),
                      child: const Text('تطبيق'))
                ])));
    controller.dispose();
    if (moved == null || moved == 0 || !mounted) return;
    final entries = _slots;
    if (moved.abs() > 86400 ||
        entries.any((s) =>
            (s['startSecond'] as num).toInt() + moved < 0 ||
            (s['endSecond'] as num).toInt() + moved > 86400)) {
      setState(() => _error =
          'التحريك يتجاوز حدود اليوم. اختر قيمة أخرى أو عدّل حصصًا منفردة.');
      return;
    }
    final linked = entries.any((s) => '${s['sessionId'] ?? ''}'.isNotEmpty);
    if (linked && !await _officialDetachWarning('تحريك اليوم كاملًا')) return;
    _change((plan) {
      final items =
          ((plan['days'] as List)[_selectedDay] as Map)['slots'] as List;
      for (final row in items) {
        row['startSecond'] = (row['startSecond'] as num).toInt() + moved;
        row['endSecond'] = (row['endSecond'] as num).toInt() + moved;
        if (linked) row['sessionId'] = '';
      }
    });
  }

  void _removeSlot(String id, {int? exceptionIndex}) => _change((p) {
        final target = exceptionIndex == null
            ? (p['days'] as List)[_selectedDay] as Map
            : (p['exceptions'] as List)[exceptionIndex] as Map;
        (target['slots'] as List)
            .removeWhere((slot) => slot is Map && slot['id'] == id);
      });
  Future<bool> _officialDetachWarning(String label) async {
    final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('حصة رسمية مرتبطة'),
              content: Text(
                  '$label سيغيّر وقت الحصة أو يومها. سيتم فصل معرّف الحصة الرسمية '
                  'عن النشاط المحلي فقط، دون تغيير سجل الحضور الأصلي. تبقى حجوزات المعلم '
                  'والشعبة والقاعة خاضعة للفحص والاعتماد المؤسسي. هل توافق؟'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('فصل الربط وتعديل المسودة'))
              ],
            ));
    return accepted == true;
  }

  Future<void> _visualMove(String id, String track, int targetSecond,
      {int? targetDay}) async {
    if (!_staff || _busy || !_ready) return;
    final newDay = targetDay ?? _selectedDay;
    final found = _slots.where((row) => row['id'] == id).toList();
    if (found.isEmpty) return;
    final item = found.first;
    final changing = newDay != _selectedDay ||
        (item['startSecond'] as num).toInt() != targetSecond ||
        '${item['track']}' != track;
    final official = changing && '${item['sessionId'] ?? ''}'.isNotEmpty;
    if (official && !await _officialDetachWarning('نقل النشاط')) return;
    try {
      final updated = AcademySchedulePlacement.move(_plan,
          id: id,
          sourceDay: _selectedDay,
          targetDay: newDay,
          track: track,
          startSecond: targetSecond,
          detachOfficialSession: official);
      _change((p) {
        p.clear();
        p.addAll(updated);
      });
      if (mounted && newDay != _selectedDay) {
        setState(() => _selectedDay = newDay);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'لم يُنفذ النقل: ${describeError(e)}');
      }
    }
  }

  Future<void> _visualResize(String id, int deltaSeconds) async {
    if (!_staff || _busy || !_ready) return;
    final found = _slots.where((row) => row['id'] == id).toList();
    if (found.isEmpty) return;
    final official =
        deltaSeconds != 0 && '${found.first['sessionId'] ?? ''}'.isNotEmpty;
    if (official && !await _officialDetachWarning('تمديد أو تقليص النشاط')) {
      return;
    }
    try {
      final updated = AcademySchedulePlacement.resize(_plan,
          id: id,
          day: _selectedDay,
          deltaSeconds: deltaSeconds,
          detachOfficialSession: official);
      _change((p) {
        p.clear();
        p.addAll(updated);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'لا يمكن تعديل المدة: ${describeError(e)}');
      }
    }
  }

  Future<void> _copyDay() async {
    final to = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
                title: const Text('نسخ حصص هذا اليوم إلى يوم آخر'),
                children: [
                  for (var i = 0; i < 7; i++)
                    if (i != _selectedDay)
                      SimpleDialogOption(
                          onPressed: () => Navigator.pop(ctx, i),
                          child: Text(_days[i]))
                ]));
    if (to == null || !mounted) return;
    try {
      final tick = DateTime.now().microsecondsSinceEpoch;
      final updated = AcademySchedulePlacement.copyDay(_plan,
          sourceDay: _selectedDay,
          targetDays: {to},
          replaceExisting: true,
          newId: (day, index) => 'copy_${tick}_${day}_$index');
      _change((p) {
        p.clear();
        p.addAll(updated);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذّر نسخ اليوم: ${describeError(e)}');
      }
    }
  }

  Future<void> _copyDayToMany() async {
    if (!_staff || _busy) return;
    final targets = <int>{};
    bool replace = false;
    final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                  title: const Text('نسخ قالب اليوم إلى عدة أيام'),
                  content: SizedBox(
                      width: 390,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'حدد الأيام المطلوبة. تعني الدمج الإضافة دون حذف القديم، '
                            'ويُرفض أي تعارض زمني. أما الاستبدال فيحذف أنشطة الأيام المختارة محليًا.'),
                        for (var i = 0; i < 7; i++)
                          if (i != _selectedDay &&
                              _weekDays[i]['enabled'] == true)
                            CheckboxListTile(
                                title: Text(_days[i]),
                                value: targets.contains(i),
                                onChanged: (checked) => refresh(() {
                                      if (checked == true) {
                                        targets.add(i);
                                      } else {
                                        targets.remove(i);
                                      }
                                    })),
                        SwitchListTile(
                            value: replace,
                            title: const Text('استبدال أنشطة الأيام المستهدفة'),
                            onChanged: (checked) =>
                                refresh(() => replace = checked)),
                        const Text(
                            'تُنشأ معرّفات جديدة للأنشطة ويُفصل ربط الحصة الرسمية المنسوخة. '
                            'تظل الموارد بحاجة لفحص تعارضات واعتماد إداري قبل النشر.'),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: targets.isEmpty
                            ? null
                            : () => Navigator.pop(ctx, true),
                        child: const Text('نسخ إلى الأيام المختارة'))
                  ],
                )));
    if (accepted != true || !mounted) return;
    try {
      final tick = DateTime.now().microsecondsSinceEpoch;
      final updated = AcademySchedulePlacement.copyDay(_plan,
          sourceDay: _selectedDay,
          targetDays: targets,
          replaceExisting: replace,
          newId: (day, index) => 'copy_${tick}_${day}_$index');
      _change((p) {
        p.clear();
        p.addAll(updated);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذّر نسخ قالب اليوم: ${describeError(e)}');
      }
    }
  }

  Future<void> _addException() async {
    if (widget.startOn.isEmpty || widget.endOn.isEmpty) {
      setState(() => _error =
          'يجب اعتماد تاريخ بداية ونهاية الأسبوع أولًا لإضافة استثناء مؤرخ');
      return;
    }
    final first = DateTime.tryParse(widget.startOn);
    final last = DateTime.tryParse(widget.endOn);
    if (first == null || last == null || !last.isAfter(first)) return;
    final picked = await showDatePicker(
        context: context,
        firstDate: first,
        lastDate: last.subtract(const Duration(days: 1)),
        initialDate: first);
    if (picked == null || !mounted) return;
    final date = picked.toIso8601String().substring(0, 10);
    if (_exceptions.any((x) => x['date'] == date)) {
      setState(() => _error = 'هذا التاريخ لديه استثناء بالفعل');
      return;
    }
    final reason = TextEditingController();
    bool closed = true;
    final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [reason],
            child: StatefulBuilder(
                builder: (ctx, refresh) => AlertDialog(
                        title: Text('استثناء يوم $date'),
                        content:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextField(
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.short)
                              ],
                              controller: reason,
                              decoration: const InputDecoration(
                                  labelText: 'سبب العطلة أو التعويض')),
                          SwitchListTile(
                              title: const Text('إغلاق هذا اليوم (عطلة)'),
                              value: closed,
                              onChanged: (v) => refresh(() => closed = v)),
                          const Text(
                              'عند إلغاء الإغلاق يمكنك إضافة حصص تعويضية للاستثناء.'),
                        ]),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(
                                  ctx, reason.text.trim().length >= 2),
                              child: const Text('إضافة الاستثناء'))
                        ]))));
    if (approved == true && mounted) {
      _change((p) {
        (p['exceptions'] as List).add({
          'date': date,
          'day': (picked.weekday + 6) % 7,
          'closed': closed,
          'reason': reason.text.trim(),
          'slots': <Map<String, dynamic>>[],
        });
      });
    }
    reason.dispose();
  }

  Future<String?> _askReason(String title, {String? initial}) async {
    final field = TextEditingController(text: initial ?? '');
    final reason = await showDialog<String>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [field],
            child: AlertDialog(
                title: Text(title),
                content: TextField(
                    controller: field,
                    maxLength: 600,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: 'السبب الموثق (8 أحرف على الأقل)')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, field.text.trim()),
                      child: const Text('تأكيد'))
                ])));
    field.dispose();
    return reason != null && reason.length >= 8 ? reason : null;
  }

  Future<void> _submit() async {
    if (_busy || !_staff) return;
    final reason = await _askReason('إرسال جدول اليوميات للمراجعة الإدارية');
    if (reason == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var submitted = false;
    try {
      await _call('propose', {
        'plan': _plan,
        'reason': reason,
        'expectedWeekRevision': _weekRevision,
        'expectedScheduleRevision': _scheduleRevision
      });
      submitted = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'أُرسل المقترح للمراجعة. لن يتغير جدول الطلاب حتى الاعتماد.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            'تعذر إرسال الخطة؛ تحقق من التعارضات والحقول: ${describeError(e)}');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (submitted) await _load();
      }
    }
  }

  Future<void> _decide(Map<String, dynamic> request, String action) async {
    if (_dirty) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('هناك تعديلات لم تُرسل'),
                  content: const Text(
                      'قرار المراجعة سيعيد تحميل النسخة المعتمدة. تأكد من أنك لا تريد الاحتفاظ بتعديلاتك المحلية.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('متابعة المراجعة'))
                  ]));
      if (confirmed != true) return;
    }
    final reason =
        action == 'reject' ? await _askReason('سبب رفض خطة اليوميات') : null;
    if (action == 'reject' && reason == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var decided = false;
    try {
      await _call(action, {
        'requestId': request['requestId'],
        'expectedRevision': request['revision'],
        if (reason != null) 'decisionReason': reason
      });
      decided = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('حُفظ قرار المراجعة في سجل التدقيق.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر اتخاذ القرار: ${describeError(e)}');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (decided) await _load();
      }
    }
  }

  Future<void> _showReport({bool export = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response =
          await _call('report', {'format': export ? 'csv' : 'summary'});
      if (!mounted) return;
      if (export) {
        await Clipboard.setData(
            ClipboardData(text: '${response['csv'] ?? ''}'));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('نُسخ CSV الكامل لهذا الأسبوع إلى الحافظة.')));
        }
      } else {
        final values = Map<String, dynamic>.from(response['statistics'] as Map);
        await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('مؤشرات عبء الجدول'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('الأيام المفعلة: ${values['days']}'),
                      Text('الحصص والأنشطة: ${values['slots']}'),
                      Text('الأنشطة الظاهرة: ${values['visible']}'),
                      Text('الزمن المخطط بالثواني: ${values['totalSeconds']}'),
                      Text(
                          'المسارات: ${(values['tracks'] as List?)?.join('، ') ?? ''}'),
                      Text('الاستثناءات: ${values['exceptions']}'),
                      const SizedBox(height: 8),
                      const Text(
                          'هذا تقرير تخطيط لا يشمل حضور الطلاب أو درجاتهم الرسمية.'),
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق'))
                    ]));
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر التقرير: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preflight() async {
    if (!_staff || !_ready || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _call('preview', {
        'plan': _plan,
        'expectedWeekRevision': _weekRevision,
        'expectedScheduleRevision': _scheduleRevision,
      });
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('نتيجة الفحص المسبق للجدول'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.verified_outlined,
                        size: 32, color: Colors.green),
                    Text('الأنشطة: ${result['counts']?['slots'] ?? 0}'),
                    Text(
                        'حجوزات الموارد: ${result['reservedOccurrences'] ?? 0}'),
                    Text(
                        'الحصص الرسمية المقارَنة: ${result['officialSessionsChecked'] ?? 0}'),
                    Text(
                        'سجلات الموارد/الأيام: ${result['reservedResourceDays'] ?? 0}'),
                    const Text(
                        'لا يوجد تعارض لحظة الفحص. تُعاد مراجعة جميع القيود '
                        'عند الاعتماد النهائي، وقد يتغير توافر القاعة أو المعلم.'),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'فشل فحص الصلاحيات أو التعارضات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveFormat(String format) async {
    if (!_staff || _inst == null) return;
    // Only fetch server-approved exports. Never label the local dirty draft as approved.
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await _call('report', {'format': format});
      final payload = response[format == 'xlsx' ? 'xlsxBase64' : format];
      if (payload is! String || payload.isEmpty) {
        throw StateError('التقرير المعتمد فارغ');
      }
      final extension =
          format == 'ics' ? 'ics' : (format == 'xlsx' ? 'xlsx' : 'csv');
      final bytes = format == 'xlsx'
          ? base64Decode(payload)
          : Uint8List.fromList(utf8.encode(payload));
      final filename = 'academy_${widget.courseId}_${widget.weekId}.$extension';
      final path = await FilePicker.platform.saveFile(
          dialogTitle:
              format == 'ics' ? 'تصدير تقويم الأسبوع' : 'تصدير بيانات الجدول',
          fileName: filename,
          type: FileType.custom,
          allowedExtensions: [extension],
          bytes: bytes);
      if (!mounted) return;
      if (path == null) {
        return; // User cancelled; never report a successful export.
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'تم إرسال ملف $extension المعتمد للحفظ. ملفات ICS للتصدير الأحادي، وليست مزامنة تلقائية.')));
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر تصدير الملف المعتمد: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _printSchedule() async {
    if (!_staff || _inst == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Read the approved schedule again: do not accidentally print local draft edits.
      final response = await _call('list');
      final plan = response['plan'];
      if (plan is! Map) throw StateError('لم يُعتمد جدول للطباعة');
      final title = '${plan['title'] ?? widget.weekTitle}';
      final content = StringBuffer('# $title\n');
      content.writeln('الأسبوع: ${widget.weekTitle}');
      content.writeln(
          'بداية الأسبوع: ${widget.startOn} — نهاية الأسبوع: ${widget.endOn}');
      content.writeln(
          'هذا جدول أنشطة معتمد داخلياً وليس سجل حضور أو درجات رسمية.');
      for (final day in _rows(plan['days'])) {
        if (day['enabled'] != true) continue;
        content.writeln(
            '\n# ${_days[(day['day'] as num).toInt()]} — ${day['title'] ?? ''}');
        for (final slot in _rows(day['slots'])) {
          content.writeln('${_clock((slot['startSecond'] as num).toInt())}–'
              '${_clock((slot['endSecond'] as num).toInt())}  '
              '${slot['title']}  [${_kind('${slot['type']}')}]  ${slot['location'] ?? ''}');
        }
      }
      for (final exception in _rows(plan['exceptions'])) {
        content.writeln('\n# ${exception['date']} — ${exception['reason']}');
        if (exception['closed'] == true) content.writeln('عطلة / إغلاق');
        for (final slot in _rows(exception['slots'])) {
          content.writeln('${_clock((slot['startSecond'] as num).toInt())}–'
              '${_clock((slot['endSecond'] as num).toInt())}  ${slot['title']}');
        }
      }
      final bytes = await BookPdfExport.render(content.toString());
      await Printing.layoutPdf(
          onLayout: (_) async => bytes, name: 'academy_week_schedule');
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر طباعة الجدول المعتمد: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showProposal(Map<String, dynamic> request) async {
    final candidate = Map<String, dynamic>.from(request['plan'] as Map? ?? {});
    final days = _rows(candidate['days']);
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('معاينة الخطة المقدمة للمراجعة'),
                content: SizedBox(
                    width: 560,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('العنوان: ${candidate['title']}'),
                          Text('الحالة: ${_mode('${candidate['mode']}')}'),
                          Text('السبب: ${request['reason']}'),
                          Text('منطقة التوقيت: ${candidate['timezone']}'),
                          for (final day in days)
                            ListTile(
                                dense: true,
                                title: Text(_days[day['day'] as int]),
                                subtitle: Text(
                                    'الأنشطة: ${(day['slots'] as List?)?.length ?? 0} • '
                                    '${day['enabled'] == true ? 'مفعّل' : 'متوقف'}')),
                          Text(
                              'الاستثناءات: ${(candidate['exceptions'] as List?)?.length ?? 0}'),
                        ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  String? _officialSlotDate(int? exceptionIndex) {
    if (exceptionIndex != null) return '${_exceptions[exceptionIndex]['date']}';
    final start = DateTime.tryParse(widget.startOn),
        end = DateTime.tryParse(widget.endOn);
    if (start == null || end == null) return null;
    for (var d = start; d.isBefore(end); d = d.add(const Duration(days: 1))) {
      if (d.weekday - 1 == _selectedDay) {
        return d.toIso8601String().substring(0, 10);
      }
    }
    return null;
  }

  Future<void> _openOfficialAttendance(Map<String, dynamic> slot,
      {int? exceptionIndex}) async {
    if (!_staff || _inst == null || _departmentId == null) return;
    final sessionId = '${slot['sessionId'] ?? ''}',
        date = _officialSlotDate(exceptionIndex);
    if (sessionId.isEmpty || date == null) {
      setState(() => _error = 'لا توجد حصة رسمية أو تاريخ مرتبط بهذا النشاط.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AcademyAttendanceScreen(
            institutionId: _inst!,
            departmentId: _departmentId!,
            role: _role!,
            initialSessionId: sessionId,
            initialDate: date)));
  }

  Widget _slotCard(Map<String, dynamic> slot, {int? exceptionIndex}) {
    final color = _colors[slot['color']] ?? _colors['navy']!;
    return Card(
        child: ListTile(
      leading: CircleAvatar(
          backgroundColor: color,
          child: const Icon(Icons.event, color: Colors.white)),
      title: Text('${slot['title']}  •  ${_kind(slot['type']?.toString())}'),
      subtitle: Text('${_clock((slot['startSecond'] as num).toInt())} – '
          '${_clock((slot['endSecond'] as num).toInt())} • '
          'المسار ${slot['track']} • ${slot['location'] ?? ''}'
          '${slot['visible'] == false ? ' • مخفي عن الطالب' : ''}'
          '${_staff && '${slot['staffId'] ?? ''}'.isNotEmpty ? ' • معلم: ${slot['staffId']}' : ''}'
          '${_staff && '${slot['cohortId'] ?? ''}'.isNotEmpty ? ' • شعبة: ${slot['cohortId']}' : ''}'
          '${_staff && '${slot['resourceId'] ?? ''}'.isNotEmpty ? ' • قاعة/مورد: ${slot['resourceId']}' : ''}'
          '${_staff && '${slot['sessionId'] ?? ''}'.isNotEmpty ? ' • حصة رسمية: ${slot['sessionId']}' : ''}'),
      trailing: _staff
          ? Wrap(children: [
              if ('${slot['sessionId'] ?? ''}'.isNotEmpty &&
                  _departmentId != null)
                IconButton(
                    tooltip: 'فتح سجل حضور الحصة الرسمية',
                    icon: const Icon(Icons.fact_check_outlined),
                    onPressed: _busy
                        ? null
                        : () => _openOfficialAttendance(slot,
                            exceptionIndex: exceptionIndex)),
              IconButton(
                  tooltip: 'نسخ النشاط إلى أول وقت متاح',
                  icon: const Icon(Icons.content_copy_outlined),
                  onPressed: _busy
                      ? null
                      : () =>
                          _duplicateSlot(slot, exceptionIndex: exceptionIndex)),
              IconButton(
                  tooltip: 'تعديل',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _busy
                      ? null
                      : () => _slotDialog(
                          source: slot, exceptionIndex: exceptionIndex)),
              IconButton(
                  tooltip: 'حذف النشاط',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy
                      ? null
                      : () => _removeSlot('${slot['id']}',
                          exceptionIndex: exceptionIndex)),
            ])
          : null,
    ));
  }

  Widget _exceptionCard(Map<String, dynamic> exception, int index) {
    final closed = exception['closed'] == true;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ListTile(
                  leading: Icon(closed ? Icons.event_busy : Icons.event_repeat),
                  title: Text(
                      '${exception['date']} — ${closed ? 'عطلة / إيقاف' : 'برنامج استثنائي'}'),
                  subtitle: Text('${exception['reason']}'),
                  trailing: _staff
                      ? IconButton(
                          tooltip: 'حذف الاستثناء',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _change(
                              (p) => (p['exceptions'] as List).removeAt(index)))
                      : null),
              if (!closed) ...[
                for (final slot in _rows(exception['slots']))
                  _slotCard(slot, exceptionIndex: index),
                if (_staff)
                  OutlinedButton.icon(
                      onPressed: () => _slotDialog(exceptionIndex: index),
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة جلسة تعويضية')),
              ],
            ])));
  }

  @override
  Widget build(BuildContext context) {
    final pending = _requests.where((r) => r['status'] == 'submitted').toList();
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Theme(
            data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
            child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('استوديو الجداول واليوميات'),
                  actions: [
                    IconButton(
                        tooltip: 'تحديث من الخادم',
                        onPressed: _busy ? null : _reloadSafely,
                        icon: const Icon(Icons.refresh_outlined))
                  ]),
              body: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: AcademyProgramVisualIdentity.backgroundFor(
                          Theme.of(context))),
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                            gradient:
                                AcademyProgramVisualIdentity.navigationFor(
                                    Theme.of(context)),
                            borderRadius:
                                AcademyDesignMetrics.scaled(context, 20)),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.edit_calendar_outlined,
                                  color: Colors.white, size: 32),
                              Text(widget.weekTitle,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              const Text(
                                  'أنشئ جدولك بحرية: حصص، مهام، دراسة، استراحات، مسارات متوازية، '
                                  'قوالب يومية، وتعويضات؛ مع توقيت حتى الثانية، وحجوزات موارد مدققة، ومراجعة مؤسسية.',
                                  style: TextStyle(color: Colors.white70)),
                            ])),
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null)
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(_error!))),
                    if (!_staff && _role == 'student') ...[
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: _cohort,
                          decoration: const InputDecoration(
                              labelText: 'معرّف الشعبة المسجل بها رسميًا')),
                      FilledButton(
                          onPressed: _busy ? null : _load,
                          child: const Text('عرض جدولي المعتمد')),
                    ],
                    if (_role == 'student' &&
                        _inst != null &&
                        _plan.isEmpty &&
                        _error == null &&
                        !_busy)
                      const Card(
                          child: Padding(
                              padding: EdgeInsets.all(15),
                              child: Text(
                                  'لا يوجد جدول يومي منشور ومتّاح لهذا الأسبوع.'))),
                    if (_ready) ...[
                      const SizedBox(height: 12),
                      if (_needsReview)
                        const Card(
                            child: ListTile(
                                leading: Icon(Icons.warning_amber),
                                title: Text(
                                    'تغيّرت خطة الأسبوع منذ اعتماد اليوميات'),
                                subtitle: Text(
                                    'يجب مراجعة جدول الأيام وإعادة اعتماده.'))),
                      Text('${_plan['title']} — ${_mode('${_plan['mode']}')}',
                          style: Theme.of(context).textTheme.titleLarge),
                      Text(
                          'المنطقة: ${_plan['timezone']} • إصدار الجدول: $_scheduleRevision '
                          '• إصدار الأسبوع: $_weekRevision'),
                      if (_dirty)
                        const Text(
                            'تعديلات محلية غير معتمدة — لن يراها الطلاب حتى موافقة الإدارة.'),
                      const SizedBox(height: 9),
                      FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          AcademyCalendarConnectScreen(
                                              courseId: widget.courseId,
                                              weekId: widget.weekId,
                                              cohortId: widget.cohortId))),
                          icon: const Icon(Icons.sync_alt),
                          label: const Text('Google / Outlook والتنبيهات')),
                      const SizedBox(height: 8),
                      if (_staff)
                        HorizonFlow(spacing: 8, runSpacing: 8, children: [
                          FilledButton.icon(
                              onPressed: _busy ? null : _planProperties,
                              icon: const Icon(Icons.tune),
                              label: const Text('إعدادات الجدول')),
                          FilledButton.icon(
                              onPressed: _busy ? null : _submit,
                              icon: const Icon(Icons.send_outlined),
                              label: const Text('تقديم للمراجعة')),
                          OutlinedButton.icon(
                              onPressed: _busy ? null : _preflight,
                              icon: const Icon(Icons.fact_check_outlined),
                              label: const Text('فحص التعارضات')),
                          OutlinedButton.icon(
                              onPressed:
                                  _undo.isEmpty ? null : () => _undoRedo(true),
                              icon: const Icon(Icons.undo),
                              label: const Text('تراجع')),
                          OutlinedButton.icon(
                              onPressed:
                                  _redo.isEmpty ? null : () => _undoRedo(false),
                              icon: const Icon(Icons.redo),
                              label: const Text('إعادة')),
                          OutlinedButton.icon(
                              onPressed: _busy ? null : () => _showReport(),
                              icon: const Icon(Icons.analytics_outlined),
                              label: const Text('تقرير الجدول')),
                          OutlinedButton.icon(
                              onPressed:
                                  _busy ? null : () => _saveFormat('csv'),
                              icon: const Icon(Icons.table_view_outlined),
                              label: const Text('حفظ CSV')),
                          OutlinedButton.icon(
                              onPressed:
                                  _busy ? null : () => _saveFormat('xlsx'),
                              icon: const Icon(Icons.grid_on_outlined),
                              label: const Text('Excel XLSX')),
                          OutlinedButton.icon(
                              onPressed:
                                  _busy ? null : () => _saveFormat('ics'),
                              icon: const Icon(Icons.calendar_month_outlined),
                              label: const Text('تقويم ICS')),
                          OutlinedButton.icon(
                              onPressed: _busy ? null : _printSchedule,
                              icon: const Icon(Icons.print_outlined),
                              label: const Text('طباعة PDF')),
                        ]),
                      if (_staff && pending.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text('طلبات الاعتماد المؤسسي',
                            style: Theme.of(context).textTheme.titleMedium),
                        for (final req in pending)
                          Card(
                              child: ListTile(
                                  title: Text('${req['plan']?['title']}'),
                                  subtitle: Text(
                                      '${req['reason']} • المقدم: ${req['requestedByUid']}'),
                                  onTap: () => _showProposal(req),
                                  trailing: PopupMenuButton<String>(
                                      onSelected: (action) =>
                                          _decide(req, action),
                                      itemBuilder: (ctx) => [
                                            if (_role == 'admin' &&
                                                req['requestedByUid'] != _uid)
                                              const PopupMenuItem(
                                                  value: 'approve',
                                                  child: Text('اعتماد')),
                                            if (_role == 'admin' &&
                                                req['requestedByUid'] != _uid)
                                              const PopupMenuItem(
                                                  value: 'reject',
                                                  child: Text('رفض مع السبب')),
                                            if (req['requestedByUid'] == _uid)
                                              const PopupMenuItem(
                                                  value: 'cancel',
                                                  child: Text('إلغاء الطلب')),
                                          ]))),
                      ],
                      const SizedBox(height: 12),
                      SizedBox(
                          height: 52,
                          child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                for (var index = 0; index < 7; index++)
                                  Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                          end: 6),
                                      child: DragTarget<String>(
                                          onWillAcceptWithDetails: (_) =>
                                              _staff &&
                                              !_busy &&
                                              _weekDays[index]['enabled'] ==
                                                  true,
                                          onAcceptWithDetails: (details) {
                                            final matches = _slots
                                                .where((row) =>
                                                    row['id'] == details.data)
                                                .toList();
                                            if (matches.isNotEmpty) {
                                              _visualMove(
                                                  details.data,
                                                  '${matches.first['track']}',
                                                  (matches.first['startSecond']
                                                          as num)
                                                      .toInt(),
                                                  targetDay: index);
                                            }
                                          },
                                          builder: (ctx, candidates,
                                                  rejected) =>
                                              ChoiceChip(
                                                  label: Text(candidates
                                                          .isNotEmpty
                                                      ? 'إسقاط ← ${_days[index]}'
                                                      : _days[index]),
                                                  selected:
                                                      _selectedDay == index,
                                                  onSelected: (_) => setState(
                                                      () => _selectedDay =
                                                          index)))),
                              ])),
                      const SizedBox(height: 8),
                      if (_staff)
                        HorizonFlow(spacing: 8, runSpacing: 8, children: [
                          OutlinedButton.icon(
                              onPressed: _dayProperties,
                              icon: const Icon(Icons.settings_outlined),
                              label: const Text('ضبط اليوم')),
                          FilledButton.icon(
                              onPressed: () => _slotDialog(),
                              icon: const Icon(Icons.add_circle_outline),
                              label: const Text('حصة / نشاط جديد')),
                          OutlinedButton.icon(
                              onPressed: _copyDay,
                              icon: const Icon(Icons.copy_all_outlined),
                              label: const Text('نسخ اليوم')),
                          OutlinedButton.icon(
                              onPressed: _copyDayToMany,
                              icon: const Icon(Icons.library_add_outlined),
                              label: const Text('نسخ لأيام متعددة')),
                          OutlinedButton.icon(
                              onPressed: _shiftDay,
                              icon: const Icon(Icons.more_time_outlined),
                              label: const Text('تحريك اليوم بالثواني')),
                          OutlinedButton.icon(
                              onPressed: () => _change((p) {
                                    ((p['days'] as List)[_selectedDay]
                                        as Map)['slots'] = [];
                                  }),
                              icon: const Icon(Icons.clear_all_outlined),
                              label: const Text('تفريغ اليوم')),
                        ]),
                      if (_staff)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SwitchListTile.adaptive(
                                          title: const Text(
                                              'المصمم البصري بالسحب والإفلات'),
                                          subtitle: const Text(
                                              'تحريك الحصص في شبكة زمنية، تغيير المسارات، تمديد وتقليص المدد'),
                                          value: _visualEditor,
                                          onChanged: (v) => setState(
                                              () => _visualEditor = v)),
                                      if (_visualEditor)
                                        Wrap(
                                            spacing: 8,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              const Text('دقة شبكة الإسقاط:'),
                                              AcademyDropdown<int>(
                                                  value: _gridStepSeconds,
                                                  items: const [
                                                    300,
                                                    900,
                                                    1800,
                                                    3600
                                                  ]
                                                      .map((n) => DropdownMenuItem(
                                                          value: n,
                                                          child: Text(n == 300
                                                              ? '5 دقائق'
                                                              : n == 900
                                                                  ? '15 دقيقة'
                                                                  : n == 1800
                                                                      ? '30 دقيقة'
                                                                      : 'ساعة')))
                                                      .toList(),
                                                  onChanged: (v) {
                                                    if (v != null) {
                                                      setState(() =>
                                                          _gridStepSeconds = v);
                                                    }
                                                  }),
                                              FilterChip(
                                                  label:
                                                      const Text('عرض 24 ساعة'),
                                                  selected: _fullDayGrid,
                                                  onSelected: (v) => setState(
                                                      () => _fullDayGrid = v)),
                                            ]),
                                    ]))),
                      if (_staff && _visualEditor && _day['enabled'] == true)
                        AcademyTimetableGrid(
                            slots: _slots,
                            stepSeconds: _gridStepSeconds,
                            fullDay: _fullDayGrid,
                            editable: !_busy,
                            onMove: (id, track, time) =>
                                _visualMove(id, track, time),
                            onResize: (id, seconds) =>
                                _visualResize(id, seconds),
                            onEdit: (slot) => _slotDialog(source: slot)),
                      const SizedBox(height: 6),
                      Card(
                          child: ListTile(
                              title: Text(
                                  '${_day['title'] ?? _days[_selectedDay]}'
                                  '${_day['enabled'] == false ? ' — متوقف' : ''}'),
                              subtitle: Text(
                                  '${_day['notes'] ?? ''} • ${_displaySlots.length} نشاط • '
                                  '${_displaySlots.fold<int>(0, (sum, s) => sum + (s['endSecond'] as num).toInt() - (s['startSecond'] as num).toInt())} ثانية مخططة'))),
                      if (_dailyException != null)
                        Card(
                            child: ListTile(
                                leading: const Icon(Icons.event_busy_outlined),
                                title: Text(_dailyException!['closed'] == true
                                    ? 'هذا اليوم مغلق بقرار استثنائي'
                                    : 'جدول تعويضي يحل محل جدول اليوم'),
                                subtitle:
                                    Text('${_dailyException!['reason']}'))),
                      for (final slot in _displaySlots) _slotCard(slot),
                      if (_displaySlots.isEmpty)
                        const Card(
                            child: Padding(
                                padding: EdgeInsets.all(15),
                                child: Text(
                                    'اليوم فارغ: أضف الأنشطة وحدد أوقاتها ومساراتها بحرية.'))),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: Text('العطلات والتعويضات والاستثناءات',
                                style:
                                    Theme.of(context).textTheme.titleMedium)),
                        if (_staff)
                          IconButton(
                              tooltip: 'إضافة استثناء',
                              onPressed: _addException,
                              icon: const Icon(Icons.add))
                      ]),
                      for (var i = 0; i < _exceptions.length; i++)
                        _exceptionCard(_exceptions[i], i),
                      const SizedBox(height: 10),
                      const Card(
                          child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                  'هذا جدول تخطيطي موثق؛ لا يسجل حضور الطالب ولا يصدر درجات. '
                                  'فتح الدروس والواجبات يتم عبر خدماتها المصرح لها. '
                                  'التنبيهات هنا إعدادات تخطيطية وليست إشعارات هاتف مفعّلة.'))),
                    ],
                  ])),
            )));
  }
}
