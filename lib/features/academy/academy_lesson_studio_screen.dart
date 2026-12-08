import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_lesson_assets_screen.dart';
import 'academy_training_assignments_screen.dart';
import 'academy_practice_quizzes_screen.dart';
import 'academy_unit_lesson_transfers_screen.dart';
import 'academy_course_progress_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// V6.41.3: governed staff-only lesson studio. The student lesson directory
/// retains its separate admission, unit access and publication checks.
class AcademyLessonStudioScreen extends StatefulWidget {
  const AcademyLessonStudioScreen(
      {super.key,
      required this.courseId,
      required this.courseTitle,
      required this.programId});
  final String courseId, courseTitle, programId;
  @override
  State<AcademyLessonStudioScreen> createState() => _LessonStudioState();
}

class _LessonStudioState extends State<AcademyLessonStudioScreen> {
  final _search = TextEditingController();
  String? _inst, _role, _uid, _error, _selectedUnit;
  String _status = 'all';
  bool _busy = false, _ready = false, _more = false;
  int _page = 0, _courseRevision = 0;
  List<Map<String, dynamic>> _items = [], _units = [];
  Map<String, dynamic> _summary = {};
  Map<String, dynamic>? _scanState;
  String? _exportCursor;
  int _exportPart = 0;
  bool _exportFinished = false;
  String? _importBatchId;
  Map<String, dynamic>? _importBatchState;
  final _cursors = <String?>[null];
  @override
  void initState() {
    super.initState();
    _identity();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _identity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('تتطلب الإدارة حسابًا مؤسسيًا موثقًا');
      }
      final token = await user.getIdTokenResult();
      final inst = token.claims?['institutionId'], role = token.claims?['role'];
      if (inst is! String ||
          inst.isEmpty ||
          !const {'teacher', 'admin'}.contains(role)) {
        throw StateError('مركز تأليف الدروس مخصص للمعلم أو الإدارة المفوضة');
      }
      if (!mounted) return;
      setState(() {
        _inst = inst;
        _role = role as String;
        _uid = user.uid;
      });
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> more = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (_inst == null ||
        user == null ||
        user.uid != _uid ||
        !user.emailVerified) {
      throw StateError('تغير الحساب. افتح الصفحة مجددًا');
    }
    await ensureAcademyAppCheck();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyLessonStudio')
        .call({
      'action': action,
      'institutionId': _inst,
      'courseId': widget.courseId,
      ...more
    });
    return Map<String, dynamic>.from(result.data as Map);
  }

  List<Map<String, dynamic>> _rows(Object? raw) => (raw as List? ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  Future<void> _load() async {
    if (_busy || _inst == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _call('list', {
        if (_cursors[_page] != null) 'cursor': _cursors[_page],
      });
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
      setState(() {
        _items = _rows(data['items']);
        _units = _rows(data['units']);
        _summary = Map<String, dynamic>.from(data['pageMetrics'] as Map? ?? {});
        _courseRevision = (data['courseRevision'] as num?)?.toInt() ?? 0;
        _more = data['hasMore'] == true;
        _ready = true;
        if (_cursors.length == _page + 1 &&
            _more &&
            data['nextCursor'] is String) {
          _cursors.add(data['nextCursor'] as String);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل مركز الدروس: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toast(Future<void> Function() fn) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fn();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'رفض الخادم العملية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _unitName(String? id) {
    for (final row in _units) {
      if (row['id'] == id) return '${row['title']}';
    }
    return id == null || id.isEmpty ? 'دون وحدة' : id;
  }

  Future<void> _openEditor([Map<String, dynamic>? row]) async {
    if (_busy || !_ready) return;
    Map<String, dynamic>? lesson;
    if (row != null) {
      try {
        final data = await _call('detail', {'lessonId': row['id']});
        lesson = Map<String, dynamic>.from(data['lesson'] as Map);
      } catch (e) {
        if (mounted) {
          setState(() => _error = 'تعذر جلب تفاصيل الدرس: ${describeError(e)}');
        }
        return;
      }
    }
    if (!mounted) return;
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => AcademyLessonEditorScreen(
                courseId: widget.courseId,
                courseRevision: _courseRevision,
                units: _units,
                initial: lesson,
                send: _call)));
    if (saved == true && mounted) {
      setState(() {
        _page = 0;
        _cursors
          ..clear()
          ..add(null);
      });
      await _load();
    }
  }

  Future<void> _decide(Map<String, dynamic> row, String action) async {
    if (_busy) return;
    if (action == 'approve') {
      final yes = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('اعتماد نشر الدرس'),
                  content: Text(
                      'سيصبح «${row['title']}» منشورًا بعد مراجعة المحتوى '
                      'والترتيب والمتطلبات على الخادم. لا يجوز للمحرر اعتماد عمله بنفسه.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('رجوع')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('اعتماد'))
                  ]));
      if (yes != true) return;
    }
    await _toast(() async {
      final result = await _call('decide', {
        'lessonId': row['id'],
        'decision': action,
        'expectedRevision': row['revision']
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'تم تنفيذ القرار: ${result['status']}، المراجعة ${result['revision']}')));
    });
    if (mounted) await _load();
  }

  Future<void> _clone(Map<String, dynamic> row) async {
    final controller = TextEditingController(
        text: 'lesson_copy_${DateTime.now().millisecondsSinceEpoch}');
    String? id;
    try {
      id = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('نسخ درس إلى مسودة جديدة'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'النسخة لا تنشر تلقائيًا ولا تَنسخ ترتيب الدرس أو متطلباته. '
                        'راجع المحتوى واربطها بترتيب شاغر ثم أرسلها للمراجعة.'),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: controller,
                        decoration: const InputDecoration(
                            labelText: 'معرّف الدرس الجديد')),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(ctx, controller.text.trim()),
                        child: const Text('إنشاء مسودة'))
                  ])));
    } finally {
      controller.dispose();
    }
    if (id == null || id.isEmpty || !mounted) return;
    await _toast(() async {
      await _call('clone', {
        'lessonId': row['id'],
        'newLessonId': id,
        'expectedSourceRevision': row['revision']
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('أُنشئت مسودة جديدة: $id')));
      }
    });
    if (mounted) await _load();
  }

  Future<void> _impact(Map<String, dynamic> row) async {
    try {
      final data = await _call('impact', {'lessonId': row['id']});
      final counters = Map<String, dynamic>.from(data['linkedRecords'] as Map);
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('تحليل ارتباطات: ${row['title']}'),
                  content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            'دروس تعتمد عليه: ${counters['dependentLessons']}'),
                        Text('واجبات مرتبطة: ${counters['assignments']}'),
                        Text('اختبارات مرتبطة: ${counters['quizzes']}'),
                        Text('مرفقات مسجلة: ${counters['assets']}'),
                        if (data['complete'] != true)
                          const Text(
                              'تنبيه: النتائج جزئية؛ بعض المصادر تجاوزت حد الفحص.'),
                        const Text(
                            'فحص ارتباطات فقط؛ لا يمنح إذن حذف أو تغيير النتائج الرسمية.')
                      ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحليل الارتباطات: ${describeError(e)}');
      }
    }
  }

  Future<void> _history(Map<String, dynamic> row) async {
    try {
      final records = <Map<String, dynamic>>[];
      String? cursor;
      bool hasMore = false;
      Future<void> read() async {
        final data = await _call('history',
            {'lessonId': row['id'], if (cursor != null) 'cursor': cursor});
        records.addAll(_rows(data['items']));
        cursor = data['nextCursor'] as String?;
        hasMore = data['hasMore'] == true;
      }

      await read();
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(
              builder: (ctx, refresh) => AlertDialog(
                      title: Text('سجل قرارات ${row['title']}'),
                      content: SizedBox(
                          width: 600,
                          height: 420,
                          child: ListView(children: [
                            for (final event in records)
                              ListTile(
                                  dense: true,
                                  title: Text(
                                      '${event['action']} • الإصدار ${event['newRevision']}'),
                                  subtitle: Text(
                                      'المنفذ: ${event['actorUid']} • ${event['newStatus'] ?? ''}')),
                            const Text(
                                'هذه أحداث تدقيق؛ النسخ المؤرشفة متاحة من زر الإصدارات والاستعادة.'),
                            if (hasMore)
                              OutlinedButton(
                                  onPressed: () async {
                                    try {
                                      await read();
                                      refresh(() {});
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                            SnackBar(
                                                content:
                                                    Text(describeError(e))));
                                      }
                                    }
                                  },
                                  child: const Text('عرض المزيد من القرارات')),
                          ])),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إغلاق'))
                      ])));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر عرض سجل القرارات: ${describeError(e)}');
      }
    }
  }

  Future<void> _versions(Map<String, dynamic> lesson) async {
    try {
      final data = await _call('versions', {'lessonId': lesson['id']});
      final rows = _rows(data['items']);
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('الإصدارات الموثقة — ${lesson['title']}'),
                  content: SizedBox(
                      width: 620,
                      height: 430,
                      child: ListView(children: [
                        const Text(
                            'النسخ التي سبقت ترقية المشروع قد لا تكون محفوظة. '
                            'استعادة أي نسخة تنشئ مسودة جديدة؛ لا تنشرها مباشرة.'),
                        for (final row in rows)
                          ListTile(
                              leading: Icon(row['available'] == true
                                  ? Icons.history_edu_outlined
                                  : Icons.lock_outline),
                              title: Text(
                                  'مراجعة ${row['revision']} — ${row['title'] ?? 'غير متاحة'}'),
                              subtitle: Text(row['available'] == true
                                  ? '${row['status']} • ${row['action']}'
                                  : 'هذه النسخة السابقة لم تُحفظ؛ لا يمكن إعادة بنائها بأمان'),
                              trailing: row['available'] == true
                                  ? TextButton(
                                      onPressed: () => _compareVersion(
                                          ctx,
                                          lesson,
                                          (row['revision'] as num).toInt()),
                                      child: const Text('مقارنة / استعادة'))
                                  : null),
                        if (data['nextBeforeRevision'] != null)
                          const Text(
                              'توجد إصدارات أقدم؛ تستخدم الخدمة نافذة 15 إصدارًا لكل صفحة.'),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر عرض إصدارات الدرس: ${describeError(e)}');
      }
    }
  }

  Future<void> _compareVersion(
      BuildContext parent, Map<String, dynamic> lesson, int revision) async {
    try {
      final detail = await _call('versionDetail',
          {'lessonId': lesson['id'], 'versionRevision': revision});
      final fields = (detail['changedFields'] as List? ?? const []).join('، ');
      final old = Map<String, dynamic>.from(detail['version'] as Map);
      if (!mounted) return;
      final confirm = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('مقارنة مع الإصدار $revision'),
                  content: SizedBox(
                      width: 540,
                      child: SingleChildScrollView(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                            Text('العنوان التاريخي: ${old['title']}'),
                            Text('الحالة وقت الحفظ: ${old['status']}'),
                            Text('مدة الدرس: ${old['durationSeconds']} ثانية'),
                            Text(
                                'الترتيب: ${old['sequence']} • الوحدة: ${old['unitId']}'),
                            Text(
                                'عدد الأجزاء: ${(old['contentBlocks'] as List?)?.length ?? 0}'),
                            Text(
                                'الحقول المختلفة عن الدرس الحالي: ${fields.isEmpty ? 'لا اختلافات' : fields}'),
                            const SizedBox(height: 12),
                            const Text(
                                'استعادة المحتوى لا تستعيد درجات الطلاب أو أدلة إنجازهم. '
                                'تظل حقوق الوصول والمراجعة محكومة بخدمات المؤسسة.'),
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إغلاق')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('إعداد مسودة من هذه النسخة')),
                  ]));
      if (confirm != true || !mounted) return;
      final reason = TextEditingController();
      String? why;
      try {
        why = await showSettledDialog<String>(
            context: context,
            builder: (ctx) => DiscardChangesGuard(
                controllers: [reason],
                child: AlertDialog(
                    title: const Text('سبب استعادة النسخة'),
                    content: TextField(
                        controller: reason,
                        maxLength: 400,
                        maxLines: 3,
                        decoration: const InputDecoration(
                            labelText: 'سبب مؤسسي لا يقل عن 8 أحرف')),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () =>
                              Navigator.pop(ctx, reason.text.trim()),
                          child: const Text('استعادة كمسودة'))
                    ])));
      } finally {
        reason.dispose();
      }
      if (why == null || why.length < 8 || !mounted) return;
      await _toast(() async {
        await _call('restoreVersion', {
          'lessonId': lesson['id'],
          'versionRevision': revision,
          'expectedRevision': lesson['revision'],
          'reason': why
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'أُنشئت مسودة جديدة من النسخة التاريخية، وتحتاج مراجعة واعتمادًا.')));
        }
      });
      if (parent.mounted) Navigator.pop(parent);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'تعذرت مقارنة النسخة أو استعادتها: ${describeError(e)}');
      }
    }
  }

  Future<void> _lessonGate(Map<String, dynamic> lesson) async {
    try {
      final data = await _call('gateList', {'lessonId': lesson['id']});
      final current = Map<String, dynamic>.from(data['mode'] as Map);
      final requests = _rows(data['requests']);
      if (!mounted) return;
      String mode = '${current['mode'] ?? 'open'}';
      final start = TextEditingController(text: '${current['startOn'] ?? ''}');
      final end = TextEditingController(text: '${current['endOn'] ?? ''}');
      final reason = TextEditingController();
      try {
        await showSettledDialog<void>(
            context: context,
            builder: (ctx) => DiscardChangesGuard(
                controllers: [start, end, reason],
                child: StatefulBuilder(
                    builder: (ctx, refresh) => AlertDialog(
                          title: Text('إتاحة الدرس: ${lesson['title']}'),
                          content: SizedBox(
                              width: 610,
                              child: SingleChildScrollView(
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(
                                        'السياسة الحالية: ${current['mode']} • المراجعة ${data['gateRevision']}'),
                                    const Text(
                                        'سياسة الوحدة لها الأولوية؛ فتح درس لا يفتح وحدة مخفية.'),
                                    AcademyDropdownFormField<String>(
                                        isExpanded: true,
                                        initialValue: mode,
                                        decoration: const InputDecoration(
                                            labelText: 'حالة إتاحة الدرس'),
                                        items: const [
                                          DropdownMenuItem(
                                              value: 'open',
                                              child: Text('مفتوح')),
                                          DropdownMenuItem(
                                              value: 'hidden',
                                              child: Text('مخفي')),
                                          DropdownMenuItem(
                                              value: 'scheduled',
                                              child: Text('مجدول'))
                                        ],
                                        onChanged: (v) {
                                          if (v != null) {
                                            refresh(() => mode = v);
                                          }
                                        }),
                                    if (mode == 'scheduled') ...[
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: start,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'تاريخ البداية UTC (YYYY-MM-DD)')),
                                      TextField(
                                          inputFormatters: [
                                            LengthLimitingTextInputFormatter(
                                                TextLimits.short)
                                          ],
                                          controller: end,
                                          decoration: const InputDecoration(
                                              labelText:
                                                  'تاريخ النهاية UTC (غير شامل)')),
                                    ],
                                    TextField(
                                        controller: reason,
                                        maxLength: 400,
                                        maxLines: 2,
                                        decoration: const InputDecoration(
                                            labelText: 'سبب طلب التغيير')),
                                    const Divider(),
                                    const Text('طلبات المراجعة'),
                                    for (final item in requests)
                                      ListTile(
                                          dense: true,
                                          title: Text(
                                              '${item['mode']} • ${item['status']}'),
                                          subtitle: Text('${item['reason']}'),
                                          trailing: item['status'] ==
                                                  'submitted'
                                              ? PopupMenuButton<String>(
                                                  onSelected: (decision) async {
                                                    try {
                                                      await _call(
                                                          'gateDecide', {
                                                        'lessonId':
                                                            lesson['id'],
                                                        'requestId':
                                                            item['requestId'],
                                                        'decision': decision,
                                                        'expectedRevision':
                                                            item['revision'],
                                                        if (decision ==
                                                            'reject')
                                                          'decisionReason':
                                                              'تحتاج سياسة الإتاحة إلى مراجعة أوسع'
                                                      });
                                                      if (ctx.mounted) {
                                                        Navigator.pop(ctx);
                                                      }
                                                      if (mounted) {
                                                        await _load();
                                                      }
                                                    } catch (e) {
                                                      if (mounted) {
                                                        setState(() => _error =
                                                            'تعذر تنفيذ قرار الإتاحة: ${describeError(e)}');
                                                      }
                                                    }
                                                  },
                                                  itemBuilder: (_) => [
                                                        if (_role == 'admin' &&
                                                            item['requestedByUid'] !=
                                                                _uid)
                                                          const PopupMenuItem(
                                                              value: 'approve',
                                                              child: Text(
                                                                  'اعتماد')),
                                                        if (_role == 'admin' &&
                                                            item['requestedByUid'] !=
                                                                _uid)
                                                          const PopupMenuItem(
                                                              value: 'reject',
                                                              child: Text(
                                                                  'رفض بسبب')),
                                                        if (item[
                                                                'requestedByUid'] ==
                                                            _uid)
                                                          const PopupMenuItem(
                                                              value: 'cancel',
                                                              child: Text(
                                                                  'إلغاء طلبي')),
                                                      ])
                                              : null),
                                  ]))),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('إغلاق')),
                            FilledButton(
                                onPressed: () async {
                                  try {
                                    await _call('gatePropose', {
                                      'lessonId': lesson['id'],
                                      'mode': mode,
                                      'startOn': mode == 'scheduled'
                                          ? start.text.trim()
                                          : '',
                                      'endOn': mode == 'scheduled'
                                          ? end.text.trim()
                                          : '',
                                      'reason': reason.text.trim(),
                                      'expectedCourseRevision':
                                          data['courseRevision'],
                                      'expectedLessonRevision':
                                          data['lessonRevision'],
                                      'expectedGateRevision':
                                          data['gateRevision']
                                    });
                                    if (ctx.mounted) Navigator.pop(ctx);
                                    if (mounted) await _load();
                                  } catch (e) {
                                    if (mounted) {
                                      setState(() => _error =
                                          'تعذر تقديم سياسة الإتاحة: ${describeError(e)}');
                                    }
                                  }
                                },
                                child: const Text('إرسال للمراجعة')),
                          ],
                        ))));
      } finally {
        start.dispose();
        end.dispose();
        reason.dispose();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر فتح سياسة الدرس: ${describeError(e)}');
      }
    }
  }

  Future<void> _quality(Map<String, dynamic> row) async {
    try {
      final details = await _call('detail', {'lessonId': row['id']});
      final lesson = Map<String, dynamic>.from(details['lesson'] as Map);
      final result = await _call('preview', {
        'lesson': {
          'recordId': lesson['id'],
          'title': lesson['title'],
          'description': lesson['description'],
          'unitId': lesson['unitId'],
          'sequence': lesson['sequence'],
          'durationSeconds': lesson['durationSeconds'],
          'prerequisites': lesson['prerequisites'],
          'contentBlocks': lesson['contentBlocks'],
          'expectedRevision': lesson['revision'],
        }
      });
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('فحص جودة: ${lesson['title']}'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(
                        result['valid'] == true
                            ? Icons.verified_outlined
                            : Icons.warning_amber_outlined,
                        size: 32),
                    Text(result['valid'] == true
                        ? 'اجتاز هذا الدرس الفحص المبدئي.'
                        : 'مشكلات مطلوبة المراجعة: ${(result['issues'] as List? ?? []).join('، ')}'),
                    const Text(
                        'هذا فحص مبدئي فقط؛ يعاد التحقق من الاعتمادات والتعارضات عند النشر.'),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر فحص جودة الدرس: ${describeError(e)}');
      }
    }
  }

  Future<void> _tools(Map<String, dynamic> row, String tool) async {
    if (!mounted) return;
    switch (tool) {
      case 'assets':
        await Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => AcademyLessonAssetsScreen(
                    lessonId: '${row['id']}',
                    lessonTitle: '${row['title']}',
                    programId: widget.programId)));
      case 'tasks':
        await Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => AcademyTrainingAssignmentsScreen(
                    lessonId: '${row['id']}',
                    lessonTitle: '${row['title']}',
                    programId: widget.programId)));
      case 'quizzes':
        await Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => AcademyPracticeQuizzesScreen(
                    lessonId: '${row['id']}',
                    lessonTitle: '${row['title']}',
                    programId: widget.programId)));
      case 'moves':
        await Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => AcademyUnitLessonTransfersScreen(
                    courseId: widget.courseId)));
    }
  }

  Future<void> _scanPortfolio({bool restart = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      Map<String, dynamic> reply;
      if (_scanState == null || restart) {
        if (!restart) {
          try {
            reply = await _call('portfolioScan', {'operation': 'status'});
          } catch (_) {
            reply = await _call('portfolioScan',
                {'operation': 'start', 'expectedRevision': 0, 'restart': true});
          }
        } else {
          reply = await _call('portfolioScan', {
            'operation': 'start',
            'expectedRevision': _scanState?['revision'] ?? 0,
            'restart': true
          });
        }
      } else {
        reply = await _call('portfolioScan', {'operation': 'status'});
      }
      var state = Map<String, dynamic>.from(reply['scan'] as Map);
      // A bounded, foreground-only sequence; no unrequested background tasks.
      for (var i = 0; i < 40 && state['complete'] != true; i++) {
        final result = await _call('portfolioScan',
            {'operation': 'advance', 'expectedRevision': state['revision']});
        state = Map<String, dynamic>.from(result['scan'] as Map);
        if (mounted) setState(() => _scanState = state);
      }
      if (!mounted) return;
      setState(() => _scanState = state);
      if (restart) {
        setState(() {
          _exportPart = 0;
          _exportCursor = null;
          _exportFinished = false;
        });
      }
      if (state['complete'] == true) {
        final metrics = Map<String, dynamic>.from(state['summary'] as Map);
        await showSettledDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('المحفظة المؤسسية المكتملة'),
                    content: SizedBox(
                        width: 550,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text('عدد الدروس: ${metrics['loadedLessons']} • '
                                  'منشورة: ${metrics['published']} • مسودات: ${metrics['drafts']}'),
                              Text(
                                  'عدد سجلات الفهرس المفحوصة: ${state['inspectedRecords']}'),
                              Text(
                                  'المدة: ${metrics['plannedSeconds']} ثانية • '
                                  'أجزاء المحتوى: ${metrics['contentBlocks']}'),
                              const Text(
                                  'النسبة/النتائج الرسمية للطلاب لا تدخل في هذا الجرد.'),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق'))
                    ]));
      } else {
        setState(() => _error = 'اكتمل فحص ${state['inspectedRecords']} سجلًا في '
            '${state['pages']} صفحات. اختر «استكمال المسح» للمتابعة. لا يوجد إجمالي نهائي حتى الآن.');
      }
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر استكمال المسح، أو تغير المصدر: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPortfolioSegment() async {
    if (_busy || _exportFinished || _scanState?['complete'] != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      String? cursor = _exportCursor;
      bool more = true;
      final buffer = StringBuffer();
      var pages = 0, records = 0;
      while (more && pages < 40) {
        final result = await _call('portfolioScan',
            {'operation': 'exportPage', if (cursor != null) 'cursor': cursor});
        final csv = '${result['csv'] ?? ''}'.replaceFirst('\uFEFF', '');
        final line = csv.indexOf('\r\n');
        if (line < 0) throw StateError('صيغة التصدير غير مكتملة');
        if (pages == 0) buffer.write('\uFEFF${csv.substring(0, line)}\r\n');
        final body = csv.substring(line + 2);
        if (body.isNotEmpty) buffer.write('$body\r\n');
        records += (result['rows'] as num?)?.toInt() ?? 0;
        more = result['hasMore'] == true;
        cursor = result['nextCursor'] as String?;
        pages++;
      }
      final nextPart = _exportPart + 1;
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير بيانات الدروس المدققة (جزء $nextPart)',
          fileName: 'course_${widget.courseId}_lessons_part_$nextPart.csv',
          type: FileType.custom,
          allowedExtensions: const ['csv'],
          bytes: Uint8List.fromList(utf8.encode(buffer.toString())));
      if (path == null || !mounted) return;
      setState(() {
        _exportPart = nextPart;
        _exportCursor = cursor;
        _exportFinished = !more;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('حُفظ الجزء $nextPart • $records درسًا. '
              '${more ? 'توجد صفحات إضافية للتصدير.' : 'تم تصدير جميع الصفحات.'}')));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر حفظ جزء التقرير: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _portfolio() async {
    if (_busy) return;
    try {
      final result = await _call('portfolio', {'format': 'csv'});
      final summary = Map<String, dynamic>.from(result['summary'] as Map);
      final groups = _rows(result['byUnit']);
      final csv = '${result['csv'] ?? ''}';
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('محفظة الدروس المؤسسية الكاملة'),
                content: SizedBox(
                    width: 640,
                    height: 430,
                    child: ListView(children: [
                      Text('إجمالي الدروس: ${summary['loadedLessons']} • '
                          'منشورة: ${summary['published']} • مسودات: ${summary['drafts']} • '
                          'بانتظار الموافقة: ${summary['submitted']}'),
                      Text(
                          'المدة المخططة: ${summary['plannedSeconds']} ثانية • '
                          'قطع المحتوى: ${summary['contentBlocks']} • '
                          'المتطلبات السابقة: ${summary['prerequisiteLinks']}'),
                      const Text(
                          'هذا جرد لمحتوى الدورة، وليس درجات الطلاب أو نسب حضورهم.'),
                      const Divider(),
                      for (final u in groups)
                        ListTile(
                            dense: true,
                            title: Text('${u['title']}'),
                            subtitle: Text(
                                'دروس: ${u['totalLessons']} • منشورة: ${u['published']} • '
                                'مسودات: ${u['drafts']} • ساعات بالثواني: ${u['plannedSeconds']}')),
                    ])),
                actions: [
                  TextButton.icon(
                      onPressed: () async {
                        try {
                          final path = await FilePicker.platform.saveFile(
                              dialogTitle:
                                  'تصدير جميع دروس الدورة المعتمدة في المحفظة',
                              fileName:
                                  'course_${widget.courseId}_lessons_complete.csv',
                              type: FileType.custom,
                              allowedExtensions: const ['csv'],
                              bytes: Uint8List.fromList(utf8.encode(csv)));
                          if (path != null && ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                                content: Text(
                                    'تعذر حفظ المحفظة: ${describeError(e)}')));
                          }
                        }
                      },
                      icon: const Icon(Icons.save_alt_outlined),
                      label: const Text('حفظ CSV شامل')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق')),
                ],
              ));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر إعداد محفظة الدروس: ${describeError(e)}. '
            'إن تجاوزت الدورة 300 سجل، استخدم صفحات التقرير بدلًا من اعتبار النتائج مكتملة.');
      }
    }
  }

  Future<void> _importJson() async {
    if (_busy || !_ready) return;
    try {
      final files = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['json'],
          withData: true);
      if (files == null || files.files.isEmpty) return;
      final file = files.files.single;
      if (file.size > 230000 || file.bytes == null) {
        throw StateError('ملف JSON أكبر من حد الدفعة أو لا يمكن قراءته');
      }
      final value = jsonDecode(utf8.decode(file.bytes!));
      final entries = value is List
          ? value
          : value is Map && value['lessons'] is List
              ? value['lessons'] as List
              : const [];
      if (entries.isEmpty ||
          entries.length > 20 ||
          entries.any((row) => row is! Map)) {
        throw StateError('اختر قائمة من 1 إلى 20 درسًا في دفعة واحدة');
      }
      if (!mounted) return;
      final yes = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('معاينة الاستيراد المؤسسي'),
                  content: SizedBox(
                      width: 540,
                      child: SingleChildScrollView(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                            Text(
                                'ملف: ${file.name} • عدد الدروس: ${entries.length}'),
                            for (final row in entries.take(12))
                              Text('${row['recordId']}: ${row['title']}'),
                            const SizedBox(height: 8),
                            const Text(
                                'سينشئ النظام مسودات جديدة فقط. أي تعارض في المعرّف أو '
                                'ترتيب الدرس يوقف تلك الخطوة دون اعتمادها. الدروس تحتاج مراجعة ونشرًا مستقلًا.'),
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('إنشاء دفعة مسودات'))
                  ]));
      if (yes != true || !mounted) return;
      final batchId = 'import_${DateTime.now().microsecondsSinceEpoch}';
      final result = await _call('bulkImport', {
        'operation': 'start',
        'batchId': batchId,
        'expectedCourseRevision': _courseRevision,
        'lessons':
            entries.map((e) => Map<String, dynamic>.from(e as Map)).toList()
      });
      if (!mounted) return;
      setState(() {
        _importBatchId = batchId;
        _importBatchState = Map<String, dynamic>.from(result['batch'] as Map);
      });
      await _advanceImport();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر استيراد المناهج: ${describeError(e)}');
      }
    }
  }

  Future<void> _resumeImport() async {
    if (_busy) return;
    final controller = TextEditingController(text: _importBatchId ?? '');
    String? id;
    try {
      id = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('استكمال استيراد الدروس'),
                  content: TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: controller,
                      decoration: const InputDecoration(
                          labelText: 'معرّف دفعة الاستيراد الذي أُنشئ سابقًا')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(ctx, controller.text.trim()),
                        child: const Text('استكمال'))
                  ])));
    } finally {
      controller.dispose();
    }
    if (id == null || id.isEmpty) return;
    try {
      final status =
          await _call('bulkImport', {'operation': 'status', 'batchId': id});
      if (!mounted) return;
      setState(() {
        _importBatchId = id;
        _importBatchState = Map<String, dynamic>.from(status['batch'] as Map);
      });
      await _advanceImport();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر استئناف الدفعة: ${describeError(e)}');
      }
    }
  }

  Future<void> _advanceImport() async {
    if (_busy || _importBatchId == null || _importBatchState == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var batch = Map<String, dynamic>.from(_importBatchState!);
      for (var n = 0; n < 20 && batch['status'] == 'running'; n++) {
        final result = await _call('bulkImport', {
          'operation': 'advance',
          'batchId': _importBatchId,
          'expectedRevision': batch['revision']
        });
        batch = Map<String, dynamic>.from(result['batch'] as Map);
        if (mounted) setState(() => _importBatchState = batch);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'تم إنشاء ${batch['processed']} من ${batch['total']} مسودة. '
                '${batch['status'] == 'completed' ? 'انتهى الاستيراد؛ راجع الدروس قبل النشر.' : 'يمكن استكمال البقية من الدفعة.'}')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر متابعة الدفعة. '
            'المسودات المكتملة محفوظة، ويمكن استئناف التالية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  Future<void> _qualityPage() async {
    if (_busy) return;
    try {
      final data = await _call('qualityPage',
          {if (_cursors[_page] != null) 'cursor': _cursors[_page]});
      final items = _rows(data['items']);
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('مراجعة جودة الصفحة ${_page + 1}'),
                  content: SizedBox(
                      height: 410,
                      width: 600,
                      child: ListView(children: [
                        Text(
                            'الدروس التي تحتاج تصحيحًا: ${data['needsAttention']} '
                            'من ${items.length} درسًا مفحوصًا.'),
                        for (final item in items)
                          ListTile(
                              dense: true,
                              leading: Icon(item['ready'] == true
                                  ? Icons.check_circle_outline
                                  : Icons.warning_amber_outlined),
                              title: Text('${item['title']}'),
                              subtitle: Text(item['ready'] == true
                                  ? 'جاهز مبدئيًا'
                                  : (item['issues'] as List? ?? [])
                                      .join('، '))),
                        const Text('فحص الجودة للمحتوى والمتطلبات الحالية؛ '
                            'لا يفحص توافر روابط الإنترنت الخارجية، ولا يمنح موافقة نشر.'),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر فحص جودة الصفحة: ${describeError(e)}');
      }
    }
  }

  Future<void> _exportPage() async {
    try {
      final data = await _call('list', {
        'format': 'csv',
        if (_cursors[_page] != null) 'cursor': _cursors[_page]
      });
      final csv = '${data['csv'] ?? ''}';
      if (csv.isEmpty) throw StateError('الصفحة فارغة');
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير بيانات الدروس في الصفحة الحالية',
          fileName: 'lessons_${widget.courseId}_page_${_page + 1}.csv',
          type: FileType.custom,
          allowedExtensions: const ['csv'],
          bytes: Uint8List.fromList(utf8.encode(csv)));
      if (path != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'حُفظ تقرير هذه الصفحة؛ ليس تقريرًا شاملًا لكل دروس الدورة.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تصدير الصفحة: ${describeError(e)}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _items.where((r) {
      final s = _search.text.toLowerCase().trim();
      return (_status == 'all' || r['status'] == _status) &&
          (_selectedUnit == null || r['unitId'] == _selectedUnit) &&
          (s.isEmpty ||
              '${r['title']}'.toLowerCase().contains(s) ||
              '${r['id']}'.toLowerCase().contains(s));
    }).toList()
      ..sort((a, b) {
        final aUnit = _units.indexWhere((u) => u['id'] == a['unitId']);
        final bUnit = _units.indexWhere((u) => u['id'] == b['unitId']);
        final byUnit = aUnit.compareTo(bUnit);
        return byUnit != 0
            ? byUnit
            : ((a['sequence'] as num?)?.toInt() ?? 0)
                .compareTo((b['sequence'] as num?)?.toInt() ?? 0);
      });
    return Directionality(
        textDirection: TextDirection.rtl,
        child: Theme(
          data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
          child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('استوديو إدارة الدروس'),
                  actions: [
                    IconButton(
                        tooltip: 'تحديث',
                        onPressed: _busy ? null : _load,
                        icon: const Icon(Icons.refresh_outlined))
                  ]),
              body: ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.courseTitle,
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              const SizedBox(height: 5),
                              const Text(
                                  'مركز التحكم المؤسسي: المسودات والمحتوى والترتيب '
                                  'والاعتماد وفحص الارتباطات. الحفظ ليس نشرًا؛ اعتماد مستقل إلزامي.'),
                              const SizedBox(height: 10),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                FilledButton.icon(
                                    onPressed: _busy || !_ready
                                        ? null
                                        : () => _openEditor(),
                                    icon: const Icon(Icons.add_circle_outline),
                                    label: const Text('درس جديد')),
                                OutlinedButton.icon(
                                    onPressed:
                                        _busy || !_ready ? null : _exportPage,
                                    icon: const Icon(Icons.download_outlined),
                                    label: const Text('تصدير الصفحة CSV')),
                                OutlinedButton.icon(
                                    onPressed:
                                        _busy || !_ready ? null : _importJson,
                                    icon:
                                        const Icon(Icons.upload_file_outlined),
                                    label:
                                        const Text('استيراد JSON إلى مسودات')),
                                OutlinedButton.icon(
                                    onPressed:
                                        _busy || !_ready ? null : _resumeImport,
                                    icon: const Icon(Icons.refresh_outlined),
                                    label: const Text('استكمال دفعة استيراد')),
                                if (_importBatchState != null)
                                  Chip(
                                      label: Text(
                                          'الاستيراد: ${_importBatchState!['processed']} من ${_importBatchState!['total']}')),
                                OutlinedButton.icon(
                                    onPressed:
                                        _busy || !_ready ? null : _portfolio,
                                    icon: const Icon(Icons.analytics_outlined),
                                    label: const Text('محفظة الدروس الكاملة')),
                                OutlinedButton.icon(
                                    onPressed: _busy || !_ready
                                        ? null
                                        : () => _scanPortfolio(),
                                    icon: const Icon(Icons.manage_search),
                                    label: Text(_scanState?['complete'] == true
                                        ? 'إجمالي الدروس المدقق'
                                        : _scanState == null
                                            ? 'مسح شامل للدورات الكبيرة'
                                            : 'استكمال المسح')),
                                if (_scanState != null)
                                  OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _scanPortfolio(restart: true),
                                      icon: const Icon(
                                          Icons.restart_alt_outlined),
                                      label: const Text('إعادة فحص شامل')),
                                if (_scanState?['complete'] == true &&
                                    !_exportFinished)
                                  OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : _exportPortfolioSegment,
                                      icon: const Icon(Icons.save_alt_outlined),
                                      label: Text(
                                          'تصدير CSV مجزأ (${_exportPart + 1})')),
                                OutlinedButton.icon(
                                    onPressed:
                                        _busy || !_ready ? null : _qualityPage,
                                    icon: const Icon(Icons.rule_outlined),
                                    label: const Text('فحص جودة الصفحة')),
                                Chip(label: Text('الصفحة ${_page + 1}')),
                                Chip(
                                    label:
                                        Text('مراجعة الدورة $_courseRevision')),
                                OutlinedButton.icon(
                                    onPressed: _busy || !_ready
                                        ? null
                                        : () => Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    AcademyCourseProgressScreen(
                                                        courseId:
                                                            widget.courseId,
                                                        courseTitle:
                                                            widget.courseTitle,
                                                        programId:
                                                            widget.programId))),
                                    icon: const Icon(Icons.insights_outlined),
                                    label: const Text('تحليلات الدورة')),
                              ]),
                            ]))),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(_error!,
                              style:
                                  const TextStyle(color: Colors.deepOrange)))),
                if (_ready) ...[
                  const SizedBox(height: 10),
                  HorizonFlow(spacing: 6, runSpacing: 7, children: [
                    HorizonInfoChip(
                        label: Text(
                            'دروس الصفحة: ${_summary['loadedLessons'] ?? 0}')),
                    HorizonInfoChip(
                        label: Text('منشورة: ${_summary['published'] ?? 0}')),
                    HorizonInfoChip(
                        label: Text('مسودات: ${_summary['drafts'] ?? 0}')),
                    HorizonInfoChip(
                        label: Text(
                            'بانتظار المراجعة: ${_summary['submitted'] ?? 0}')),
                    HorizonInfoChip(
                        label:
                            Text('محتويات: ${_summary['contentBlocks'] ?? 0}')),
                    HorizonInfoChip(
                        label: Text(
                            'الوقت المخطط: ${_summary['plannedSeconds'] ?? 0} ثانية')),
                  ]),
                  const Text(
                      'هذه مؤشرات الصفحة المحمّلة وليست الإجمالي الرسمي لكل الدروس.',
                      style: TextStyle(fontSize: 12)),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          labelText: 'ابحث بعنوان الدرس أو معرّفه')),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    SizedBox(
                        width: 195,
                        child: AcademyDropdownFormField<String>(
                            isExpanded: true,
                            initialValue: _selectedUnit,
                            decoration:
                                const InputDecoration(labelText: 'الوحدة'),
                            items: [
                              const DropdownMenuItem<String>(
                                  value: null, child: Text('كل الوحدات')),
                              for (final unit in _units)
                                DropdownMenuItem<String>(
                                    value: '${unit['id']}',
                                    child: Text('${unit['title']}'))
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedUnit = v))),
                    SizedBox(
                        width: 195,
                        child: AcademyDropdownFormField<String>(
                            isExpanded: true,
                            initialValue: _status,
                            decoration:
                                const InputDecoration(labelText: 'حالة الدرس'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'all', child: Text('كل الحالات')),
                              DropdownMenuItem(
                                  value: 'draft', child: Text('مسودة')),
                              DropdownMenuItem(
                                  value: 'submitted',
                                  child: Text('بانتظار الاعتماد')),
                              DropdownMenuItem(
                                  value: 'published', child: Text('منشور'))
                            ],
                            onChanged: (v) =>
                                setState(() => _status = v ?? 'all'))),
                  ]),
                  const SizedBox(height: 10),
                  for (final lesson in filtered)
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading:
                                          const Icon(Icons.menu_book_outlined),
                                      title: Text(
                                          '${lesson['sequence']} — ${lesson['title']}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                      subtitle: Text(
                                          '${_unitName(lesson['unitId']?.toString())} • '
                                          '${lesson['status']} • إصدار ${lesson['revision']} • '
                                          '${lesson['durationSeconds']} ثانية • '
                                          '${lesson['blocksCount']} أجزاء محتوى')),
                                  Wrap(spacing: 6, runSpacing: 6, children: [
                                    OutlinedButton.icon(
                                        onPressed: _busy
                                            ? null
                                            : () => _openEditor(lesson),
                                        icon: const Icon(Icons.edit_outlined),
                                        label: const Text('محتوى الدرس')),
                                    OutlinedButton.icon(
                                        onPressed:
                                            _busy ? null : () => _clone(lesson),
                                        icon: const Icon(Icons.copy_outlined),
                                        label: const Text('نسخ مسودة')),
                                    OutlinedButton.icon(
                                        onPressed: () => _quality(lesson),
                                        icon: const Icon(
                                            Icons.fact_check_outlined),
                                        label: const Text('جودة المحتوى')),
                                    OutlinedButton.icon(
                                        onPressed: () => _impact(lesson),
                                        icon: const Icon(
                                            Icons.account_tree_outlined),
                                        label: const Text('الارتباطات')),
                                    OutlinedButton.icon(
                                        onPressed: () => _history(lesson),
                                        icon: const Icon(Icons.history),
                                        label: const Text('سجل التغييرات')),
                                    OutlinedButton.icon(
                                        onPressed: () => _versions(lesson),
                                        icon: const Icon(
                                            Icons.history_edu_outlined),
                                        label:
                                            const Text('الإصدارات والاستعادة')),
                                    if (lesson['status'] == 'published')
                                      OutlinedButton.icon(
                                          onPressed: () => _lessonGate(lesson),
                                          icon: const Icon(
                                              Icons.lock_clock_outlined),
                                          label:
                                              const Text('إتاحة وجدولة الدرس')),
                                    if (lesson['status'] == 'published')
                                      PopupMenuButton<String>(
                                          tooltip: 'إدارة أدوات الدرس',
                                          onSelected: (tool) =>
                                              _tools(lesson, tool),
                                          itemBuilder: (_) => const [
                                                PopupMenuItem(
                                                    value: 'assets',
                                                    child: Text(
                                                        'المرفقات المحمية')),
                                                PopupMenuItem(
                                                    value: 'tasks',
                                                    child: Text(
                                                        'الواجبات والتكليفات')),
                                                PopupMenuItem(
                                                    value: 'quizzes',
                                                    child: Text(
                                                        'الاختبارات التدريبية')),
                                                PopupMenuItem(
                                                    value: 'moves',
                                                    child: Text(
                                                        'نقل الدرس بين الوحدات')),
                                              ],
                                          child: const Chip(
                                              label: Text('أدوات الدرس'))),
                                    if (lesson['status'] == 'draft')
                                      FilledButton.icon(
                                          onPressed: _busy
                                              ? null
                                              : () => _decide(lesson, 'submit'),
                                          icon: const Icon(Icons.send_outlined),
                                          label: const Text('إرسال للمراجعة')),
                                    if (lesson['status'] == 'submitted' &&
                                        _role == 'admin') ...[
                                      FilledButton.icon(
                                          onPressed: _busy
                                              ? null
                                              : () =>
                                                  _decide(lesson, 'approve'),
                                          icon: const Icon(
                                              Icons.verified_outlined),
                                          label: const Text('اعتماد')),
                                      OutlinedButton(
                                          onPressed: _busy
                                              ? null
                                              : () => _decide(lesson, 'reject'),
                                          child: const Text('رفض')),
                                    ],
                                  ]),
                                ]))),
                  if (filtered.isEmpty && !_busy)
                    const Card(
                        child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('لا توجد دروس مطابقة في هذه الصفحة.'))),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(
                        tooltip: 'الصفحة السابقة',
                        onPressed: _busy || _page == 0
                            ? null
                            : () async {
                                setState(() => _page--);
                                await _load();
                              },
                        icon: const Icon(Icons.chevron_right)),
                    Text('الصفحة ${_page + 1}'),
                    IconButton(
                        tooltip: 'الصفحة التالية',
                        onPressed: _busy || !_more
                            ? null
                            : () async {
                                setState(() => _page++);
                                await _load();
                              },
                        icon: const Icon(Icons.chevron_left)),
                  ]),
                ],
              ])),
        ));
  }
}

class _ContentEditor {
  _ContentEditor({this.kind = 'text', String title = '', String value = ''})
      : title = TextEditingController(text: title),
        value = TextEditingController(text: value);
  String kind;
  final TextEditingController title, value;
  void dispose() {
    title.dispose();
    value.dispose();
  }
}

/// A structured content editor: the official schema is still enforced on the
/// server when previewing and saving. Supports up to 20 media/text blocks.
class AcademyLessonEditorScreen extends StatefulWidget {
  const AcademyLessonEditorScreen(
      {super.key,
      required this.courseId,
      required this.courseRevision,
      required this.units,
      required this.send,
      this.initial});
  final String courseId;
  final int courseRevision;
  final List<Map<String, dynamic>> units;
  final Map<String, dynamic>? initial;
  final Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)
      send;
  @override
  State<AcademyLessonEditorScreen> createState() => _LessonEditorState();
}

class _LessonEditorState extends State<AcademyLessonEditorScreen> {
  late final TextEditingController _id,
      _title,
      _description,
      _sequence,
      _seconds,
      _dependencies;
  late String? _unit;
  late int _revision;
  final _blocks = <_ContentEditor>[];
  String? _message;
  bool _busy = false, _saved = false;
  @override
  void initState() {
    super.initState();
    final row = widget.initial ?? {};
    _id = TextEditingController(
        text:
            '${row['id'] ?? 'lesson_${DateTime.now().millisecondsSinceEpoch}'}');
    _title = TextEditingController(text: '${row['title'] ?? ''}');
    _description = TextEditingController(text: '${row['description'] ?? ''}');
    _sequence = TextEditingController(text: '${row['sequence'] ?? 0}');
    _seconds = TextEditingController(text: '${row['durationSeconds'] ?? 0}');
    _dependencies = TextEditingController(
        text:
            (row['prerequisites'] as List? ?? []).map((e) => '$e').join('، '));
    _unit = row['unitId']?.toString();
    if (_unit == null || _unit!.isEmpty) {
      _unit = widget.units.isNotEmpty ? '${widget.units.first['id']}' : null;
    }
    _revision = (row['revision'] as num?)?.toInt() ?? 0;
    for (final raw in (row['contentBlocks'] as List? ?? [])) {
      if (raw is Map) {
        _blocks.add(_ContentEditor(
            kind: '${raw['kind'] ?? 'text'}',
            title: '${raw['title'] ?? ''}',
            value:
                '${raw['kind'] == 'text' ? raw['body'] ?? '' : raw['url'] ?? ''}'));
      }
    }
    if (_blocks.isEmpty) _blocks.add(_ContentEditor());
  }

  @override
  void dispose() {
    for (final c in [
      _id,
      _title,
      _description,
      _sequence,
      _seconds,
      _dependencies
    ]) {
      c.dispose();
    }
    for (final b in _blocks) {
      b.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _payload() {
    final prereqs = _dependencies.text
        .split(RegExp(r'[,،\n]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return {
      'recordId': _id.text.trim(),
      'title': _title.text.trim(),
      'description': _description.text.trim(),
      'unitId': _unit ?? '',
      'expectedRevision': _revision,
      'sequence': int.parse(_sequence.text.trim()),
      'durationSeconds': int.parse(_seconds.text.trim()),
      'prerequisites': prereqs,
      'contentBlocks': [
        for (final b in _blocks)
          if (b.title.text.trim().isNotEmpty || b.value.text.trim().isNotEmpty)
            {
              'kind': b.kind,
              'title': b.title.text.trim(),
              if (b.kind == 'text')
                'body': b.value.text.trim()
              else
                'url': b.value.text.trim()
            }
      ]
    };
  }

  Future<void> _action(String action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final values = _payload();
      final res = await widget.send(action, {'lesson': values});
      if (!mounted) return;
      setState(() {
        if (action == 'save') {
          _revision = (res['revision'] as num).toInt();
          _saved = true;
          _message =
              'حُفظت المسودة بالإصدار $_revision. يجب إرسالها للمراجعة ثم اعتمادها.';
        } else {
          final issues = (res['issues'] as List? ?? []).join('، ');
          _message = res['valid'] == true
              ? 'فحص مبدئي ناجح. سيعيد الخادم التحقق عند الحفظ والاعتماد.'
              : 'تحتاج الخطة تصحيحًا: $issues';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذّر تنفيذ الإجراء: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _addBlock(String kind) {
    if (_blocks.length >= 20) {
      setState(() => _message = 'الحد الأعلى 20 قطعة محتوى');
      return;
    }
    setState(() => _blocks.add(_ContentEditor(kind: kind)));
  }

  void _deleteBlock(int index) {
    setState(() {
      final block = _blocks.removeAt(index);
      block.dispose();
    });
  }

  void _moveBlock(int index, int offset) {
    final target = index + offset;
    if (target < 0 || target >= _blocks.length) return;
    setState(() {
      final block = _blocks.removeAt(index);
      _blocks.insert(target, block);
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: Text(widget.initial == null ? 'إنشاء درس' : 'تحرير درس'),
                actions: [
                  IconButton(
                      onPressed: () => Navigator.pop(context, _saved),
                      icon: const Icon(Icons.close),
                      tooltip: 'إغلاق المحرر')
                ]),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('هوية الدرس والمحتوى',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 18)),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: _id,
                                enabled: _revision == 0,
                                decoration: const InputDecoration(
                                    labelText: 'المعرّف الثابت للدرس')),
                            TextField(
                                controller: _title,
                                maxLength: 180,
                                decoration: const InputDecoration(
                                    labelText: 'عنوان الدرس')),
                            TextField(
                                controller: _description,
                                maxLength: 3000,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                    labelText: 'وصف ومخرجات الدرس')),
                            AcademyDropdownFormField<String>(
                                isExpanded: true,
                                initialValue: _unit,
                                decoration:
                                    const InputDecoration(labelText: 'الوحدة'),
                                items: [
                                  for (final unit in widget.units)
                                    DropdownMenuItem<String>(
                                        value: '${unit['id']}',
                                        child: Text('${unit['title']}'))
                                ],
                                onChanged: (v) => setState(() => _unit = v)),
                            Wrap(spacing: 10, runSpacing: 8, children: [
                              SizedBox(
                                  width: 170,
                                  child: TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: _sequence,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText: 'الترتيب (1–100)'))),
                              SizedBox(
                                  width: 190,
                                  child: TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: _seconds,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText: 'المدة بالثواني'))),
                            ]),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.long)
                                ],
                                controller: _dependencies,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                    labelText: 'الدروس السابقة (حتى 8 معرّفات)',
                                    helperText:
                                        'فواصل عربية/إنجليزية؛ يجب أن تكون منشورة وأقدم ترتيبًا')),
                            const SizedBox(height: 8),
                            const Text(
                                'حفظ درس منشور يتطلب إعادة اعتماده؛ '
                                'قد يؤدي تغيير محتواه إلى إبطال أدلة الإنجاز المرتبطة بإصداره.',
                                style: TextStyle(fontSize: 12)),
                          ]))),
              const SizedBox(height: 12),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('محرر المحتوى — ${_blocks.length}/20',
                                style: Theme.of(context).textTheme.titleMedium),
                            const Text(
                                'نص تعليمي، فيديو HTTPS، ملف خارجي HTTPS، أو رابط مرجعي. '
                                'المرفقات المحمية تُدار من شاشة المرفقات المستقلة.'),
                            for (var i = 0; i < _blocks.length; i++)
                              Card(
                                  key: ValueKey(_blocks[i]),
                                  child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Column(children: [
                                        Row(children: [
                                          Expanded(
                                              child: AcademyDropdownFormField<
                                                      String>(
                                                  isExpanded: true,
                                                  initialValue: _blocks[i].kind,
                                                  items: const [
                                                    DropdownMenuItem(
                                                        value: 'text',
                                                        child: Text('نص')),
                                                    DropdownMenuItem(
                                                        value: 'video',
                                                        child: Text('فيديو')),
                                                    DropdownMenuItem(
                                                        value: 'file',
                                                        child:
                                                            Text('ملف خارجي')),
                                                    DropdownMenuItem(
                                                        value: 'link',
                                                        child: Text('مرجع'))
                                                  ],
                                                  onChanged: (v) {
                                                    if (v != null) {
                                                      setState(() =>
                                                          _blocks[i].kind = v);
                                                    }
                                                  })),
                                          IconButton(
                                              tooltip: 'رفع',
                                              onPressed: i == 0
                                                  ? null
                                                  : () => _moveBlock(i, -1),
                                              icon: const Icon(
                                                  Icons.keyboard_arrow_up)),
                                          IconButton(
                                              tooltip: 'خفض',
                                              onPressed: i == _blocks.length - 1
                                                  ? null
                                                  : () => _moveBlock(i, 1),
                                              icon: const Icon(
                                                  Icons.keyboard_arrow_down)),
                                          IconButton(
                                              tooltip: 'حذف القطعة',
                                              onPressed: () => _deleteBlock(i),
                                              icon: const Icon(
                                                  Icons.delete_outline))
                                        ]),
                                        TextField(
                                            controller: _blocks[i].title,
                                            maxLength: 160,
                                            decoration: const InputDecoration(
                                                labelText: 'عنوان القطعة')),
                                        TextField(
                                            inputFormatters: [
                                              LengthLimitingTextInputFormatter(
                                                  TextLimits.short)
                                            ],
                                            controller: _blocks[i].value,
                                            maxLines: _blocks[i].kind == 'text'
                                                ? 5
                                                : 1,
                                            decoration: InputDecoration(
                                                labelText:
                                                    _blocks[i].kind == 'text'
                                                        ? 'النص التعليمي'
                                                        : 'رابط HTTPS خارجي')),
                                      ]))),
                            HorizonFlow(spacing: 8, runSpacing: 8, children: [
                              OutlinedButton.icon(
                                  onPressed:
                                      _busy ? null : () => _addBlock('text'),
                                  icon: const Icon(Icons.article_outlined),
                                  label: const Text('إضافة نص')),
                              OutlinedButton.icon(
                                  onPressed:
                                      _busy ? null : () => _addBlock('video'),
                                  icon:
                                      const Icon(Icons.video_library_outlined),
                                  label: const Text('إضافة فيديو')),
                              OutlinedButton.icon(
                                  onPressed:
                                      _busy ? null : () => _addBlock('file'),
                                  icon: const Icon(Icons.attach_file),
                                  label: const Text('إضافة ملف/مرجع')),
                            ]),
                          ]))),
              if (_busy) const LinearProgressIndicator(),
              if (_message != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_message!))),
              const SizedBox(height: 12),
              HorizonFlow(spacing: 10, runSpacing: 9, children: [
                OutlinedButton.icon(
                    onPressed: _busy ? null : () => _action('preview'),
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('فحص جاهزية الدرس')),
                FilledButton.icon(
                    onPressed: _busy ? null : () => _action('save'),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('حفظ مسودة معتمدة خادميًا')),
                TextButton(
                    onPressed: () => Navigator.pop(context, _saved),
                    child: const Text('رجوع إلى القائمة')),
              ]),
            ])),
      ));
}
