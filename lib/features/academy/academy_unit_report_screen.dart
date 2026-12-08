import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/text_limits.dart';
import '../../core/export/safe_csv.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_unit_cohort_rate_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// V6.38: independent, audit-backed decision / formative / workload reports.
/// The displayed counts are EVIDENCE RECORDS, NOT enrolled learner percentages.
class AcademyUnitReportScreen extends StatefulWidget {
  const AcademyUnitReportScreen({super.key, required this.courseId});
  final String courseId;
  @override
  State<AcademyUnitReportScreen> createState() => _AcademyUnitReportState();
}

class _AcademyUnitReportState extends State<AcademyUnitReportScreen> {
  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
  final _cohort = TextEditingController(),
      _lesson = TextEditingController(),
      _from = TextEditingController(),
      _to = TextEditingController();
  final _items = <Map<String, dynamic>>[];
  String? _inst, _uid, _role, _unit, _cursor, _error;
  String _dataset = 'decisions', _status = 'all', _freshness = 'all';
  bool _busy = false, _hasMore = true, _exporting = false;
  int _exportScanned = 0;
  List<Map<String, dynamic>> _units = [];
  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _cohort.dispose();
    _lesson.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  bool get _isAdmin => _role == 'admin';
  bool get _isWorkload => _dataset == 'workload';
  void _reset() {
    _items.clear();
    _cursor = null;
    _hasMore = true;
    _error = null;
  }

  Future<void> _init() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول');
      }
      final claims = (await user.getIdTokenResult()).claims;
      final role = claims?['role'];
      if (!const {'admin', 'teacher'}.contains(role) ||
          claims?['institutionId'] is! String) {
        throw StateError('التقارير مخصصة للكادر المخوّل');
      }
      final inst = claims!['institutionId'] as String;
      final doc = await FirebaseFirestore.instance
          .collection('institutions')
          .doc(inst)
          .collection('academy_catalog')
          .doc(widget.courseId)
          .get(const GetOptions(source: Source.server));
      final outline = doc.data()?['outline'];
      if (outline is! List) throw StateError('لم تُحمّل خطة الدورة');
      if (!mounted) return;
      setState(() {
        _inst = inst;
        _uid = user.uid;
        _role = role as String;
        _dataset = role == 'teacher' ? 'workload' : 'decisions';
        _units = outline
            .whereType<Map>()
            .map((u) => Map<String, dynamic>.from(u))
            .toList();
        _unit = _units.isEmpty ? null : _units.first['id'] as String;
      });
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  List<String> get _statuses {
    if (_dataset == 'assignments') {
      return ['all', 'submitted', 'returned', 'reviewed'];
    }
    if (_dataset == 'quizzes') return ['all', 'attempted'];
    return ['all', 'requested', 'verified', 'approved', 'rejected', 'revoked'];
  }

  String get _action => _dataset == 'decisions'
      ? 'unitReport'
      : _dataset == 'workload'
          ? 'unitWorkload'
          : 'unitEvidence';
  Map<String, dynamic> _query(String? cursor) {
    final cohortId = _cohort.text.trim(), lessonId = _lesson.text.trim();
    if (!_isWorkload && !_id.hasMatch(cohortId)) {
      throw StateError('اختر شعبة صحيحة قبل تحميل التقرير');
    }
    if (lessonId.isNotEmpty && !_id.hasMatch(lessonId)) {
      throw StateError('معرّف الدرس غير صالح');
    }
    return <String, dynamic>{
      'action': _action,
      'institutionId': _inst,
      'courseId': widget.courseId,
      'unitId': _unit,
      if (!_isWorkload) 'cohortId': cohortId,
      if (_dataset == 'decisions') ...{
        'status': _status,
        'freshness': _freshness,
        if (lessonId.isNotEmpty) 'lessonId': lessonId,
        'fromOn': _from.text.trim(),
        'toOn': _to.text.trim(),
      },
      if (_dataset == 'assignments' || _dataset == 'quizzes') ...{
        'kind': _dataset,
        'status': _status,
      },
      if (cursor != null) 'cursor': cursor,
    };
  }

  Future<Map<String, dynamic>> _request(String? cursor,
      {Map<String, dynamic>? fixedQuery}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != _uid || !user.emailVerified) {
      throw StateError('تغير الحساب');
    }
    final claim = (await user.getIdTokenResult()).claims;
    if (claim?['institutionId'] != _inst || claim?['role'] != _role) {
      throw StateError('تغيرت الصلاحيات');
    }
    await ensureAcademyAppCheck();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyUnitAvailability')
        .call(fixedQuery == null
            ? _query(cursor)
            : <String, dynamic>{
                ...fixedQuery,
                if (cursor != null) 'cursor': cursor
              });
    final data = Map<String, dynamic>.from(result.data as Map);
    if (data['courseId'] != widget.courseId ||
        data['unitId'] != _unit ||
        data['hasMore'] is! bool ||
        data['items'] is! List ||
        data['courseRevision'] is! int ||
        (data['hasMore'] == true && data['nextCursor'] is! String)) {
      throw StateError('استجابة التقرير غير متوافقة');
    }
    if (data['items'] is List && (data['items'] as List).length > 6) {
      throw StateError('عدد السجلات في الصفحة غير صالح');
    }
    return data;
  }

  Future<void> _load({bool reset = false}) async {
    if (_busy ||
        _exporting ||
        _inst == null ||
        _unit == null ||
        (!_hasMore && !reset)) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _request(reset ? null : _cursor);
      if (!mounted) return;
      setState(() {
        if (reset) _reset();
        for (final raw in data['items'] as List) {
          if (raw is Map) _items.add(Map<String, dynamic>.from(raw));
        }
        _cursor = data['nextCursor'] as String?;
        _hasMore = data['hasMore'] == true;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل التقرير: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> get _columns => _dataset == 'workload'
      ? [
          'lessonId',
          'sequence',
          'publishedAssignments',
          'publishedQuizzes',
          'durationSeconds'
        ]
      : _dataset == 'decisions'
          ? ['lessonId', 'status', 'recordedOn', 'revision', 'current']
          : [
              'lessonId',
              'sourceId',
              'kind',
              'status',
              'count',
              'date',
              if (_dataset == 'quizzes') 'bestPracticePercent'
            ];
  String _csv(List<Map<String, dynamic>> rows) {
    String quoted(Object? value) => SafeCsv.cell(value);
    final cols = _columns;
    return '\uFEFF${cols.join(',')}\r\n${rows.map((r) => cols.map((key) => quoted(r[key])).join(',')).join('\r\n')}\r\n';
  }

  Future<void> _saveCsv(List<Map<String, dynamic>> rows, bool full) async {
    final bytes = Uint8List.fromList(utf8.encode(_csv(rows)));
    try {
      final saved = await FilePicker.platform.saveFile(
          dialogTitle:
              full ? 'تصدير جميع سجلات التقرير' : 'تصدير الصفحات المحملة',
          fileName:
              'unit_${widget.courseId}_${_unit!}_${_dataset}_${full ? 'full' : 'pages'}.csv',
          type: FileType.custom,
          allowedExtensions: ['csv'],
          bytes: bytes);
      if (saved == null) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(full
                ? 'اكتمل التصدير: ${rows.length} سجلًا من جميع الصفحات.'
                : 'تم تصدير ${rows.length} سجلًا محمّلًا فقط.')));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: _csv(rows)));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تعذر حفظ الملف؛ نُسخت بيانات CSV إلى الحافظة')));
      }
    }
  }

  Future<void> _export({required bool complete}) async {
    if (_busy || _exporting || _inst == null || _unit == null) return;
    if (!complete) {
      if (_items.isNotEmpty) await _saveCsv(List.of(_items), false);
      return;
    }
    setState(() {
      _exporting = true;
      _exportScanned = 0;
      _error = null;
    });
    try {
      final rows = <Map<String, dynamic>>[];
      final seen = <String>{};
      String? cursor;
      var pages = 0;
      final fixedQuery = _query(null);
      int? expectedCourseRevision;
      // No partial CSV is ever labelled complete. Large exports are denied,
      // not silently truncated. Increase the operational cap only after load QA.
      do {
        final data = await _request(cursor, fixedQuery: fixedQuery);
        final revision = data['courseRevision'] as int;
        expectedCourseRevision ??= revision;
        if (expectedCourseRevision != revision) {
          throw StateError(
              'تغير محتوى الدورة أثناء تصدير الصفحات؛ أعد التصدير');
        }
        for (final raw in data['items'] as List) {
          if (raw is! Map) throw StateError('سجل تقرير غير صالح');
          rows.add(Map<String, dynamic>.from(raw));
        }
        final next = data['nextCursor'] as String?;
        final more = data['hasMore'] == true;
        if (more && (next == null || !seen.add(next))) {
          throw StateError('انقطاع تسلسل الصفحات أو تكراره');
        }
        cursor = more ? next : null;
        pages++;
        if (rows.length > 10000 || pages > 2000) {
          throw StateError('يتجاوز التصدير حد 10000 سجل؛ يلزم تقسيم النطاق');
        }
        if (!mounted) return;
        setState(() => _exportScanned = rows.length);
      } while (cursor != null);
      if (!mounted) return;
      await _saveCsv(rows, true);
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            'لم يكتمل التصدير، ولم يُحفظ ملف ناقص: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Map<String, num> get _totals {
    final result = <String, num>{
      'decisions': 0,
      'approved': 0,
      'current': 0,
      'submitted': 0,
      'returned': 0,
      'reviewed': 0,
      'attempted': 0,
      'practiceSum': 0,
      'practiceCount': 0,
      'publishedLessons': 0,
      'publishedAssignments': 0,
      'publishedQuizzes': 0,
      'durationSeconds': 0
    };
    for (final row in _items) {
      if (_dataset == 'workload') {
        for (final key in [
          'publishedAssignments',
          'publishedQuizzes',
          'durationSeconds'
        ]) {
          result[key] = result[key]! + ((row[key] as num?) ?? 0);
        }
        result['publishedLessons'] = result['publishedLessons']! + 1;
      } else if (_dataset == 'decisions') {
        result['decisions'] = result['decisions']! + 1;
        if (row['status'] == 'approved') {
          result['approved'] = result['approved']! + 1;
        }
        if (row['current'] == true) result['current'] = result['current']! + 1;
      } else {
        final key = row['status']?.toString();
        if (key != null && result.containsKey(key)) {
          result[key] = result[key]! + 1;
        }
        if (row['bestPracticePercent'] is num) {
          result['practiceSum'] =
              result['practiceSum']! + (row['bestPracticePercent'] as num);
          result['practiceCount'] = result['practiceCount']! + 1;
        }
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('مركز تحليلات الوحدات المؤسسي')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              const Text('أدلة محفوظة ومدققة: إنجاز داخلي، مشاركة في الواجبات، '
                  'اختبارات تدريبية، وعبء المحتوى المنشور. '
                  'الأعداد تخص السجلات المحمّلة؛ لا تمثل نسبة جميع الطلاب أو درجات رسمية.'),
              const SizedBox(height: 12),
              if (_isAdmin && _units.isNotEmpty)
                FilledButton.icon(
                    onPressed: _busy || _exporting
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => AcademyUnitCohortRateScreen(
                                    courseId: widget.courseId, units: _units))),
                    icon: const Icon(Icons.people_alt_outlined),
                    label: const Text(
                        'حساب نسبة إنجاز جميع الطلاب المسجلين المعتمدين')),
              const SizedBox(height: 12),
              AcademyDropdownFormField<String>(
                  isExpanded: true,
                  // Admin-only datasets appear once the role is known; until
                  // then a non-listed value would crash the field.
                  key: ValueKey('dataset_${_isAdmin}_$_dataset'),
                  initialValue:
                      _isAdmin || _dataset == 'workload' ? _dataset : null,
                  decoration: const InputDecoration(labelText: 'نوع التحليل'),
                  items: [
                    if (_isAdmin)
                      const DropdownMenuItem(
                          value: 'decisions',
                          child: Text('قرارات إنجاز الدروس')),
                    if (_isAdmin)
                      const DropdownMenuItem(
                          value: 'assignments',
                          child: Text('مشاركة الواجبات التدريبية')),
                    if (_isAdmin)
                      const DropdownMenuItem(
                          value: 'quizzes',
                          child: Text('نتائج الاختبارات التدريبية')),
                    const DropdownMenuItem(
                        value: 'workload',
                        child: Text('عبء الدروس والأنشطة المنشورة')),
                  ],
                  onChanged: _busy || _exporting
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() {
                              _dataset = v;
                              _status = 'all';
                              _reset();
                            });
                          }
                        }),
              if (_units.isNotEmpty)
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _unit,
                    decoration: const InputDecoration(labelText: 'الوحدة'),
                    items: [
                      for (final u in _units)
                        DropdownMenuItem<String>(
                            value: u['id'] as String,
                            child: Text(u['title'] as String))
                    ],
                    onChanged: _busy || _exporting
                        ? null
                        : (v) => setState(() {
                              _unit = v;
                              _reset();
                            })),
              if (!_isWorkload)
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _cohort,
                    enabled: !_busy && !_exporting,
                    decoration: const InputDecoration(
                        labelText: 'معرّف الشعبة المعتمدة')),
              if (!_isWorkload)
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _status,
                    decoration: const InputDecoration(labelText: 'حالة الدليل'),
                    items: [
                      for (final s in _statuses)
                        DropdownMenuItem(value: s, child: Text(s))
                    ],
                    onChanged: _busy || _exporting
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() {
                                _status = v;
                                _reset();
                              });
                            }
                          }),
              if (_dataset == 'decisions') ...[
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _lesson,
                    enabled: !_busy && !_exporting,
                    decoration: const InputDecoration(
                        labelText: 'معرّف الدرس (اختياري)')),
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _freshness,
                    decoration: const InputDecoration(
                        labelText: 'صلاحية إثبات الإنجاز'),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('الكل')),
                      DropdownMenuItem(
                          value: 'current', child: Text('صالح حاليًا')),
                      DropdownMenuItem(
                          value: 'stale', child: Text('قديم أو غير معتمد'))
                    ],
                    onChanged: _busy || _exporting
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() {
                                _freshness = v;
                                _reset();
                              });
                            }
                          }),
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _from,
                    enabled: !_busy && !_exporting,
                    decoration: const InputDecoration(
                        labelText: 'من تاريخ YYYY-MM-DD (اختياري)')),
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _to,
                    enabled: !_busy && !_exporting,
                    decoration: const InputDecoration(
                        labelText: 'إلى تاريخ YYYY-MM-DD (اختياري)')),
              ],
              const SizedBox(height: 12),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    onPressed:
                        _busy || _exporting ? null : () => _load(reset: true),
                    icon: const Icon(Icons.filter_alt_outlined),
                    label: const Text('تطبيق الفلاتر')),
                OutlinedButton.icon(
                    onPressed: _busy || _exporting || _items.isEmpty
                        ? null
                        : () => _export(complete: false),
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('تصدير المحمّل')),
                OutlinedButton.icon(
                    onPressed: _busy || _exporting
                        ? null
                        : () => _export(complete: true),
                    icon: const Icon(Icons.download_for_offline_outlined),
                    label: const Text('تحميل جميع الصفحات ثم تصدير CSV')),
              ]),
              if (_busy || _exporting) const LinearProgressIndicator(),
              if (_exporting)
                Text('السجلات المفحوصة للتصدير: $_exportScanned — '
                    'لا يُحفظ الملف حتى تنتهي جميع الصفحات.'),
              if (_error != null) Text(_error!),
              const SizedBox(height: 8),
              Text(
                  'السجلات المحمّلة: ${_items.length}${_hasMore ? ' (توجد صفحات أخرى)' : ' (نهاية التصفح)'}',
                  style: Theme.of(context).textTheme.titleMedium),
              if (_dataset == 'decisions')
                Text('اعتماد داخلي: ${_totals['approved']} — '
                    'إثباتات صالحة: ${_totals['current']}'),
              if (_dataset == 'workload')
                Text('دروس منشورة: ${_totals['publishedLessons']} — '
                    'واجبات: ${_totals['publishedAssignments']} — '
                    'اختبارات تدريبية: ${_totals['publishedQuizzes']}'),
              if (_dataset == 'quizzes')
                Text('أدلة محاولات مسجلة: ${_totals['attempted']} — '
                    'متوسط أفضل نسبة تدريبية في السجلات المحمّلة: '
                    '${_totals['practiceCount'] == 0 ? 'غير متاح' : (_totals['practiceSum']! / _totals['practiceCount']!).toStringAsFixed(1)}'),
              for (final item in _items)
                Card(
                    child: ListTile(
                        leading: Icon(_dataset == 'workload'
                            ? Icons.book_outlined
                            : _dataset == 'decisions'
                                ? Icons.verified_user_outlined
                                : Icons.insights_outlined),
                        title: Text(item['lessonId']?.toString() ?? 'درس'),
                        subtitle: Text(_dataset == 'workload'
                            ? 'واجبات: ${item['publishedAssignments']} • تدريبات: ${item['publishedQuizzes']}'
                            : _dataset == 'decisions'
                                ? '${item['status']} • ${item['recordedOn'] ?? '—'} • مراجعة ${item['revision']}'
                                : '${item['kind']} • ${item['status']} • محاولات ${item['count']} • ${item['date']}'),
                        trailing: _dataset == 'decisions'
                            ? Icon(item['current'] == true
                                ? Icons.verified_outlined
                                : Icons.history)
                            : null)),
              if (_hasMore)
                OutlinedButton.icon(
                    onPressed: _busy || _exporting ? null : () => _load(),
                    icon: const Icon(Icons.expand_more),
                    label: const Text('تحميل الصفحة التالية')),
            ])),
      );
}
