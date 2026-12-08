import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/export/safe_csv.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_daily_schedule_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Institutional governed course-week planner. The selected week controls
/// scheduling, but NOT access to published lessons in other services.
/// Live admission, enrollment and unit gates are rechecked in the callable.
class AcademyWeekControlScreen extends StatefulWidget {
  const AcademyWeekControlScreen(
      {super.key, required this.courseId, required this.courseTitle});
  final String courseId;
  final String courseTitle;
  @override
  State<AcademyWeekControlScreen> createState() => _AcademyWeekControlState();
}

class _AcademyWeekControlState extends State<AcademyWeekControlScreen> {
  final _cohort = TextEditingController();
  final _search = TextEditingController();
  String? _inst, _role, _uid, _error, _filterUnit;
  String _filterMode = 'all';
  bool _busy = false, _lessonScanTruncated = false;
  int _courseRevision = 0;
  List<Map<String, dynamic>> _weeks = [],
      _units = [],
      _requests = [],
      _lessons = [];

  bool get _staff => _role == 'admin' || _role == 'teacher';
  @override
  void initState() {
    super.initState();
    _identity();
  }

  @override
  void dispose() {
    _cohort.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _identity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول ببريد إلكتروني مؤكد');
      }
      final token = await user.getIdTokenResult();
      final institution = token.claims?['institutionId'];
      final role = token.claims?['role'];
      if (institution is! String ||
          institution.isEmpty ||
          !const {'admin', 'teacher', 'student'}.contains(role)) {
        throw StateError('الحساب لا يملك عضوية مؤسسية معتمدة');
      }
      if (!mounted) return;
      setState(() {
        _inst = institution;
        _role = role as String;
        _uid = user.uid;
      });
      if (_staff) await _load();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> args = const {}]) async {
    if (_inst == null || FirebaseAuth.instance.currentUser?.uid != _uid) {
      throw StateError('تغيّر الحساب؛ افتح الصفحة من جديد');
    }
    final response = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyWeekControl')
        .call({
      'action': action,
      'institutionId': _inst,
      'courseId': widget.courseId,
      ...args,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  List<Map<String, dynamic>> _rows(dynamic data) => (data as List? ?? const [])
      .whereType<Map>()
      .map((r) => Map<String, dynamic>.from(r))
      .toList();

  Future<void> _load() async {
    if (_busy || _inst == null || (!_staff && _cohort.text.trim().isEmpty)) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await _call(_staff ? 'list' : 'student',
          _staff ? const {} : {'cohortId': _cohort.text.trim()});
      List<Map<String, dynamic>> lessons = [];
      bool truncated = false;
      if (_staff) {
        final snap = await FirebaseFirestore.instance
            .collection('institutions')
            .doc(_inst!)
            .collection('academy_catalog')
            .where('parentId', isEqualTo: widget.courseId)
            .limit(301)
            .get(const GetOptions(source: Source.server));
        lessons = [
          for (final doc in snap.docs)
            if (doc.data()['type'] == 'lesson' &&
                doc.data()['institutionId'] == _inst)
              {
                'id': doc.id,
                'title': doc.data()['title'] ?? doc.id,
                'unitId': doc.data()['unitId'] ?? '',
                'status': doc.data()['status'] ?? ''
              }
        ];
        truncated = snap.docs.length >= 301;
      }
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
      setState(() {
        _weeks = _rows(response['weeks']);
        _units = _rows(response['units']);
        _requests = _rows(response['requests']);
        _courseRevision = (response['courseRevision'] as num?)?.toInt() ?? 0;
        _lessons = lessons;
        _lessonScanTruncated = truncated;
      });
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر تحميل أسابيع الدورة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _unitTitle(String? id) {
    for (final unit in _units) {
      if (unit['id'] == id) return '${unit['title']}';
    }
    return id ?? 'وحدة غير محددة';
  }

  String _modeName(String? mode) => switch (mode) {
        'draft' => 'مسودة',
        'published' => 'منشور',
        'hidden' => 'مخفي من خطة الأسابيع',
        'scheduled' => 'مجدول',
        'archived' => 'مؤرشف',
        _ => 'غير معروف',
      };

  Future<void> _edit(
      {Map<String, dynamic>? from, bool duplicate = false}) async {
    if (_busy || !_staff || _units.isEmpty) return;
    final id = TextEditingController(
        text: !duplicate && from != null
            ? '${from['weekId']}'
            : 'week_${DateTime.now().microsecondsSinceEpoch}');
    final title = TextEditingController(text: '${from?['title'] ?? ''}');
    final outcome = TextEditingController(text: '${from?['outcome'] ?? ''}');
    final order = TextEditingController(
        text:
            '${duplicate ? _weeks.length + 1 : (from?['order'] ?? _weeks.length + 1)}');
    final seconds =
        TextEditingController(text: '${from?['targetSeconds'] ?? 3600}');
    final points = TextEditingController(text: '${from?['points'] ?? 0}');
    final start = TextEditingController(text: '${from?['startOn'] ?? ''}');
    final end = TextEditingController(text: '${from?['endOn'] ?? ''}');
    final linked = TextEditingController(
        text: (from?['lessonIds'] as List? ?? const []).join(', '));
    final reason = TextEditingController();
    String? unit =
        from?['unitId']?.toString() ?? _units.first['id']?.toString();
    String mode = '${from?['mode'] ?? 'draft'}';
    bool requiresPreviousWeek = from?['requiresPreviousWeek'] == true;
    String? previousWeekId = '${from?['previousWeekId'] ?? ''}';
    if (previousWeekId.isEmpty) previousWeekId = null;
    final saved = await showSettledDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => DiscardChangesGuard(
                controllers: [
                  id,
                  title,
                  outcome,
                  order,
                  seconds,
                  points,
                  start,
                  end,
                  linked,
                  reason
                ],
                child: StatefulBuilder(
                  builder: (context, refresh) => AlertDialog(
                    title: Text(duplicate
                        ? 'نسخ خطة أسبوع جديد'
                        : from == null
                            ? 'إنشاء أسبوع تعليمي'
                            : 'تعديل الأسبوع'),
                    content: SizedBox(
                        width: 640,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: id,
                                  enabled: from == null || duplicate,
                                  decoration: const InputDecoration(
                                      labelText: 'المعرّف الثابت للأسبوع')),
                              const SizedBox(height: 8),
                              TextField(
                                  controller: title,
                                  maxLength: 160,
                                  decoration: const InputDecoration(
                                      labelText: 'عنوان الأسبوع')),
                              TextField(
                                  controller: outcome,
                                  maxLength: 400,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                      labelText: 'مخرج التعلم المستهدف')),
                              AcademyDropdownFormField<String>(
                                  isExpanded: true,
                                  initialValue: unit,
                                  decoration: const InputDecoration(
                                      labelText: 'الوحدة التابعة لها الخطة'),
                                  items: [
                                    for (final u in _units)
                                      DropdownMenuItem<String>(
                                          value: '${u['id']}',
                                          child: Text('${u['title']}'))
                                  ],
                                  onChanged: (v) => refresh(() => unit = v)),
                              const SizedBox(height: 8),
                              AcademyDropdownFormField<String>(
                                  isExpanded: true,
                                  initialValue: mode,
                                  decoration: const InputDecoration(
                                      labelText: 'حالة عرض الأسبوع'),
                                  items: [
                                    for (final value in const [
                                      'draft',
                                      'published',
                                      'scheduled',
                                      'hidden',
                                      'archived'
                                    ])
                                      DropdownMenuItem(
                                          value: value,
                                          child: Text(_modeName(value)))
                                  ],
                                  onChanged: (v) {
                                    if (v != null) refresh(() => mode = v);
                                  }),
                              const SizedBox(height: 8),
                              SwitchListTile(
                                  title:
                                      const Text('اشتراط إنجاز الأسبوع السابق'),
                                  subtitle: const Text(
                                      'يفحص الخادم اعتماد دروس الأسبوع السابق قبل عرض التفاصيل'),
                                  value: requiresPreviousWeek,
                                  onChanged: (v) =>
                                      refresh(() => requiresPreviousWeek = v)),
                              if (requiresPreviousWeek)
                                AcademyDropdownFormField<String>(
                                    isExpanded: true,
                                    initialValue: previousWeekId,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'الأسبوع المطلوب إنجازه أولًا'),
                                    items: [
                                      for (final w in _weeks)
                                        if (w['weekId'] != id.text.trim() &&
                                            w['mode'] != 'archived')
                                          DropdownMenuItem<String>(
                                              value: '${w['weekId']}',
                                              child: Text(
                                                  '${w['order']} — ${w['title']}'))
                                    ],
                                    onChanged: (v) =>
                                        refresh(() => previousWeekId = v)),
                              const SizedBox(height: 8),
                              Wrap(spacing: 10, runSpacing: 8, children: [
                                SizedBox(
                                    width: 145,
                                    child: TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: order,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            labelText: 'الترتيب (1–104)'))),
                                SizedBox(
                                    width: 170,
                                    child: TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: seconds,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            labelText: 'الهدف بالثواني'))),
                                SizedBox(
                                    width: 130,
                                    child: TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: points,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                            labelText: 'النقاط (0–1000)'))),
                              ]),
                              const SizedBox(height: 8),
                              Row(children: [
                                Expanded(
                                    child: TextField(
                                        inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                        controller: start,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'البداية UTC: YYYY-MM-DD'))),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: TextField(
                                        inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                        controller: end,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'النهاية UTC غير شاملة'))),
                              ]),
                              const SizedBox(height: 8),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.long)
                                  ],
                                  controller: linked,
                                  minLines: 2,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'معرّفات الدروس المرتبطة (فواصل، حتى 24)',
                                      helperText:
                                          'يُتحقق من الدروس والوحدة وإصداراتها في الخادم')),
                              if (_lessonScanTruncated)
                                const Padding(
                                    padding: EdgeInsets.only(top: 8),
                                    child: Text(
                                        'قائمة اقتراحات الدروس محدودة بأول 301 سجل؛ يمكن كتابة المعرفات الأخرى يدويًا.')),
                              if (_lessons.isNotEmpty)
                                Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Align(
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                            'أمثلة دروس الوحدة: ${_lessons.where((l) => l['unitId'] == unit).take(5).map((l) => l['id']).join('، ')}',
                                            style: const TextStyle(
                                                fontSize: 12)))),
                              const SizedBox(height: 8),
                              TextField(
                                  controller: reason,
                                  maxLines: 2,
                                  maxLength: 600,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'سبب التغيير للمراجعة المستقلة')),
                              const SizedBox(height: 8),
                              const Text(
                                  'إخفاء الأسبوع هنا يخفيه من المخطط الأسبوعي فقط؛ '
                                  'إتاحة الدرس نفسها تُفرض من سياسة الوحدة عبر الخدمات المختصة.',
                                  style: TextStyle(fontSize: 12)),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            final ids = linked.text
                                .split(RegExp(r'[,\n،]'))
                                .map((s) => s.trim())
                                .where((s) => s.isNotEmpty)
                                .toList();
                            if (unit == null ||
                                id.text.trim().isEmpty ||
                                title.text.trim().length < 3 ||
                                reason.text.trim().length < 8 ||
                                int.tryParse(order.text) == null ||
                                int.tryParse(seconds.text) == null ||
                                int.tryParse(points.text) == null ||
                                ids.length > 24) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text(
                                          'تحقق من العنوان والسبب والأرقام والدروس (24 كحد أقصى)')));
                              return;
                            }
                            Navigator.pop(dialogContext, {
                              'week': {
                                'weekId': id.text.trim(),
                                'unitId': unit,
                                'title': title.text.trim(),
                                'outcome': outcome.text.trim(),
                                'order': int.parse(order.text),
                                'targetSeconds': int.parse(seconds.text),
                                'points': int.parse(points.text),
                                'mode': mode,
                                'startOn': start.text.trim(),
                                'endOn': end.text.trim(),
                                'lessonIds': ids,
                                'requiresPreviousWeek': requiresPreviousWeek,
                                'previousWeekId': requiresPreviousWeek
                                    ? (previousWeekId ?? '')
                                    : ''
                              },
                              'reason': reason.text.trim(),
                              'expectedWeekRevision':
                                  duplicate ? 0 : (from?['revision'] ?? 0),
                            });
                          },
                          child: const Text('إرسال للمراجعة')),
                    ],
                  ),
                )));
    for (final c in [
      id,
      title,
      outcome,
      order,
      seconds,
      points,
      start,
      end,
      linked,
      reason
    ]) {
      c.dispose();
    }
    if (saved == null || !mounted) return;
    await _perform(
        () => _call('propose', {
              'expectedCourseRevision': _courseRevision,
              ...saved,
            }),
        'أُرسل مقترح الأسبوع للمراجعة؛ لم يتغير المخطط المنشور بعد.');
  }

  Future<void> _perform(
      Future<Map<String, dynamic>> Function() action, String success) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) setState(() => _error = success);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر إتمام العملية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  Future<void> _decision(Map<String, dynamic> request, String action) async {
    String why = '';
    if (action == 'reject') {
      final c = TextEditingController();
      try {
        final result = await showSettledDialog<String>(
            context: context,
            builder: (ctx) => DiscardChangesGuard(
                controllers: [c],
                child: AlertDialog(
                    title: const Text('سبب الرفض المؤسسي'),
                    content:
                        TextField(controller: c, maxLength: 600, maxLines: 3),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, c.text.trim()),
                          child: const Text('تأكيد'))
                    ])));
        if (result == null || result.length < 8) return;
        why = result;
      } finally {
        c.dispose();
      }
    } else if (action == 'approve') {
      final approved = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('اعتماد خطة الأسبوع؟'),
                  content: Text('الأسبوع: ${request['weekId']}\n'
                      'الوحدة: ${request['week']?['unitId']}\n'
                      'السبب: ${request['reason']}\n'
                      'سيتحقق الخادم من تعارض الدروس والترتيب والمواعيد وإصداراتها.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('اعتماد مستقل'))
                  ]));
      if (approved != true) return;
    }
    await _perform(
        () => _call(action, {
              'requestId': request['requestId'],
              'expectedRevision': request['revision'],
              if (action == 'reject') 'decisionReason': why,
            }),
        'حُفظ القرار في السجل المؤسسي.');
  }

  String _safeCsv(String text) => SafeCsv.cell(text);

  Future<void> _portfolio() async {
    if (_busy || !_staff) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _call('portfolio', {'format': 'csv'});
      final summary = Map<String, dynamic>.from(result['summary'] as Map);
      final groups = _rows(summary['byUnit']);
      final csv = '${result['csv'] ?? ''}';
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('المحفظة المؤسسية لخطة أسابيع الدورة'),
                content: SizedBox(
                    width: 620,
                    child: ListView(shrinkWrap: true, children: [
                      Text('الأسابيع المعتمدة: ${summary['totalWeeks']} • '
                          'الفاعلة: ${summary['activeWeeks']} • المنشورة: ${summary['published']}'),
                      Text(
                          'المسودات: ${summary['draft']} • المخفية: ${summary['hidden']} • '
                          'المجدولة: ${summary['scheduled']} • المؤرشفة: ${summary['archived']}'),
                      Text(
                          'الوقت المستهدف: ${summary['totalTargetSeconds']} ثانية • '
                          'النقاط المخططة: ${summary['totalPoints']}'),
                      Text('روابط الدروس: ${summary['linkedLessons']} • '
                          'الدروس الفريدة: ${summary['uniqueLinkedLessons']}'),
                      if (summary['staleCourseRevision'] != 0)
                        Text(
                            'تنبيه: ${summary['staleCourseRevision']} أسبوعًا يحتاج مراجعة '
                            'بعد تغيير إصدار الدورة.'),
                      const Divider(),
                      for (final group in groups)
                        ListTile(
                            dense: true,
                            title: Text('${group['title']}'),
                            subtitle: Text('الأسابيع: ${group['weeks']} • '
                                'الدروس المرتبطة: ${group['linkedLessons']} • '
                                'المدة: ${group['targetSeconds']} ثانية • '
                                'النقاط: ${group['points']}')),
                      const Text(
                          'هذه مؤشرات الخطط المعتمدة وليست نسب إنجاز الطلاب. '
                          'يشمل التصدير جميع الأسابيع المعتمدة (حتى الحد التشغيلي 104).'),
                    ])),
                actions: [
                  TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: csv));
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.copy_all_outlined),
                      label: const Text('نسخ كل الأسابيع CSV')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق')),
                ],
              ));
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر حساب المحفظة المؤسسية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _report(Map<String, dynamic> week) async {
    await _performReport('report', week);
  }

  Future<void> _performReport(String action, Map<String, dynamic> week) async {
    try {
      final result = await _call(action, {'weekId': week['weekId']});
      if (!mounted) return;
      if (action == 'history') {
        final items = _rows(result['items']);
        await showSettledDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('سجل الإجراءات الأسبوعية'),
                    content: SizedBox(
                        width: 600,
                        child: ListView(shrinkWrap: true, children: [
                          for (final row in items)
                            ListTile(
                                title:
                                    Text('${row['action']} — ${row['weekId']}'),
                                subtitle: Text(
                                    'المنفذ: ${row['actorUid']} • الطلب: ${row['requestId']}')),
                          if (result['isComplete'] != true)
                            const Text(
                                'السجل محدود؛ لا يُعتبر استخراجًا كاملًا لكل التاريخ.')
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق'))
                    ]));
      } else {
        final stats = Map<String, dynamic>.from(result['statistics'] as Map);
        final lessons = _rows(result['lessons']);
        final csvRows = <List<String>>[
          ['weekId', 'lessonId', 'title', 'status', 'durationSeconds'],
          for (final l in lessons)
            [
              '${week['weekId']}',
              '${l['lessonId'] ?? ''}',
              '${l['title'] ?? ''}',
              '${l['status'] ?? l['state'] ?? ''}',
              '${l['durationSeconds'] ?? 0}',
            ],
        ];
        final csv =
            '\uFEFF${csvRows.map((cells) => cells.map(_safeCsv).join(',')).join('\r\n')}';
        await showSettledDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                  title: Text('تقرير المحتوى: ${week['title']}'),
                  content: SizedBox(
                      width: 600,
                      child: ListView(shrinkWrap: true, children: [
                        Text(
                            'المرتبط: ${stats['linked']} • المنشور: ${stats['published']} '
                            '• المتغير بعد الاعتماد: ${stats['stale']}'),
                        Text(
                            'مدة الدروس: ${stats['actualLessonSeconds']} ثانية، '
                            'الهدف: ${stats['targetSeconds']} ثانية، '
                            'الفرق: ${stats['targetDifferenceSeconds']} ثانية'),
                        const Divider(),
                        for (final l in lessons)
                          ListTile(
                              dense: true,
                              title: Text('${l['title'] ?? l['lessonId']}'),
                              subtitle: Text('${l['status'] ?? l['state']} • '
                                  '${l['durationSeconds'] ?? 0} ثانية')),
                        const Text(
                            'هذه مؤشرات عبء المحتوى، وليست معدل إنجاز الطلاب أو درجاتهم.'),
                      ])),
                  actions: [
                    TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: csv));
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('نسخ التقرير CSV')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ],
                ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر عرض التقرير: ${describeError(e)}');
      }
    }
  }

  Future<void> _studentDetails(Map<String, dynamic> week) async {
    try {
      final result = await _call('detail',
          {'cohortId': _cohort.text.trim(), 'weekId': week['weekId']});
      final lessons = _rows(result['lessons']);
      if (!mounted) return;
      final progress =
          Map<String, dynamic>.from(result['progress'] as Map? ?? {});
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('${week['title']}'),
                  content: SizedBox(
                      width: 540,
                      child: ListView(shrinkWrap: true, children: [
                        Text('${week['outcome'] ?? ''}'),
                        Text(
                            'الإنجاز الداخلي المعتمد: ${progress['approvedLessons'] ?? 0} '
                            'من ${progress['publishedLessons'] ?? 0} درس '
                            '(${progress['percentage'] ?? 0}٪)'),
                        const SizedBox(height: 8),
                        for (final lesson in lessons)
                          ListTile(
                              leading: const Icon(Icons.menu_book_outlined),
                              title: Text('${lesson['title']}'),
                              subtitle: Text(
                                  '${lesson['durationSeconds']} ثانية • '
                                  '${lesson['completion'] == 'approved_internal_completion' ? 'إنجاز معتمد' : 'غير معتمد'}')),
                        const Text('هذه معاينة للأسبوع بعد التحقق من التسجيل. '
                            'فتح الدرس وأنشطته يخضع لصلاحيات الخدمة التعليمية نفسها.'),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'الأسبوع غير متاح أو يحتاج مراجعة: ${describeError(e)}');
      }
    }
  }

  void _openSchedule(Map<String, dynamic> week) {
    if (!_staff && _cohort.text.trim().isEmpty) {
      setState(() =>
          _error = 'اختر الشعبة ذات التسجيل المعتمد قبل فتح الجدول اليومي');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AcademyDailyScheduleScreen(
            courseId: widget.courseId,
            weekId: '${week['weekId']}',
            weekTitle: '${week['title']}',
            weekLessonIds: (week['lessonIds'] as List? ?? const [])
                .map((id) => '$id')
                .toList(),
            startOn: '${week['startOn'] ?? ''}',
            endOn: '${week['endOn'] ?? ''}',
            cohortId: _staff ? null : _cohort.text.trim())));
  }

  @override
  Widget build(BuildContext context) {
    final matching = _weeks.where((week) {
      final search = _search.text.trim().toLowerCase();
      return (_filterUnit == null || week['unitId'] == _filterUnit) &&
          (_filterMode == 'all' || week['mode'] == _filterMode) &&
          (search.isEmpty ||
              '${week['title']}'.toLowerCase().contains(search) ||
              '${week['weekId']}'.toLowerCase().contains(search));
    }).toList()
      ..sort((a, b) => ((a['order'] as num?)?.toInt() ?? 0)
          .compareTo((b['order'] as num?)?.toInt() ?? 0));
    final pending = _requests.where((r) => r['status'] == 'submitted').toList();
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Theme(
            data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
            child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('مركز القيادة الأسبوعية'),
                  actions: [
                    IconButton(
                        onPressed: _busy ? null : _load,
                        icon: const Icon(Icons.refresh_outlined),
                        tooltip: 'تحديث البيانات')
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
                              const Icon(Icons.calendar_view_week_outlined,
                                  size: 35, color: Colors.white),
                              Text(widget.courseTitle,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 5),
                              const Text(
                                  'خطط أسبوعية موثقة بمراجعة مستقلة، ترتبط بالوحدات والدروس '
                                  'ومواعيد UTC وأهداف بالثواني. '
                                  'إتاحة الدروس الفعلية تبقى خاضعة لسياسات الوحدات.',
                                  style: TextStyle(color: Colors.white70)),
                            ])),
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null)
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(_error!))),
                    const SizedBox(height: 12),
                    if (_role == 'student') ...[
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: _cohort,
                          decoration: const InputDecoration(
                              labelText:
                                  'معرّف الشعبة التي تملك تسجيلًا معتمدًا')),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                          onPressed: _busy ? null : _load,
                          icon: const Icon(Icons.verified_user_outlined),
                          label:
                              const Text('عرض أسابيعي بعد التحقق من التسجيل')),
                    ],
                    if (_staff) ...[
                      Wrap(spacing: 10, runSpacing: 8, children: [
                        FilledButton.icon(
                            onPressed: _busy ? null : () => _edit(),
                            icon: const Icon(Icons.add),
                            label: const Text('إنشاء أسبوع')),
                        OutlinedButton.icon(
                            onPressed: _busy ? null : _portfolio,
                            icon: const Icon(Icons.summarize_outlined),
                            label:
                                const Text('محفظة الأسابيع والتصدير الكامل')),
                        Chip(
                            label: Text(
                                'الأسابيع المعتمدة: ${_weeks.length} / 104')),
                        Chip(label: Text('طلبات معلقة: ${pending.length}')),
                        Chip(label: Text('نسخة الدورة: $_courseRevision')),
                      ]),
                      const SizedBox(height: 10),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              labelText: 'بحث بعنوان الأسبوع أو معرّفه')),
                      const SizedBox(height: 8),
                      Wrap(spacing: 12, runSpacing: 8, children: [
                        SizedBox(
                            width: 230,
                            child: AcademyDropdownFormField<String>(
                                isExpanded: true,
                                initialValue: _filterUnit,
                                decoration:
                                    const InputDecoration(labelText: 'الوحدة'),
                                items: [
                                  const DropdownMenuItem<String>(
                                      value: null, child: Text('كل الوحدات')),
                                  for (final u in _units)
                                    DropdownMenuItem<String>(
                                        value: '${u['id']}',
                                        child: Text('${u['title']}'))
                                ],
                                onChanged: (v) =>
                                    setState(() => _filterUnit = v))),
                        SizedBox(
                            width: 190,
                            child: AcademyDropdownFormField<String>(
                                isExpanded: true,
                                initialValue: _filterMode,
                                decoration: const InputDecoration(
                                    labelText: 'حالة العرض'),
                                items: [
                                  const DropdownMenuItem(
                                      value: 'all', child: Text('كل الحالات')),
                                  for (final mode in const [
                                    'draft',
                                    'published',
                                    'scheduled',
                                    'hidden',
                                    'archived'
                                  ])
                                    DropdownMenuItem(
                                        value: mode,
                                        child: Text(_modeName(mode)))
                                ],
                                onChanged: (v) =>
                                    setState(() => _filterMode = v ?? 'all'))),
                      ]),
                      if (pending.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text('طلبات المراجعة المستقلة',
                            style: Theme.of(context).textTheme.titleMedium),
                        for (final request in pending)
                          Card(
                              child: ListTile(
                                  title: Text(
                                      '${request['week']?['title']} — ${_modeName(request['week']?['mode']?.toString())}'),
                                  subtitle: Text(
                                      'المقدم: ${request['requestedByUid']} • '
                                      'السبب: ${request['reason']}\n'
                                      'الدروس المقترحة: ${(request['week']?['lessonIds'] as List?)?.length ?? 0}'),
                                  isThreeLine: true,
                                  trailing: PopupMenuButton<String>(
                                      onSelected: (action) =>
                                          _decision(request, action),
                                      itemBuilder: (ctx) => [
                                            if (_role == 'admin' &&
                                                request['requestedByUid'] !=
                                                    _uid)
                                              const PopupMenuItem(
                                                  value: 'approve',
                                                  child: Text('اعتماد')),
                                            if (_role == 'admin' &&
                                                request['requestedByUid'] !=
                                                    _uid)
                                              const PopupMenuItem(
                                                  value: 'reject',
                                                  child: Text('رفض مع السبب')),
                                            if (request['requestedByUid'] ==
                                                _uid)
                                              const PopupMenuItem(
                                                  value: 'cancel',
                                                  child: Text('إلغاء الطلب')),
                                          ]))),
                      ],
                    ],
                    const SizedBox(height: 12),
                    Text('الأسابيع المتاحة: ${matching.length}',
                        style: Theme.of(context).textTheme.titleMedium),
                    if (matching.isEmpty && !_busy)
                      const Card(
                          child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('لا توجد أسابيع مطابقة حاليًا.'))),
                    for (final week in matching)
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: CircleAvatar(
                                            child: Text('${week['order']}')),
                                        title: Text('${week['title']}',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold)),
                                        subtitle: Text(_staff
                                            ? '${_unitTitle(week['unitId']?.toString())} • '
                                                '${_modeName(week['mode']?.toString())}'
                                            : '${week['outcome'] ?? ''}')),
                                    if (week['requiresPreviousWeek'] == true)
                                      Text(
                                          'يتطلب أولًا اعتماد دروس الأسبوع ${week['previousWeekId']}'),
                                    Text(
                                        'الهدف: ${week['targetSeconds']} ثانية • '
                                        'النقاط: ${week['points']} • الدروس: ${week['lessonCount']}'),
                                    if ('${week['startOn'] ?? ''}'.isNotEmpty)
                                      Text(
                                          'الفترة: ${week['startOn']} — ${week['endOn']} UTC (النهاية غير شاملة)'),
                                    const SizedBox(height: 8),
                                    Wrap(spacing: 8, runSpacing: 8, children: [
                                      if (_staff) ...[
                                        OutlinedButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : () => _edit(from: week),
                                            icon:
                                                const Icon(Icons.edit_outlined),
                                            label: const Text('تعديل')),
                                        OutlinedButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : () => _edit(
                                                    from: week,
                                                    duplicate: true),
                                            icon:
                                                const Icon(Icons.copy_outlined),
                                            label: const Text('نسخ')),
                                        OutlinedButton.icon(
                                            onPressed: () =>
                                                _openSchedule(week),
                                            icon: const Icon(
                                                Icons.edit_calendar_outlined),
                                            label: const Text(
                                                'استوديو الجداول واليوميات')),
                                        OutlinedButton.icon(
                                            onPressed: () => _report(week),
                                            icon: const Icon(
                                                Icons.analytics_outlined),
                                            label: const Text('تقرير')),
                                        TextButton.icon(
                                            onPressed: () =>
                                                _performReport('history', week),
                                            icon: const Icon(Icons.history),
                                            label: const Text('السجل')),
                                      ] else ...[
                                        FilledButton.icon(
                                            onPressed: () =>
                                                _studentDetails(week),
                                            icon: const Icon(Icons.menu_book),
                                            label:
                                                const Text('دروس هذا الأسبوع')),
                                        OutlinedButton.icon(
                                            onPressed: () =>
                                                _openSchedule(week),
                                            icon: const Icon(Icons
                                                .calendar_view_day_outlined),
                                            label: const Text('جدولي اليومي')),
                                      ],
                                    ]),
                                  ]))),
                  ])),
            )));
  }
}
