import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_prerequisite_graph.dart';

import '../../core/errors/academy_error_text.dart';

/// Institutional prerequisite management, independent of local authoring links.
/// All changes are validated, authorized and audited again on the server.
class AcademyPrerequisitesScreen extends StatefulWidget {
  const AcademyPrerequisitesScreen(
      {super.key,
      required this.courseId,
      required this.courseTitle,
      this.legacyLinks = const []});
  final String courseId, courseTitle;

  /// Read-only legacy authoring links for supervised import. Never grant access.
  final List<Map<String, dynamic>> legacyLinks;
  @override
  State<AcademyPrerequisitesScreen> createState() =>
      _AcademyPrerequisitesState();
}

class _AcademyPrerequisitesState extends State<AcademyPrerequisitesScreen> {
  static const _types = <String, String>{
    'lesson': 'درس',
    'unit': 'وحدة',
    'course': 'دورة',
    'quiz': 'اختبار تدريبي',
    'assignment': 'واجب تدريبي',
    'competency': 'كفاءة',
    'official_exam': 'امتحان رسمي معتمد',
    'certificate': 'شهادة معترف بها بعد مراجعة',
    'equivalency': 'معادلة مؤسسية معتمدة',
  };
  static const _states = <String, String>{
    'draft': 'مسودة',
    'submitted': 'بانتظار الاعتماد',
    'published': 'منشور',
    'rejected': 'معاد للتعديل',
    'retired': 'موقوف',
  };
  static const _effects = <String, String>{
    'block': 'قفل عند عدم الاستيفاء',
    'hide': 'إخفاء حتى الاستيفاء',
    'advisory': 'إرشادي دون قفل',
  };
  static const _strategies = <String, String>{
    'all': 'جميع الشروط',
    'any': 'شرط واحد يكفي',
    'at_least': 'عدد محدد من الشروط',
  };
  String? _institution, _uid, _role, _error, _cursor;
  bool _busy = false, _hasMore = true;
  int _tab = 0;
  String _query = '', _state = 'all';
  final _items = <Map<String, dynamic>>[];
  final _lessons = <Map<String, dynamic>>[];
  final _units = <Map<String, dynamic>>[];
  final _batchSelection = <String>{};
  Map<String, dynamic>? _selected;
  @override
  void initState() {
    super.initState();
    _identify();
  }

  Future<void> _identify() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('تحتاج حسابًا أكاديميًا موثقًا');
      }
      final token = await user.getIdTokenResult();
      final institution = token.claims?['institutionId'];
      final role = token.claims?['role'];
      if (institution is! String ||
          institution.isEmpty ||
          !const {'admin', 'teacher'}.contains(role)) {
        throw StateError('يجب أن تكون معلمًا أو مسؤولًا مخولًا');
      }
      if (!mounted) return;
      setState(() {
        _institution = institution;
        _role = '$role';
        _uid = user.uid;
      });
      await Future.wait([_load(reset: true), _loadCatalog()]);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تأكيد الصلاحيات: ${describeError(e)}');
      }
    }
  }

  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> extra = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        user.uid != _uid ||
        !user.emailVerified ||
        _institution == null) {
      throw StateError('تغير الحساب أو انتهت الجلسة');
    }
    await ensureAcademyAppCheck();
    final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyPrerequisites')
        .call({
      'action': action,
      'institutionId': _institution,
      'courseId': widget.courseId,
      ...extra,
    });
    return Map<String, dynamic>.from(reply.data as Map);
  }

  Future<Map<String, dynamic>> _studio(String action,
      [Map<String, dynamic> extra = const {}]) async {
    await ensureAcademyAppCheck();
    final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyLessonStudio')
        .call({
      'action': action,
      'institutionId': _institution,
      'courseId': widget.courseId,
      ...extra
    });
    return Map<String, dynamic>.from(reply.data as Map);
  }

  List<Map<String, dynamic>> _rows(dynamic value) =>
      (value as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
  Future<void> _load({bool reset = false}) async {
    if (_institution == null || _busy) return;
    if (reset) {
      _items.clear();
      _cursor = null;
      _hasMore = true;
      _batchSelection.clear();
    }
    if (!_hasMore) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result =
          await _call('list', {if (_cursor != null) 'cursor': _cursor});
      if (!mounted) return;
      final found = _rows(result['items']);
      final ids = _items.map((row) => '${row['policyId']}').toSet();
      setState(() {
        _items.addAll(found.where((r) => ids.add('${r['policyId']}')));
        _cursor = result['nextCursor'] as String?;
        _hasMore = result['hasMore'] == true;
        if (_selected != null) {
          final id = _selected!['policyId'];
          for (final r in _items) {
            if (r['policyId'] == id) {
              _selected = r;
              break;
            }
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر استرجاع السياسات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadCatalog() async {
    try {
      String? cursor;
      int pages = 0;
      final lessons = <Map<String, dynamic>>[],
          units = <Map<String, dynamic>>[];
      do {
        final result =
            await _studio('list', {if (cursor != null) 'cursor': cursor});
        if (pages == 0) {
          units.addAll(_rows(result['units']));
        }
        lessons.addAll(_rows(result['items']));
        cursor =
            result['hasMore'] == true ? result['nextCursor'] as String? : null;
        pages++;
      } while (cursor != null && pages < 12);
      if (!mounted) return;
      setState(() {
        _lessons
          ..clear()
          ..addAll(lessons);
        _units
          ..clear()
          ..addAll(units);
        if (cursor != null) {
          _error = 'دليل الدروس جزئي؛ استخدم المعرّف المباشر للعناصر الأخرى';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل دليل الدروس: ${describeError(e)}');
      }
    }
  }

  String _title(String type, String id) {
    if (type == 'course' && id == widget.courseId) return widget.courseTitle;
    final rows = type == 'lesson'
        ? _lessons
        : type == 'unit'
            ? _units
            : <Map<String, dynamic>>[];
    for (final row in rows) {
      if (row['id'] == id || row['lessonId'] == id || row['recordId'] == id) {
        return row['title']?.toString() ?? id;
      }
    }
    return id;
  }

  String _randomId() {
    final random = Random.secure();
    const abc =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';
    return 'pr_${List.generate(22, (_) => abc[random.nextInt(abc.length)]).join()}';
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<String?> _reason(String title) async {
    final ctl = TextEditingController();
    try {
      return await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [ctl],
              child: AlertDialog(
                  title: Text(title),
                  content: TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.long)
                      ],
                      controller: ctl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          labelText: 'سبب موثق (8 أحرف على الأقل)')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
                        child: const Text('تأكيد'))
                  ])));
    } finally {
      ctl.dispose();
    }
  }

  Future<void> _act(Map<String, dynamic> row, String action) async {
    final id = '${row['policyId']}';
    final revision = row['revision'];
    if (_busy) return;
    String? why;
    if (action == 'reject' || action == 'retire') {
      why = await _reason(
          action == 'retire' ? 'إيقاف سياسة منشورة' : 'إعادة السياسة للتعديل');
      if (why == null || why.length < 8) return;
    } else if (action == 'approve') {
      final ok = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('اعتماد ونشر سياسة المتطلبات'),
                  content: const Text(
                      'سيُعاد فحص المراجع والعلاقات الدائرية والتعارضات على الخادم. '
                      'يجب أن يكون المُعتمد مختلفًا عن صاحب السياسة.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('رجوع')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('اعتماد'))
                  ]));
      if (ok != true) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _call(action, {
        'policyId': id,
        'expectedRevision': revision,
        if (why != null) 'reason': why
      });
      _notice('تم تنفيذ الإجراء بعد تحقق الخادم');
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تنفيذ الإجراء: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load(reset: true);
  }

  Future<void> _edit(
      [Map<String, dynamic>? old, bool replacement = false]) async {
    if (_busy) return;
    final edited = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => _PrerequisiteEditor(
            courseId: widget.courseId,
            courseTitle: widget.courseTitle,
            lessons: _lessons,
            units: _units,
            initial: old,
            replacement: replacement,
            newId: _randomId,
            send: _call)));
    if (edited == true && mounted) await _load(reset: true);
  }

  Future<void> _proposeLink(String sourceId, String targetId) async {
    if (_busy || sourceId == targetId) {
      _notice('لا يمكن ربط الدرس بنفسه');
      return;
    }
    final proposed = {
      'title': 'متطلبات ${_title('lesson', targetId)}',
      'description':
          'مسودة رابط أنشئت من المصمم التفاعلي وتتطلب اعتمادًا مستقلاً',
      'targetType': 'lesson',
      'targetId': targetId,
      'cohortId': '',
      'strategy': 'all',
      'requiredCount': 1,
      'effect': 'block',
      'startOn': '',
      'endOn': '',
      'replacesPolicyId': '',
      'conditions': [
        {'type': 'lesson', 'id': sourceId, 'minScore': 100}
      ],
    };
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => _PrerequisiteEditor(
            courseId: widget.courseId,
            courseTitle: widget.courseTitle,
            lessons: _lessons,
            units: _units,
            seed: proposed,
            newId: _randomId,
            send: _call)));
    if (changed == true && mounted) await _load(reset: true);
  }

  Future<void> _restoreSnapshot(Map<String, dynamic> row, int revision) async {
    try {
      final response = await _call('restoreDraft', {
        'policyId': row['policyId'],
        'sourceRevision': revision,
        'newPolicyId': _randomId()
      });
      if (!mounted) return;
      _notice(
          'استُعيدت النسخة ${response['revision']} كمسودة منفصلة؛ تتطلب موافقة جديدة');
      await _load(reset: true);
    } catch (e) {
      _notice('تعذرت استعادة النسخة: ${describeError(e)}');
    }
  }

  Future<void> _history(Map<String, dynamic> row) async {
    try {
      final data = await _call('history', {'policyId': row['policyId']});
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('سجل المراجعة غير القابل للكتابة من العميل'),
                  content: SizedBox(
                      width: 550,
                      height: 390,
                      child: ListView(children: [
                        for (final e in _rows(data['items']))
                          ListTile(
                              leading: const Icon(Icons.history_outlined),
                              title: Text(
                                  'النسخة ${e['revision']} — ${e['action']}'),
                              subtitle: Text(
                                  'المنفذ: ${e['actorUid']}\nSHA-256: ${e['digest']}'),
                              trailing: e['hasSnapshot'] == true
                                  ? TextButton(
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _restoreSnapshot(row,
                                            (e['revision'] as num).toInt());
                                      },
                                      child: const Text('استعادة كمسودة'))
                                  : null),
                        if (data['nextBeforeRevision'] != null)
                          Text(
                              'توجد مراجعات سابقة. رقم المتابعة: ${data['nextBeforeRevision']}'),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      _notice('تعذر قراءة سجل السياسة: ${describeError(e)}');
    }
  }

  Future<void> _impact(Map<String, dynamic> row) async {
    try {
      final response = await _call('impact',
          {'targetType': row['targetType'], 'targetId': row['targetId']});
      if (!mounted) return;
      final affected = _rows(response['affected']);
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('معاينة تأثير التعديل — دون نشر'),
                  content: SizedBox(
                      width: 550,
                      height: 340,
                      child: ListView(children: [
                        const Text(
                            'يُظهر العناصر التابعة لهذه القاعدة، وليس عدد الطلاب المتأثرين.'),
                        for (final a in affected)
                          ListTile(
                              leading: const Icon(Icons.account_tree_outlined),
                              title: Text(
                                  '${_types[a['targetType']]}: ${_title('${a['targetType']}', '${a['targetId']}')}'),
                              subtitle: Text('السياسة: ${a['policyId']}')),
                        if (affected.isEmpty)
                          const ListTile(
                              title: HorizonInlineEmpty(
                                  'لا توجد علاقات لاحقة معتمدة')),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      _notice('تعذرت معاينة الأثر: ${describeError(e)}');
    }
  }

  Future<void> _simulate(Map<String, dynamic> row) async {
    final conditions = _rows(row['conditions']);
    final facts = List<bool>.filled(conditions.length, false);
    await showSettledDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                    title: const Text('محاكي المتطلبات — غير ملزم'),
                    content: SizedBox(
                        width: 580,
                        height: 390,
                        child: ListView(children: [
                          const Text(
                              'اختر نتائج افتراضية؛ لا تنشئ هذه الأداة أي إثبات نجاح أو إعفاء.'),
                          for (var i = 0; i < conditions.length; i++)
                            CheckboxListTile(
                                title: Text(
                                    '${_types[conditions[i]['type']]}: ${_title('${conditions[i]['type']}', '${conditions[i]['id']}')}'),
                                subtitle:
                                    Text('الحد: ${conditions[i]['minScore']}٪'),
                                value: facts[i],
                                onChanged: (v) =>
                                    update(() => facts[i] = v ?? false)),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق')),
                      FilledButton(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            final fields = Map<String, dynamic>.from(row)
                              ..removeWhere((k, v) => !const {
                                    'title',
                                    'description',
                                    'targetType',
                                    'targetId',
                                    'cohortId',
                                    'strategy',
                                    'requiredCount',
                                    'effect',
                                    'startOn',
                                    'endOn',
                                    'conditions',
                                    'replacesPolicyId'
                                  }.contains(k));
                            try {
                              final response = await _call('simulate',
                                  {'profile': fields, 'results': facts});
                              final result = Map<String, dynamic>.from(
                                  response['result'] as Map);
                              _notice(result['allowed'] == true
                                  ? 'المحاكاة: متاح'
                                  : 'المحاكاة: مقفل');
                            } catch (e) {
                              _notice('المحاكاة فشلت: ${describeError(e)}');
                            }
                          },
                          child: const Text('حساب محاكاة')),
                    ])));
  }

  Future<void> _exemptions(Map<String, dynamic> row) async {
    try {
      final reply = await _call('exemptionList', {'policyId': row['policyId']});
      if (!mounted) return;
      final entries = _rows(reply['items']);
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text('استثناءات: ${row['title']}'),
                  content: SizedBox(
                      width: 590,
                      height: 400,
                      child: ListView(children: [
                        const Text(
                            'لا يُمنح أي إعفاء تلقائيًا؛ يتطلب طلبًا وقرارًا من مُراجع مستقل.'),
                        for (final entry in entries)
                          ListTile(
                            title: Text('الطالب ${entry['studentUid']}'),
                            subtitle: Text(
                                'الشعبة: ${entry['cohortId']} • ${entry['status']}\n'
                                'السبب: ${entry['reason']}\nالصلاحية: ${entry['expiresOn']}'),
                            trailing: entry['status'] == 'submitted' &&
                                    _role == 'admin'
                                ? PopupMenuButton<String>(
                                    onSelected: (d) =>
                                        _decideExemption(row, entry, d),
                                    itemBuilder: (_) => const [
                                          PopupMenuItem(
                                              value: 'approved',
                                              child: Text('اعتماد')),
                                          PopupMenuItem(
                                              value: 'rejected',
                                              child: Text('رفض'))
                                        ])
                                : entry['status'] == 'approved' &&
                                        _role == 'admin'
                                    ? TextButton(
                                        onPressed: () => _decideExemption(
                                            row, entry, 'revoked'),
                                        child: const Text('إلغاء الإعفاء'))
                                    : null,
                          ),
                        if (entries.isEmpty)
                          const Text('لم تُسجل استثناءات لهذه السياسة.'),
                      ])),
                  actions: [
                    OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _requestExemption(row);
                        },
                        child: const Text('طلب إعفاء جديد')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق')),
                  ]));
    } catch (e) {
      _notice('تعذر تحميل الاستثناءات: ${describeError(e)}');
    }
  }

  Future<void> _requestExemption(Map<String, dynamic> row) async {
    final uid = TextEditingController(),
        cohort = TextEditingController(text: '${row['cohortId'] ?? ''}'),
        reason = TextEditingController(),
        expires = TextEditingController();
    try {
      final input = await showSettledDialog<Map<String, String>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [uid, cohort, reason, expires],
              child: AlertDialog(
                  title: const Text('طلب إعفاء قابل للمراجعة'),
                  content: SizedBox(
                      width: 540,
                      child: ListView(shrinkWrap: true, children: [
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: uid,
                            decoration: const InputDecoration(
                                labelText: 'معرف الطالب المؤسسي')),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: cohort,
                            decoration: const InputDecoration(
                                labelText: 'معرف الشعبة')),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.long)
                            ],
                            controller: reason,
                            maxLines: 3,
                            decoration: const InputDecoration(
                                labelText: 'سبب الإعفاء (12 حرفًا على الأقل)')),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            controller: expires,
                            decoration: const InputDecoration(
                                labelText:
                                    'تاريخ انتهاء الإعفاء YYYY-MM-DD (اختياري)')),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, {
                              'studentUid': uid.text.trim(),
                              'cohortId': cohort.text.trim(),
                              'reason': reason.text.trim(),
                              'expiresOn': expires.text.trim()
                            }),
                        child: const Text('إرسال للمراجعة'))
                  ])));
      if (input == null) return;
      final current =
          await _call('exemptionList', {'policyId': row['policyId']});
      final previous = _rows(current['items']).where((e) =>
          e['studentUid'] == input['studentUid'] &&
          e['cohortId'] == input['cohortId']);
      await _call('exemptionRequest', {
        'policyId': row['policyId'],
        'expectedRevision': previous.isEmpty ? 0 : previous.first['revision'],
        ...input
      });
      _notice('أُرسل طلب الإعفاء إلى المسؤول لاعتماده');
    } catch (e) {
      _notice('رفض الخادم طلب الإعفاء: ${describeError(e)}');
    } finally {
      uid.dispose();
      cohort.dispose();
      reason.dispose();
      expires.dispose();
    }
  }

  Future<void> _decideExemption(Map<String, dynamic> policy,
      Map<String, dynamic> entry, String decision) async {
    try {
      String? r;
      if (decision != 'approved') {
        r = await _reason('سبب قرار الاستثناء');
        if (r == null || r.length < 8) return;
      }
      await _call(
          decision == 'revoked' ? 'exemptionRevoke' : 'exemptionDecide', {
        'policyId': policy['policyId'],
        'studentUid': entry['studentUid'],
        'cohortId': entry['cohortId'],
        'expectedRevision': entry['revision'],
        if (decision != 'revoked') 'decision': decision,
        if (r != null) 'reason': r
      });
      _notice('حُفظ قرار الاستثناء بإيصال تدقيق');
    } catch (e) {
      _notice('تعذر اعتماد الإعفاء: ${describeError(e)}');
    }
  }

  Future<void> _importLegacy() async {
    if (_busy || widget.legacyLinks.isEmpty) return;
    final grouped = <String, Set<String>>{};
    for (final edge in widget.legacyLinks) {
      final from = edge['beforeId'], to = edge['afterId'];
      if (from is! String || to is! String || from == to) continue;
      grouped.putIfAbsent(to, () => {}).add(from);
    }
    if (grouped.isEmpty) {
      _notice('لا توجد روابط درس إلى درس صالحة للترحيل');
      return;
    }
    final valid = grouped.entries.where((e) => e.value.length <= 16).toList();
    final approved = await showSettledDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('معاينة ترحيل الروابط المحلية'),
                content: SizedBox(
                    width: 600,
                    height: 400,
                    child: ListView(children: [
                      const Text(
                          'ستُنشأ سياسات سحابية كمسودات فقط، دون نشر أو حذف أي رابط محلي. '
                          'يُفحص كل مصدر ودرس على الخادم، لذلك قد ترفض عملية الاستيراد بعض الروابط.'),
                      for (final entry in valid)
                        ListTile(
                            title:
                                Text('الدرس: ${_title('lesson', entry.key)}'),
                            subtitle: Text(
                                'يحتاج ${entry.value.length} متطلب/متطلبات: '
                                '${entry.value.map((v) => _title('lesson', v)).join('، ')}')),
                      if (valid.length != grouped.length)
                        Text(
                            'تم استبعاد ${grouped.length - valid.length} مجموعة تتجاوز 16 شرطًا.'),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إنشاء مسودات للمراجعة'))
                ]));
    if (approved != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var success = 0;
    final failures = <String>[];
    final candidates = <Map<String, dynamic>>[];
    for (final entry in valid) {
      final already = _items.any((p) =>
          p['targetType'] == 'lesson' &&
          p['targetId'] == entry.key &&
          p['cohortId'] == '');
      if (already) {
        failures.add('${entry.key}: توجد سياسة مماثلة؛ راجعها يدويًا');
        continue;
      }
      candidates.add({
        'policyId': _randomId(),
        'profile': {
          'title': 'متطلبات ${_title('lesson', entry.key)}',
          'description': 'مسودة مستوردة من الروابط المحلية بعد معاينة المستخدم',
          'targetType': 'lesson',
          'targetId': entry.key,
          'cohortId': '',
          'strategy': 'all',
          'requiredCount': entry.value.length,
          'effect': 'block',
          'startOn': '',
          'endOn': '',
          'replacesPolicyId': '',
          'conditions': [
            for (final id in entry.value)
              {'type': 'lesson', 'id': id, 'minScore': 100}
          ]
        }
      });
    }
    // Each group is atomic on the server. Groups are independent, never silent.
    for (var i = 0; i < candidates.length; i += 8) {
      final batch = candidates.skip(i).take(8).toList();
      try {
        await _call('batchPreview', {'items': batch});
        final reply = await _call('batchCreateDrafts', {'items': batch});
        success += (reply['created'] as num).toInt();
      } catch (e) {
        failures.add('الدفعة ${i ~/ 8 + 1}: ${describeError(e)}');
      }
    }
    if (mounted) {
      setState(() => _busy = false);
      await _load(reset: true);
      _notice(
          'أُنشئت $success مسودة من ${valid.length} مجموعة؛ الفشل ${failures.length}');
      if (failures.isNotEmpty && mounted) {
        await showSettledDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('روابط تحتاج معالجة'),
                    content: SizedBox(
                        width: 500,
                        height: 300,
                        child: ListView(children: [
                          for (final error in failures)
                            ListTile(title: Text(error))
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق'))
                    ]));
      }
    }
  }

  Future<void> _copyJson() async {
    final text = const JsonEncoder.withIndent('  ').convert({
      'schema': 'smart_horizons_prerequisite_export_v1',
      'courseId': widget.courseId,
      'partial': _hasMore,
      'policies': _items,
    });
    await Clipboard.setData(ClipboardData(text: text));
    _notice(_hasMore
        ? 'نُسخت الصفحة المحملة فقط؛ توجد سياسات أخرى'
        : 'نُسخت السياسات المحملة بصيغة JSON');
  }

  Future<void> _importJson() async {
    if (_busy) return;
    final clipboard = await Clipboard.getData('text/plain');
    final controller = TextEditingController(text: clipboard?.text ?? '');
    try {
      if (!mounted) return;
      final raw = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('استيراد السياسات بصيغة JSON'),
                  content: SizedBox(
                      width: 650,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'يُقسم الاستيراد إلى دفعات ذرية (حتى 8 سياسات للدفعة). '
                            'قد تنجح دفعة وتُرفض أخرى؛ سيُعرض العدد بوضوح. تُنشأ مسودات فقط.'),
                        const SizedBox(height: 12),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.bulk)
                            ],
                            controller: controller,
                            maxLines: 12,
                            decoration: const InputDecoration(
                                labelText: 'محتوى JSON',
                                border: OutlineInputBorder())),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, controller.text),
                        child: const Text('فحص الملف على الخادم'))
                  ])));
      if (raw == null) return;
      if (raw.length > 120000) {
        throw StateError('ملف ضخم؛ الحد الأقصى 120 ألف حرف');
      }
      final value = jsonDecode(raw);
      if (value is! Map) throw FormatException('صيغة الملف غير صحيحة');
      final map = Map<String, dynamic>.from(value);
      if (map['schema'] != 'smart_horizons_prerequisite_export_v1' ||
          map['courseId'] != widget.courseId ||
          map['partial'] == true) {
        throw FormatException('ملف غير مطابق للدورة أو تصدير جزئي');
      }
      final policies = map['policies'];
      if (policies is! List || policies.isEmpty || policies.length > 80) {
        throw FormatException('يجب أن يحتوي الملف على 1 إلى 80 سياسة');
      }
      const allowed = {
        'title',
        'description',
        'targetType',
        'targetId',
        'cohortId',
        'strategy',
        'requiredCount',
        'effect',
        'startOn',
        'endOn',
        'conditions',
        'replacesPolicyId'
      };
      final batch = <Map<String, dynamic>>[];
      for (final record in policies) {
        if (record is! Map) throw FormatException('بيانات سياسة غير صالحة');
        final profile = Map<String, dynamic>.from(record)
          ..removeWhere((key, value) => !allowed.contains(key));
        // Imported source IDs do not become authoritative or bypass approval.
        profile['replacesPolicyId'] = '';
        batch.add({'policyId': _randomId(), 'profile': profile});
      }
      final chunks = <List<Map<String, dynamic>>>[];
      for (var i = 0; i < batch.length; i += 8) {
        chunks.add(batch.skip(i).take(8).toList());
      }
      setState(() => _busy = true);
      for (final group in chunks) {
        final bytes = jsonEncode({'items': group}).length;
        if (bytes > 12500) {
          throw StateError('تجاوزت دفعة حد الطلب؛ اختصر الأوصاف أو الشروط');
        }
        await _call('batchPreview', {'items': group});
      }
      if (!mounted) return;
      setState(() => _busy = false);
      final proceed = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('مراجعة الاستيراد الجماعي'),
                  content: Text(
                      'اجتازت ${batch.length} سياسة التحقق الأولي ضمن ${chunks.length} دفعات. '
                      'يعيد الخادم التحقق قبل الكتابة. كل دفعة ذرية مستقلة، '
                      'وقد تنجح بعض الدفعات وتفشل أخرى. كل السياسات الجديدة مسودات.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('إنشاء المسودات'))
                  ]));
      if (proceed != true) return;
      setState(() => _busy = true);
      var success = 0;
      final failed = <String>[];
      for (var i = 0; i < chunks.length; i++) {
        try {
          final reply = await _call('batchCreateDrafts', {'items': chunks[i]});
          success += (reply['created'] as num).toInt();
        } catch (e) {
          failed.add('الدفعة ${i + 1}: ${describeError(e)}');
        }
      }
      if (mounted) {
        setState(() => _busy = false);
        await _load(reset: true);
        _notice(
            'نجح $success من ${batch.length}، وتعذّر إنشاء ${batch.length - success}');
        if (failed.isNotEmpty && mounted) {
          await showSettledDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                      title: const Text('تفاصيل الدفعات غير المنفذة'),
                      content: SizedBox(
                          width: 500,
                          height: 240,
                          child: ListView(children: [
                            for (final e in failed) ListTile(title: Text(e))
                          ])),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إغلاق'))
                      ]));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'رفض الاستيراد: ${describeError(e)}');
      }
    } finally {
      controller.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importXlsx() async {
    if (_busy) return;
    try {
      final selected = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['xlsx'],
          withData: true);
      if (selected == null || selected.files.isEmpty) return;
      final file = selected.files.single;
      if (file.bytes == null || file.bytes!.lengthInBytes > 90000) {
        throw StateError('يجب اختيار ملف XLSX صالح لا يتجاوز 90 كيلوبايت');
      }
      final encoded = base64Encode(file.bytes!);
      setState(() => _busy = true);
      final preview = await _call('xlsxPreview', {'xlsxBase64': encoded});
      if (!mounted) return;
      setState(() => _busy = false);
      final items = _rows(preview['items']);
      final confirmation = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('مراجعة استيراد Excel'),
                  content: SizedBox(
                      width: 550,
                      height: 350,
                      child: ListView(children: [
                        const Text(
                            'يتحقق الخادم من تنسيق الملف والمراجع والصلاحيات. '
                            'لن تُنشَر السياسات مباشرة؛ ستُنشأ مسودات تستلزم اعتمادًا مستقلاً.'),
                        for (final item in items)
                          ListTile(
                              title: Text('${item['title']}'),
                              subtitle: Text(
                                  '${item['targetType']} — ${item['targetId']}')),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('إنشاء المسودات المعاينة'))
                  ]));
      if (confirmation != true) return;
      setState(() => _busy = true);
      final result = await _call('xlsxCreateDrafts', {'xlsxBase64': encoded});
      _notice('تم إنشاء ${result['created']} مسودات بعد فحص خادمي، دون نشرها');
      if (mounted) {
        setState(() => _busy = false);
        await _load(reset: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'فشل استيراد Excel: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadImportTemplate() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final response = await _call('xlsxTemplate');
      await _downloadPrerequisiteXlsx(
          response, 'prerequisite_import_template.xlsx');
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'فشل إنشاء قالب الاستيراد: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recognitionEditor() async {
    if (_busy || _role != 'admin') return;
    final student = TextEditingController(),
        cohort = TextEditingController(),
        credential = TextEditingController(),
        issuer = TextEditingController(),
        reference = TextEditingController(),
        hash = TextEditingController(),
        expires = TextEditingController(),
        why = TextEditingController();
    var type = 'certificate', decision = 'recognitionRequest', problem = '';
    var working = false;
    try {
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(
              builder: (ctx, update) => AlertDialog(
                    title: const Text('الاعتراف بالشهادات والمعادلات'),
                    content: SizedBox(
                        width: 610,
                        height: 520,
                        child: ListView(children: [
                          const Text(
                              'الاعتراف يمنح استيفاء شرط محدد فقط. لا ينشئ شهادة رسمية أو درجة امتحان. '
                              'تتطلب الموافقة مسؤولًا آخر غير مقدم الطلب، وتُوثق بصمة دليل SHA-256.'),
                          AcademyDropdownFormField<String>(
                              isExpanded: true,
                              initialValue: type,
                              items: const [
                                DropdownMenuItem(
                                    value: 'certificate', child: Text('شهادة')),
                                DropdownMenuItem(
                                    value: 'equivalency', child: Text('معادلة'))
                              ],
                              onChanged: working
                                  ? null
                                  : (v) => update(() => type = v ?? type)),
                          AcademyDropdownFormField<String>(
                              isExpanded: true,
                              initialValue: decision,
                              items: const [
                                DropdownMenuItem(
                                    value: 'recognitionRequest',
                                    child: Text('تقديم طلب اعتراف')),
                                DropdownMenuItem(
                                    value: 'recognitionReview:approve',
                                    child: Text('اعتماد طلب معروض')),
                                DropdownMenuItem(
                                    value: 'recognitionReview:reject',
                                    child: Text('رفض طلب معروض')),
                                DropdownMenuItem(
                                    value: 'recognitionRevoke',
                                    child: Text('إلغاء اعتراف معتمد')),
                                DropdownMenuItem(
                                    value: 'recognitionStatus',
                                    child: Text('التحقق من حالة اعتراف')),
                              ],
                              onChanged: working
                                  ? null
                                  : (v) =>
                                      update(() => decision = v ?? decision)),
                          for (final pair in <(TextEditingController, String)>[
                            (student, 'معرّف الطالب'),
                            (cohort, 'معرّف الشعبة'),
                            (credential, 'رمز الشهادة أو المعادلة'),
                            if (decision == 'recognitionRequest') ...[
                              (issuer, 'الجهة المُصدرة'),
                              (reference, 'مرجع الشهادة'),
                              (hash, 'بصمة SHA-256 لدليل التحقق'),
                              (expires, 'تاريخ الانتهاء YYYY-MM-DD (اختياري)')
                            ],
                            if (decision.startsWith('recognitionReview') ||
                                decision == 'recognitionRevoke')
                              (why, 'سبب القرار (10 أحرف على الأقل)'),
                          ])
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 5),
                                child: TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: pair.$1,
                                    decoration:
                                        InputDecoration(labelText: pair.$2))),
                          if (problem.isNotEmpty)
                            Text(problem,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error)),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: working ? null : () => Navigator.pop(ctx),
                          child: const Text('إغلاق')),
                      FilledButton(
                          onPressed: working
                              ? null
                              : () async {
                                  update(() => working = true);
                                  try {
                                    final base = <String, dynamic>{
                                      'studentUid': student.text.trim(),
                                      'cohortId': cohort.text.trim(),
                                      'credentialType': type,
                                      'credentialId': credential.text.trim()
                                    };
                                    final status =
                                        await _call('recognitionStatus', base);
                                    final current = status['item'];
                                    final rev = current is Map
                                        ? (current['revision'] as num).toInt()
                                        : 0;
                                    final cmd = decision.split(':').first;
                                    final result = await _call(cmd, {
                                      ...base,
                                      if (cmd != 'recognitionStatus')
                                        'expectedRevision': rev,
                                      if (cmd == 'recognitionRequest') ...{
                                        'issuer': issuer.text.trim(),
                                        'reference': reference.text.trim(),
                                        'evidenceSha256':
                                            hash.text.trim().toLowerCase(),
                                        'expiresOn': expires.text.trim()
                                      },
                                      if (cmd == 'recognitionReview')
                                        'decision': decision.split(':').last,
                                      if (cmd == 'recognitionReview' ||
                                          cmd == 'recognitionRevoke')
                                        'reason': why.text.trim(),
                                    });
                                    update(() => problem =
                                        'الحالة: ${result['item']?['status'] ?? result['status']}. '
                                            'تُراجع الصلاحيات على الخادم.');
                                  } catch (e) {
                                    update(() => problem =
                                        'تعذر الإجراء: ${describeError(e)}');
                                  }
                                  update(() => working = false);
                                },
                          child: const Text('تنفيذ آمن'))
                    ],
                  )));
    } finally {
      for (final c in [
        student,
        cohort,
        credential,
        issuer,
        reference,
        hash,
        expires,
        why
      ]) {
        c.dispose();
      }
    }
  }

  Future<void> _bulkRetire() async {
    if (_busy || _role != 'admin' || _batchSelection.isEmpty) return;
    final target = _items
        .where((r) => _batchSelection.contains('${r['policyId']}'))
        .toList();
    if (target.length > 8) {
      _notice('يمكن إيقاف 8 سياسات كحد أقصى لكل دفعة');
      return;
    }
    final why = await _reason('إيقاف ${target.length} سياسات منشورة معًا');
    if (why == null || why.length < 8) return;
    if (!mounted) return;
    final accepted = await showSettledDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد إيقاف جماعي'),
                content: Text(
                    'سيُوقف الخادم ${target.length} سياسات في معاملة واحدة، أو يرفض الدفعة '
                    'كلها عند تغير أي مراجعة أو غياب الصلاحية. قد يُفتح محتوى كان مقفلًا.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد الإيقاف'))
                ]));
    if (accepted != true) return;
    setState(() => _busy = true);
    try {
      final reply = await _call('batchRetire', {
        'reason': why,
        'items': [
          for (final r in target)
            {'policyId': r['policyId'], 'expectedRevision': r['revision']}
        ]
      });
      _batchSelection.clear();
      _notice('أوقف الخادم ${reply['retired']} سياسات بإيصالات تدقيق منفصلة');
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذّر الإيقاف الجماعي: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load(reset: true);
  }

  Future<void> _downloadPrerequisiteXlsx(
      Map<String, dynamic> data, String filename) async {
    final encoded = data['xlsxBase64'];
    if (encoded is! String || encoded.isEmpty) {
      throw StateError('لا توجد بيانات Excel معتمدة للتصدير');
    }
    final bytes = Uint8List.fromList(base64Decode(encoded));
    if (bytes.lengthInBytes > 1000000) {
      throw StateError('حجم التقرير يتجاوز الحد المسموح');
    }
    final path = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ تقرير المتطلبات السابقة',
        fileName: filename,
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        bytes: bytes);
    if (path != null) _notice('تم إرسال تقرير Excel للحفظ');
  }

  Future<void> _compareCohorts(Map<String, dynamic> policy) async {
    final controller = TextEditingController();
    try {
      final raw = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('مقارنة استيفاء المتطلبات بين الشعب'),
                  content: SizedBox(
                      width: 520,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'أدخل معرفات شعبتين إلى ثماني شعب مفصولة بفاصلة. '
                            'تعرض المقارنة النتائج المكتملة والمحمية فقط، ولا تجمع درجات الطلاب.'),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.long)
                            ],
                            controller: controller,
                            maxLines: 2,
                            decoration: const InputDecoration(
                                labelText: 'معرفات الشعب',
                                hintText: 'cohort_1, cohort_2')),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(ctx, controller.text.trim()),
                        child: const Text('مقارنة'))
                  ])));
      if (raw == null) return;
      final ids = raw
          .split(RegExp(r'[,،\n]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (ids.length < 2 ||
          ids.length > 8 ||
          ids.toSet().length != ids.length) {
        _notice('أدخل 2 إلى 8 معرفات مختلفة للشعب');
        return;
      }
      var working = false;
      String? failure;
      Map<String, dynamic>? comparison;
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(
              builder: (ctx, update) => AlertDialog(
                      title: const Text('مقارنة شُعب المتطلب المعتمد'),
                      content: SizedBox(
                          width: 620,
                          height: 400,
                          child: ListView(children: [
                            const Text(
                                'هذه تقارير تاريخية مجمعة، ولا تحدد أهلية دخول درس لحظة فتحه.'),
                            if (working) const LinearProgressIndicator(),
                            if (failure != null)
                              Text(failure!,
                                  style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error)),
                            for (final row in _rows(comparison?['items']))
                              Card(
                                  child: ListTile(
                                title: Text('الشعبة ${row['cohortId']}'),
                                subtitle: row['publishable'] == true
                                    ? Text(
                                        'المقبولون: ${row['eligible']} • المستوفون: ${row['satisfied']} • '
                                        'المقفلون: ${row['blocked']} • الاستيفاء: ${row['satisfiedRate']}٪')
                                    : Text(
                                        'النتيجة محجوبة أو غير مكتملة (${row['status']})'),
                              )),
                            if (comparison != null &&
                                comparison!['complete'] != true)
                              const Text(
                                  'لا يمكن التصدير حتى تُكمل جميع الشعب مسحًا جديدًا غير منتهي الصلاحية، '
                                  'وبحد أدنى خمسة طلاب مؤهلين لكل شعبة.'),
                          ])),
                      actions: [
                        TextButton(
                            onPressed:
                                working ? null : () => Navigator.pop(ctx),
                            child: const Text('إغلاق')),
                        OutlinedButton(
                            onPressed: working
                                ? null
                                : () async {
                                    update(() => working = true);
                                    try {
                                      comparison = await _call(
                                          'cohortCompare', {
                                        'policyId': policy['policyId'],
                                        'cohortIds': ids
                                      });
                                      failure = null;
                                    } catch (e) {
                                      failure = describeError(e);
                                    }
                                    if (ctx.mounted) {
                                      update(() => working = false);
                                    }
                                  },
                            child: const Text('قراءة المقارنة')),
                        FilledButton(
                            onPressed: working ||
                                    comparison?['complete'] != true
                                ? null
                                : () async {
                                    update(() => working = true);
                                    try {
                                      final file = await _call(
                                          'cohortCompareExport', {
                                        'policyId': policy['policyId'],
                                        'cohortIds': ids
                                      });
                                      await _downloadPrerequisiteXlsx(
                                          file, 'prerequisite_compare.xlsx');
                                      failure = null;
                                    } catch (e) {
                                      failure = describeError(e);
                                    }
                                    if (ctx.mounted) {
                                      update(() => working = false);
                                    }
                                  },
                            child: const Text('حفظ Excel')),
                      ])));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _cohortReport(Map<String, dynamic> policy) async {
    final cohort = TextEditingController(text: '${policy['cohortId'] ?? ''}');
    try {
      final cohortId = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [cohort],
              child: AlertDialog(
                  title: const Text('تقرير استيفاء جميع طلاب الشعبة'),
                  content: TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: cohort,
                      decoration: const InputDecoration(
                          labelText: 'معرف الشعبة المعتمدة')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, cohort.text.trim()),
                        child: const Text('استعراض التقرير'))
                  ])));
      if (cohortId == null || cohortId.isEmpty) return;
      Map<String, dynamic>? report;
      String? reportError;
      bool working = false;
      Future<void> Function(
          void Function(void Function()) update, String action)? execute;
      if (!mounted) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
                execute = (u, action) async {
                  if (working) return;
                  u(() => working = true);
                  try {
                    if (action == 'cohortExport' ||
                        action == 'cohortExportXlsx') {
                      final response = await _call(action, {
                        'policyId': policy['policyId'],
                        'cohortId': cohortId
                      });
                      if (action == 'cohortExport') {
                        await Clipboard.setData(
                            ClipboardData(text: '${response['csv']}'));
                        _notice('نُسخ التقرير الكامل بصيغة CSV');
                      } else {
                        await _downloadPrerequisiteXlsx(
                            response, 'prerequisite_$cohortId.xlsx');
                      }
                    } else {
                      var response = await _call(action, {
                        'policyId': policy['policyId'],
                        'cohortId': cohortId,
                        if (action == 'cohortStart' ||
                            action == 'cohortAdvance' ||
                            action == 'cohortBackgroundSet')
                          'expectedRevision': report?['revision'] ?? 0,
                        if (action == 'cohortBackgroundSet')
                          'backgroundEnabled':
                              report?['backgroundEnabled'] != true
                      });
                      report =
                          Map<String, dynamic>.from(response['report'] as Map);
                      // Advance in small bounded steps; every step is a new server transaction.
                      if (action == 'cohortAdvance') {
                        for (var i = 0;
                            i < 19 && report?['status'] == 'scanning';
                            i++) {
                          response = await _call('cohortAdvance', {
                            'policyId': policy['policyId'],
                            'cohortId': cohortId,
                            'expectedRevision': report?['revision']
                          });
                          report = Map<String, dynamic>.from(
                              response['report'] as Map);
                        }
                      }
                    }
                    reportError = null;
                  } catch (e) {
                    reportError = describeError(e);
                  }
                  if (ctx.mounted) u(() => working = false);
                };
                return AlertDialog(
                    title: Text('تقرير المتطلب — $cohortId'),
                    content: SizedBox(
                        width: 620,
                        height: 340,
                        child: ListView(children: [
                          const Text(
                              'يُفحص كل طالب مسجل ومقبول مرة واحدة. لا تُنشر نسب جزئية، '
                              'ولا يُعد هذا التقرير قرار فتح مباشرًا لمحتوى الطالب.'),
                          if (working) const LinearProgressIndicator(),
                          if (reportError != null)
                            Text(reportError!,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error)),
                          if (report != null) ...[
                            ListTile(
                                title: Text('حالة المسح: ${report!['status']}'),
                                subtitle: Text(report!['expectedActiveCount'] ==
                                        null
                                    ? 'يُحجب عدد العضويات الصغيرة لحماية خصوصية الطلاب'
                                    : 'تم فحص ${report!['processed']} من ${report!['expectedActiveCount']} عضوية')),
                            if (report!['stale'] == true)
                              const Text(
                                  'البيانات تغيرت أو انتهت صلاحية التقرير: ابدأ مسحًا جديدًا'),
                            if (report!['backgroundEnabled'] == true)
                              const Text(
                                  'الاستكمال التلقائي مفعل؛ يعمل عند نشر وظيفة الجدولة على Firebase.'),
                            if (report!['backgroundError'] != null)
                              Text(
                                  'توقفت المعالجة التلقائية: ${report!['backgroundError']}'),
                            if (report!['privacySuppressed'] == true)
                              const Text(
                                  'حُجبت مؤشرات الشعبة الصغيرة لحماية الخصوصية.'),
                            if (report!['complete'] == true &&
                                report!['privacySuppressed'] != true) ...[
                              Text(
                                  'المستوفون: ${report!['satisfied']} • المقفلون: ${report!['blocked']}'),
                              Text(
                                  'الإعفاءات/خارج نافذة السريان: ${report!['waived']} • الإرشادي: ${report!['advisory']}'),
                              Text(
                                  'نسبة الاستيفاء: ${report!['satisfiedRate']}٪'),
                            ],
                          ],
                        ])),
                    actions: [
                      TextButton(
                          onPressed: working ? null : () => Navigator.pop(ctx),
                          child: const Text('إغلاق')),
                      TextButton(
                          onPressed: working
                              ? null
                              : () => execute!(update, 'cohortStatus'),
                          child: const Text('تحديث الحالة')),
                      OutlinedButton(
                          onPressed: working
                              ? null
                              : () => execute!(update, 'cohortStart'),
                          child: const Text('بدء مسح جديد')),
                      FilledButton(
                          onPressed: working || report?['status'] != 'scanning'
                              ? null
                              : () => execute!(update, 'cohortAdvance'),
                          child: const Text('متابعة 20 طالبًا')),
                      if (report?['status'] == 'scanning' &&
                          report?['stale'] != true)
                        OutlinedButton(
                            onPressed: working
                                ? null
                                : () => execute!(update, 'cohortBackgroundSet'),
                            child: Text(report?['backgroundEnabled'] == true
                                ? 'إيقاف المعالجة التلقائية'
                                : 'تفعيل المعالجة التلقائية')),
                      if (report?['complete'] == true &&
                          report?['privacySuppressed'] != true) ...[
                        TextButton(
                            onPressed: working
                                ? null
                                : () => execute!(update, 'cohortExport'),
                            child: const Text('نسخ CSV')),
                        FilledButton(
                            onPressed: working
                                ? null
                                : () => execute!(update, 'cohortExportXlsx'),
                            child: const Text('حفظ Excel')),
                      ],
                    ]);
              }));
    } finally {
      cohort.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _items
        .where((row) =>
            (_state == 'all' || row['status'] == _state) &&
            ('${row['title']} ${row['targetId']}'
                .toLowerCase()
                .contains(_query.toLowerCase())))
        .toList();
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('مركز المتطلبات السابقة'),
                actions: [
                  IconButton(
                      onPressed: _busy ? null : () => _load(reset: true),
                      tooltip: 'تحديث السياسات',
                      icon: const Icon(Icons.refresh))
                ]),
            body: Container(
                decoration: BoxDecoration(
                    gradient: AcademyProgramVisualIdentity.backgroundFor(
                        Theme.of(context))),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                          gradient: AcademyProgramVisualIdentity.navigationFor(
                              Theme.of(context)),
                          borderRadius:
                              AcademyDesignMetrics.scaled(context, 20)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('التحكم المؤسسي في المسارات والمتطلبات',
                                style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 19,
                                    color: Colors.white)),
                            const SizedBox(height: 7),
                            Text(widget.courseTitle,
                                style:
                                    const TextStyle(color: Color(0xFFDCEEFF))),
                            const SizedBox(height: 8),
                            const Text(
                                'شروط متعددة • مراجعة مستقلة • استثناءات • حماية عند فتح الدرس • سجل تدقيق',
                                style: TextStyle(color: Color(0xFFBCEFFE))),
                          ])),
                  const SizedBox(height: 12),
                  if (_error != null)
                    Card(
                        child: ListTile(
                            leading: const Icon(Icons.error_outline),
                            title: Text(_error!))),
                  if (_busy) const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Wrap(spacing: 7, runSpacing: 7, children: [
                    for (final tab in const [
                      'السياسات',
                      'الإنشاء والتحرير',
                      'المراجعة',
                      'الإعفاءات',
                      'المحاكاة والتأثير',
                      'السجل والتصدير',
                      'التحليل الجماعي',
                      'مخطط العلاقات'
                    ])
                      ChoiceChip(
                          label: Text(tab),
                          selected: _tab ==
                              const [
                                'السياسات',
                                'الإنشاء والتحرير',
                                'المراجعة',
                                'الإعفاءات',
                                'المحاكاة والتأثير',
                                'السجل والتصدير',
                                'التحليل الجماعي',
                                'مخطط العلاقات'
                              ].indexOf(tab),
                          onSelected: (_) => setState(() => _tab = const [
                                'السياسات',
                                'الإنشاء والتحرير',
                                'المراجعة',
                                'الإعفاءات',
                                'المحاكاة والتأثير',
                                'السجل والتصدير',
                                'التحليل الجماعي',
                                'مخطط العلاقات'
                              ].indexOf(tab))),
                  ]),
                  const SizedBox(height: 15),
                  if (_tab == 0 || _tab == 2) ...[
                    if (_tab == 0 && _role == 'admin') ...[
                      Text(
                          'المحدد للإيقاف الجماعي: ${_batchSelection.length} من 8'),
                      OutlinedButton.icon(
                          onPressed: _batchSelection.isEmpty || _busy
                              ? null
                              : _bulkRetire,
                          icon: const Icon(Icons.block),
                          label:
                              const Text('إيقاف المحدد بمعاملة خادمية ذرية')),
                    ],
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        onChanged: (s) => setState(() => _query = s),
                        decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            labelText: 'بحث في السياسات المحملة')),
                    const SizedBox(height: 9),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final state in {'all': 'الكل', ..._states}.entries)
                        ChoiceChip(
                            label: Text(state.value),
                            selected: _state == state.key,
                            onSelected: (_) =>
                                setState(() => _state = state.key)),
                    ]),
                    const SizedBox(height: 10),
                    for (final row in filtered
                        .where((r) => _tab != 2 || r['status'] == 'submitted'))
                      _policyCard(row),
                    if (filtered.isEmpty)
                      const ListTile(
                          title: HorizonInlineEmpty(
                              'لا توجد سياسات ضمن هذا العرض')),
                    if (_hasMore)
                      OutlinedButton.icon(
                          onPressed: _busy ? null : () => _load(),
                          icon: const Icon(Icons.more_horiz),
                          label: const Text('تحميل مزيد من السياسات')),
                  ],
                  if (_tab == 1) ...[
                    if (widget.legacyLinks.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: OutlinedButton.icon(
                              onPressed: _busy ? null : _importLegacy,
                              icon: const Icon(Icons.move_to_inbox_outlined),
                              label: Text(
                                  'معاينة وترحيل ${widget.legacyLinks.length} رابط محلي كمسودات'))),
                    FilledButton.icon(
                        onPressed: _busy ? null : () => _edit(),
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text('إنشاء سياسة جديدة')),
                    const SizedBox(height: 12),
                    const Text(
                        'يمكنك اختيار درس أو وحدة أو دورة كهدف، وإضافة حتى 16 شرطًا لكل قاعدة. '
                        'لتحديث سياسة منشورة، أنشئ نسخة بديلة تمر بدورة اعتماد مستقلة.'),
                    for (final r in _items.where((r) =>
                        r['status'] == 'draft' || r['status'] == 'rejected'))
                      _policyCard(r),
                  ],
                  if (_tab == 3) ...[
                    const Text(
                        'الإعفاءات لا تصبح سارية قبل موافقة مستقلة، ويمكن إلغاؤها.'),
                    for (final r
                        in _items.where((r) => r['status'] == 'published'))
                      ListTile(
                          leading: const Icon(Icons.verified_user_outlined),
                          title: Text('${r['title']}'),
                          subtitle: Text('${r['targetId']}'),
                          trailing: OutlinedButton(
                              onPressed: () => _exemptions(r),
                              child: const Text('إدارة الاستثناءات'))),
                  ],
                  if (_tab == 4) ...[
                    const Text(
                        'تأثير العناصر ومحاكاة الشروط دون تغيير بيانات الطلاب.'),
                    for (final r
                        in _items.where((r) => r['status'] == 'published'))
                      Card(
                          child: ListTile(
                              title: Text('${r['title']}'),
                              // Actions sit under the subtitle: a trailing
                              // flow takes the whole tile width.
                              subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('${r['targetId']}'),
                                    HorizonFlow(children: [
                                      TextButton(
                                          onPressed: () => _simulate(r),
                                          child: const Text('محاكاة')),
                                      TextButton(
                                          onPressed: () => _impact(r),
                                          child: const Text('الأثر')),
                                    ]),
                                  ]))),
                  ],
                  if (_tab == 5) ...[
                    OutlinedButton.icon(
                        onPressed: _busy ? null : _importJson,
                        icon: const Icon(Icons.file_upload_outlined),
                        label: const Text(
                            'استيراد JSON بعد فحص خادمي وإنشاء مسودات')),
                    OutlinedButton.icon(
                        onPressed: _busy ? null : _downloadImportTemplate,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('تنزيل قالب استيراد Excel')),
                    OutlinedButton.icon(
                        onPressed: _busy ? null : _importXlsx,
                        icon: const Icon(Icons.table_view_outlined),
                        label: const Text(
                            'استيراد سياسات XLSX ومسوداتها بعد معاينة')),
                    if (_role == 'admin')
                      OutlinedButton.icon(
                          onPressed: _busy ? null : _recognitionEditor,
                          icon: const Icon(Icons.workspace_premium_outlined),
                          label: const Text(
                              'إدارة الاعتراف بالشهادات والمعادلات')),
                    OutlinedButton.icon(
                        onPressed: _copyJson,
                        icon: const Icon(Icons.copy_all_outlined),
                        label: Text(_hasMore
                            ? 'نسخ JSON للصفحات المحملة فقط'
                            : 'نسخ JSON لكل السياسات المحملة')),
                    const SizedBox(height: 8),
                    for (final r in _items)
                      ListTile(
                          title: Text('${r['title']}'),
                          subtitle: Text(
                              '${_states[r['status']]} • مراجعة ${r['revision']}'),
                          trailing: IconButton(
                              tooltip: 'سجل التغييرات',
                              icon: const Icon(Icons.history),
                              onPressed: () => _history(r))),
                  ],
                  if (_tab == 6) ...[
                    const Text(
                        'تقارير جميع عضويات الشعبة المقبولة؛ يستكمل المسح على دفعات ويحجب النسب قبل اكتماله.'),
                    for (final row
                        in _items.where((r) => r['status'] == 'published'))
                      Card(
                          child: ListTile(
                              title: Text('${row['title']}'),
                              subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('الهدف: ${row['targetId']}'),
                                    HorizonFlow(spacing: 5, children: [
                                      OutlinedButton.icon(
                                          onPressed: _role == 'admin'
                                              ? () => _cohortReport(row)
                                              : null,
                                          icon: const Icon(
                                              Icons.analytics_outlined),
                                          label: const Text('تقرير الشعبة')),
                                      if (_role == 'admin' &&
                                          '${row['cohortId'] ?? ''}'.isEmpty)
                                        TextButton.icon(
                                            onPressed: () =>
                                                _compareCohorts(row),
                                            icon: const Icon(
                                                Icons.compare_arrows_outlined),
                                            label: const Text('مقارنة الشعب')),
                                    ]),
                                  ]))),
                  ],
                  if (_tab == 7) ...[
                    AcademyPrerequisiteGraph(
                        policies: _items,
                        nameFor: _title,
                        loadLayout: () => _call('graphLayoutGet'),
                        saveLayout: (points, revision) => _call(
                            'graphLayoutSave',
                            {'points': points, 'expectedRevision': revision}),
                        onDraftLink: _proposeLink),
                    const SizedBox(height: 12),
                    Text('مصمم روابط الدروس بالسحب والإفلات',
                        style: Theme.of(context).textTheme.titleMedium),
                    const Text('اسحب درس المتطلب السابق إلى خانة الدرس الهدف. '
                        'يفتح محرر مسودة، ولا يغيّر حق وصول الطلاب قبل الاعتماد.'),
                    const SizedBox(height: 10),
                    if (_lessons.isEmpty)
                      const Text(
                          'لم يُحمّل دليل الدروس؛ يمكن استخدام إنشاء السياسة يدويًا.'),
                    if (_lessons.isNotEmpty) ...[
                      const Text('اسحب من هنا — درس المتطلب السابق'),
                      SizedBox(
                          height: 82,
                          child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                for (final lesson in _lessons.take(80))
                                  Padding(
                                      padding: const EdgeInsets.all(5),
                                      child: LongPressDraggable<String>(
                                          data:
                                              '${lesson['id'] ?? lesson['lessonId'] ?? lesson['recordId']}',
                                          feedback: Material(
                                              elevation: 5,
                                              child: Chip(
                                                  label: Text(
                                                      '${lesson['title']}'))),
                                          child: Chip(
                                              label:
                                                  Text('${lesson['title']}')))),
                              ])),
                      const SizedBox(height: 8),
                      const Text(
                          'أفلت هنا — الدرس الذي يجب أن ينتظر استيفاء المتطلب'),
                      SizedBox(
                          height: 300,
                          child: ListView(children: [
                            for (final lesson in _lessons.take(80))
                              DragTarget<String>(
                                  onWillAcceptWithDetails: (details) =>
                                      details.data !=
                                      '${lesson['id'] ?? lesson['lessonId'] ?? lesson['recordId']}',
                                  onAcceptWithDetails: (details) => _proposeLink(
                                      details.data,
                                      '${lesson['id'] ?? lesson['lessonId'] ?? lesson['recordId']}'),
                                  builder: (ctx, candidates, rejected) => Card(
                                      color: candidates.isNotEmpty
                                          ? const Color(0xFFE4F7FC)
                                          : null,
                                      child: ListTile(
                                          leading:
                                              const Icon(Icons.link_outlined),
                                          title: Text('${lesson['title']}'),
                                          subtitle: const Text(
                                              'أفلت المتطلب هنا لإنشاء مسودة')))),
                          ])),
                      if (_lessons.length > 80)
                        const Text(
                            'يعرض المصمم أول 80 درسًا؛ استخدم إنشاء السياسة للمعرّفات الأخرى.'),
                    ],
                  ],
                  const SizedBox(height: 16),
                  Text(
                      'السياسات المؤسسية منفصلة عن الروابط المحلية القديمة في استوديو المناهج. '
                      'لا يترتب على المحاكاة أو التصدير أي تعديل في حق الطالب بالوصول.',
                      style: Theme.of(context).textTheme.bodySmall),
                ]))));
  }

  Widget _policyCard(Map<String, dynamic> row) {
    final status = '${row['status']}',
        type = '${row['targetType']}',
        target = '${row['targetId']}';
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (_tab == 0 && _role == 'admin' && status == 'published')
                  Checkbox(
                      value: _batchSelection.contains('${row['policyId']}'),
                      onChanged: (checked) => setState(() {
                            if (checked == true && _batchSelection.length < 8) {
                              _batchSelection.add('${row['policyId']}');
                            } else if (checked != true) {
                              _batchSelection.remove('${row['policyId']}');
                            }
                          })),
                Expanded(
                    child: Text('${row['title']}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16))),
                Chip(label: Text(_states[status] ?? status))
              ]),
              Text('${_types[type]}: ${_title(type, target)}'),
              Text(
                  'المعادلة: ${_strategies[row['strategy']]} • ${_effects[row['effect']]} • '
                  '${_rows(row['conditions']).length} شروط'),
              if ('${row['cohortId']}'.isNotEmpty)
                Text('الشعبة: ${row['cohortId']}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (status == 'draft' || status == 'rejected')
                  OutlinedButton(
                      onPressed: _busy ? null : () => _edit(row),
                      child: const Text('تعديل')),
                if (status == 'draft' || status == 'rejected')
                  FilledButton(
                      onPressed: _busy ? null : () => _act(row, 'submit'),
                      child: const Text('طلب اعتماد')),
                if (status == 'submitted' && _role == 'admin') ...[
                  FilledButton(
                      onPressed: _busy ? null : () => _act(row, 'approve'),
                      child: const Text('اعتماد')),
                  TextButton(
                      onPressed: _busy ? null : () => _act(row, 'reject'),
                      child: const Text('إرجاع')),
                ],
                if (status == 'published') ...[
                  OutlinedButton(
                      onPressed: () => _edit(row, true),
                      child: const Text('نسخة بديلة')),
                  TextButton(
                      onPressed: () => _exemptions(row),
                      child: const Text('الاستثناءات')),
                  if (_role == 'admin')
                    TextButton(
                        onPressed: _busy ? null : () => _act(row, 'retire'),
                        child: const Text('إيقاف')),
                ],
                TextButton(
                    onPressed: () => _history(row), child: const Text('السجل')),
                TextButton(
                    onPressed: () => _impact(row),
                    child: const Text('التأثير')),
              ]),
            ])));
  }
}

class _PrerequisiteEditor extends StatefulWidget {
  const _PrerequisiteEditor(
      {required this.courseId,
      required this.courseTitle,
      required this.lessons,
      required this.units,
      this.initial,
      this.seed,
      this.replacement = false,
      required this.newId,
      required this.send});
  final String courseId, courseTitle;
  final List<Map<String, dynamic>> lessons, units;
  final Map<String, dynamic>? initial;
  final Map<String, dynamic>? seed;
  final bool replacement;
  final String Function() newId;
  final Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)
      send;
  @override
  State<_PrerequisiteEditor> createState() => _PrerequisiteEditorState();
}

class _PrerequisiteEditorState extends State<_PrerequisiteEditor> {
  late final TextEditingController _title,
      _description,
      _target,
      _cohort,
      _start,
      _end,
      _count;
  late String _targetType, _strategy, _effect;
  late List<Map<String, dynamic>> _conditions;
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final item = widget.seed ?? widget.initial ?? {};
    _title = TextEditingController(text: '${item['title'] ?? ''}');
    _description = TextEditingController(text: '${item['description'] ?? ''}');
    _target = TextEditingController(text: '${item['targetId'] ?? ''}');
    _cohort = TextEditingController(text: '${item['cohortId'] ?? ''}');
    _start = TextEditingController(text: '${item['startOn'] ?? ''}');
    _end = TextEditingController(text: '${item['endOn'] ?? ''}');
    _count = TextEditingController(text: '${item['requiredCount'] ?? 1}');
    _targetType = '${item['targetType'] ?? 'lesson'}';
    _strategy = '${item['strategy'] ?? 'all'}';
    _effect = '${item['effect'] ?? 'block'}';
    _conditions = (item['conditions'] as List? ?? const [])
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    if (_conditions.isEmpty) {
      _conditions = [
        {'type': 'lesson', 'id': '', 'minScore': 100}
      ];
    }
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _target,
      _cohort,
      _start,
      _end,
      _count
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String _id(Map<String, dynamic> row) =>
      '${row['id'] ?? row['lessonId'] ?? row['recordId']}';
  Widget _field(TextEditingController ctrl, String label, {int maxLines = 1}) =>
      TextField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          controller: ctrl,
          maxLines: maxLines,
          decoration: InputDecoration(
              labelText: label, border: const OutlineInputBorder()));
  Widget _selector(String value, Map<String, String> choices,
          ValueChanged<String?> onChanged) =>
      AcademyDropdownFormField<String>(
          initialValue: value,
          isExpanded: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: [
            for (final e in choices.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value))
          ],
          onChanged: onChanged);
  Map<String, dynamic> _profile() => {
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'targetType': _targetType,
        'targetId': _target.text.trim(),
        'cohortId': _cohort.text.trim(),
        'strategy': _strategy,
        'requiredCount': _strategy == 'at_least'
            ? (int.tryParse(_count.text.trim()) ?? 0)
            : _strategy == 'all'
                ? _conditions.length
                : 1,
        'effect': _effect,
        'startOn': _start.text.trim(),
        'endOn': _end.text.trim(),
        'conditions': [
          for (final c in _conditions)
            {
              'type': c['type'],
              'id': c['id'],
              'minScore': int.tryParse('${c['minScore']}') ?? -1
            }
        ],
        'replacesPolicyId': widget.replacement
            ? widget.initial!['policyId']
            : widget.initial?['replacesPolicyId'] ?? '',
      };
  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final row = widget.replacement ? null : widget.initial;
      await widget.send('save', {
        'policyId': row?['policyId'] ?? widget.newId(),
        'expectedRevision': row?['revision'] ?? 0,
        'profile': _profile(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر حفظ مسودة السياسة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addCondition() async {
    if (_conditions.length >= 16) {
      setState(() => _error = 'الحد الأقصى 16 شرطًا');
      return;
    }
    setState(
        () => _conditions.add({'type': 'lesson', 'id': '', 'minScore': 100}));
  }

  Future<void> _editCondition(int index) async {
    final previous = _conditions[index];
    final id = TextEditingController(text: '${previous['id']}');
    final score = TextEditingController(text: '${previous['minScore']}');
    String type = '${previous['type']}';
    try {
      final result = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => StatefulBuilder(
              builder: (ctx, update) => AlertDialog(
                      title: const Text('إعداد شرط الاستيفاء'),
                      content: SizedBox(
                          width: 520,
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            AcademyDropdownFormField<String>(
                                initialValue: type,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                    labelText: 'مصدر الإثبات'),
                                items: [
                                  for (final e in _AcademyPrerequisitesState
                                      ._types.entries)
                                    DropdownMenuItem(
                                        value: e.key, child: Text(e.value))
                                ],
                                onChanged: (v) =>
                                    update(() => type = v ?? type)),
                            const SizedBox(height: 10),
                            if (type == 'lesson' && widget.lessons.isNotEmpty)
                              AcademyDropdownFormField<String>(
                                  initialValue: widget.lessons
                                          .any((x) => _id(x) == id.text)
                                      ? id.text
                                      : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      labelText: 'اختيار درس من دليل الدورة'),
                                  items: [
                                    for (final r in widget.lessons)
                                      DropdownMenuItem(
                                          value: _id(r),
                                          child: Text('${r['title']}'))
                                  ],
                                  onChanged: (v) =>
                                      update(() => id.text = v ?? id.text)),
                            if (type == 'unit' && widget.units.isNotEmpty)
                              AcademyDropdownFormField<String>(
                                  initialValue:
                                      widget.units.any((x) => _id(x) == id.text)
                                          ? id.text
                                          : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      labelText: 'اختيار الوحدة'),
                                  items: [
                                    for (final r in widget.units)
                                      DropdownMenuItem(
                                          value: _id(r),
                                          child: Text('${r['title']}'))
                                  ],
                                  onChanged: (v) =>
                                      update(() => id.text = v ?? id.text)),
                            _field(id, 'المعرّف المؤسسي للمصدر'),
                            if (type == 'quiz' || type == 'official_exam')
                              _field(score, 'الحد الأدنى للدرجة من 100'),
                          ])),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إلغاء')),
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, {
                                  'type': type,
                                  'id': id.text.trim(),
                                  'minScore': type == 'quiz' ||
                                          type == 'official_exam'
                                      ? int.tryParse(score.text.trim()) ?? -1
                                      : 100,
                                }),
                            child: const Text('اعتماد الشرط في المسودة'))
                      ])));
      if (result != null && mounted) {
        setState(() => _conditions[index] = result);
      }
    } finally {
      id.dispose();
      score.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: Text(widget.replacement
                  ? 'إنشاء نسخة بديلة للمراجعة'
                  : widget.initial == null
                      ? 'إنشاء سياسة متطلبات'
                      : 'تحرير مسودة')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text('جميع التغييرات تُحفظ مسودة؛ لا يصبح أي قفل جديد نافذًا '
                'قبل المراجعة المستقلة والتحقق الخادمي.'),
            const SizedBox(height: 14),
            _field(_title, 'اسم السياسة'),
            const SizedBox(height: 10),
            _field(_description, 'وصف السياسة', maxLines: 3),
            const SizedBox(height: 12),
            const Text('العنصر الذي ستُطبّق عليه الشروط'),
            _selector(
                _targetType,
                const {'lesson': 'درس', 'unit': 'وحدة', 'course': 'دورة'},
                (v) => setState(() {
                      _targetType = v ?? _targetType;
                      if (_targetType == 'course') {
                        _target.text = widget.courseId;
                      }
                    })),
            const SizedBox(height: 9),
            if (_targetType == 'lesson' && widget.lessons.isNotEmpty)
              AcademyDropdownFormField<String>(
                  initialValue:
                      widget.lessons.any((r) => _id(r) == _target.text)
                          ? _target.text
                          : null,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'اختر الدرس من الدورة'),
                  items: [
                    for (final r in widget.lessons)
                      DropdownMenuItem(
                          value: _id(r), child: Text('${r['title']}'))
                  ],
                  onChanged: (v) => setState(() => _target.text = v ?? '')),
            if (_targetType == 'unit' && widget.units.isNotEmpty)
              AcademyDropdownFormField<String>(
                  initialValue: widget.units.any((r) => _id(r) == _target.text)
                      ? _target.text
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'اختر الوحدة'),
                  items: [
                    for (final r in widget.units)
                      DropdownMenuItem(
                          value: _id(r), child: Text('${r['title']}'))
                  ],
                  onChanged: (v) => setState(() => _target.text = v ?? '')),
            const SizedBox(height: 9),
            _field(_target, 'معرّف العنصر المستهدف'),
            const SizedBox(height: 9),
            _field(_cohort, 'معرّف الشعبة (فارغ = جميع الشعب)'),
            const SizedBox(height: 13),
            const Text('طريقة تحقق الشروط'),
            _selector(
                _strategy,
                const {
                  'all': 'جميع الشروط',
                  'any': 'يكفي شرط واحد',
                  'at_least': 'عدد محدد من الشروط'
                },
                (v) => setState(() => _strategy = v ?? _strategy)),
            if (_strategy == 'at_least')
              _field(_count, 'العدد المطلوب من الشروط'),
            const SizedBox(height: 10),
            const Text('ما الذي يحدث عند عدم الاستيفاء؟'),
            _selector(
                _effect,
                const {
                  'block': 'قفل العنصر',
                  'hide': 'إخفاء العنصر',
                  'advisory': 'تنبيه فقط دون منع'
                },
                (v) => setState(() => _effect = v ?? _effect)),
            const SizedBox(height: 12),
            Row(children: [
              const Expanded(
                  child: Text('قائمة الشروط',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700))),
              IconButton(
                  onPressed: _addCondition,
                  icon: const Icon(Icons.add_circle_outline),
                  tooltip: 'إضافة شرط')
            ]),
            for (var i = 0; i < _conditions.length; i++)
              Card(
                  child: ListTile(
                      title: Text(
                          '${_AcademyPrerequisitesState._types[_conditions[i]['type']]} — ${_conditions[i]['id']}'),
                      subtitle:
                          Text('درجة الإتقان: ${_conditions[i]['minScore']}٪'),
                      onTap: () => _editCondition(i),
                      trailing: IconButton(
                          tooltip: 'حذف الشرط',
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: _conditions.length < 2
                              ? null
                              : () =>
                                  setState(() => _conditions.removeAt(i))))),
            const SizedBox(height: 12),
            const Text('نافذة سريان السياسة (اختياري)'),
            Row(children: [
              Expanded(child: _field(_start, 'تبدأ YYYY-MM-DD')),
              const SizedBox(width: 8),
              Expanded(child: _field(_end, 'تنتهي YYYY-MM-DD'))
            ]),
            const SizedBox(height: 12),
            if (_error != null)
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('حفظ المسودة وإرسالها لاحقًا للاعتماد')),
            if (_busy) const LinearProgressIndicator(),
          ])));
}
