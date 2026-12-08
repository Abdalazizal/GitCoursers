import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/text_limits.dart';
import '../../core/export/safe_csv.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// V6.39: completion RATE is never inferred from the number of saved decisions.
/// The server checks EACH unique active, admitted enrollment and approved lesson.
/// A percentage exists only after every page is audited and epoch-consistent.
class AcademyUnitCohortRateScreen extends StatefulWidget {
  const AcademyUnitCohortRateScreen(
      {super.key, required this.courseId, required this.units});
  final String courseId;
  final List<Map<String, dynamic>> units;
  @override
  State<AcademyUnitCohortRateScreen> createState() => _RateState();
}

class _RateState extends State<AcademyUnitCohortRateScreen> {
  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
  final _cohort = TextEditingController();
  String? _inst, _uid, _unit, _message;
  Map<String, dynamic>? _report;
  bool _busy = false, _stop = false, _current = false;
  bool get _canExport => !_busy && _current && _report?['complete'] == true;
  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _cohort.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول الموثّق');
      }
      final claims = (await user.getIdTokenResult()).claims;
      if (claims?['role'] != 'admin' || claims?['institutionId'] is! String) {
        throw StateError('تقرير النسب مخصص للإدارة المفوضة فقط');
      }
      if (!mounted) return;
      setState(() {
        _uid = user.uid;
        _inst = claims!['institutionId'] as String;
        _unit =
            widget.units.isEmpty ? null : widget.units.first['id'] as String;
      });
    } catch (e) {
      if (mounted) setState(() => _message = describeError(e));
    }
  }

  Future<Map<String, dynamic>> _call(String action, {int? revision}) async {
    final cohort = _cohort.text.trim();
    if (_inst == null || _unit == null || !_id.hasMatch(cohort)) {
      throw StateError('اختر الوحدة وأدخل معرّف شعبة معتمدًا');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != _uid || !user.emailVerified) {
      throw StateError('تغير الحساب');
    }
    final claims = (await user.getIdTokenResult()).claims;
    if (claims?['role'] != 'admin' || claims?['institutionId'] != _inst) {
      throw StateError('تغيرت صلاحيات المستخدم');
    }
    await ensureAcademyAppCheck();
    final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyUnitAvailability')
        .call(<String, dynamic>{
      'action': 'unitCohortRate',
      'institutionId': _inst,
      'courseId': widget.courseId,
      'unitId': _unit,
      'cohortId': cohort,
      'operation': action,
      if (revision != null) 'expectedRevision': revision,
    });
    final data = Map<String, dynamic>.from(reply.data as Map);
    if (data['scope'] !=
            'verified_active_admitted_unique_enrollments_internal_unit_completion' ||
        data['current'] is! bool ||
        (data['report'] != null && data['report'] is! Map)) {
      throw StateError('استجابة المؤشر غير معتمدة');
    }
    if (data['report'] == null) return data;
    final report = Map<String, dynamic>.from(data['report'] as Map);
    if (report['courseId'] != widget.courseId ||
        report['unitId'] != _unit ||
        report['cohortId'] != cohort ||
        report['revision'] is! int ||
        report['verifiedEnrolled'] is! int ||
        report['completedCount'] is! int ||
        report['status'] is! String ||
        report['officialGrades'] != false) {
      throw StateError('بيانات غير متطابقة مع الوحدة والشعبة');
    }
    return data;
  }

  void _apply(Map<String, dynamic> data) {
    if (!mounted) return;
    setState(() {
      _report = data['report'] is Map
          ? Map<String, dynamic>.from(data['report'] as Map)
          : null;
      _current = data['current'] == true;
    });
  }

  Future<void> _status() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      _apply(await _call('status'));
    } catch (e) {
      if (mounted) setState(() => _message = 'فشل التحقق: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _stop = false;
      _message = null;
    });
    try {
      var data = await _call('status');
      _apply(data);
      final Map<String, dynamic>? report = data['report'] is Map
          ? Map<String, dynamic>.from(data['report'] as Map)
          : null;
      if (report == null ||
          data['current'] != true ||
          report['expired'] == true) {
        data = await _call('start', revision: report?['revision'] as int? ?? 0);
        _apply(data);
      }
      final initialReport = data['report'];
      if (initialReport is! Map) {
        throw const FormatException('Missing cohort report');
      }
      var scanReport = Map<String, dynamic>.from(initialReport);
      var steps = 0;
      while (scanReport['status'] == 'scanning' && !_stop && steps < 100) {
        data = await _call('advance', revision: scanReport['revision'] as int);
        final next = data['report'];
        if (next is! Map) throw const FormatException('Invalid cohort report');
        _apply(data);
        scanReport = Map<String, dynamic>.from(next);
        steps++;
      }
      if (!mounted) return;
      setState(() => _message = scanReport['complete'] == true
          ? 'اكتمل التحقق من جميع المسجلين المعتمدين. النسبة صالحة حتى تتغير البيانات.'
          : 'الفحص محفوظ؛ اضغط استكمال لتحميل بقية طلاب الشعبة.');
    } catch (e) {
      if (mounted) {
        setState(() => _message =
            'تعذر إكمال المسح؛ تحقق من الحالة ثم استأنف: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    final r = _report;
    if (r == null || !_current || r['complete'] != true || _busy) return;
    const columns = [
      'courseId',
      'unitId',
      'cohortId',
      'candidates',
      'verifiedEnrolled',
      'excludedUnadmitted',
      'completedCount',
      'incompleteCount',
      'completionRatePercent',
      'completedAtUtc',
      'scope'
    ];
    String quote(Object? value) => SafeCsv.cell(value);
    final csv = '\uFEFF${columns.join(',')}\r\n'
        '${columns.map((k) => quote(r[k])).join(',')}\r\n';
    try {
      final saved = await FilePicker.platform.saveFile(
          dialogTitle: 'تصدير نسبة إنجاز الشعبة المدققة',
          fileName: 'unit_cohort_rate_${widget.courseId}_${_unit!}.csv',
          type: FileType.custom,
          allowedExtensions: ['csv'],
          bytes: Uint8List.fromList(utf8.encode(csv)));
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حفظ تقرير النسبة المكتمل.')));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: csv));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تعذر الحفظ؛ نُسخ التقرير إلى الحافظة.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('نسبة إتمام الوحدة — جميع المسجلين')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              const Text(
                  'العدد الكلي = جميع الطلاب ذوي العضوية النشطة والتسجيل والقبول المعتمدين. '
                  'يُحسب كل طالب مرة واحدة. إتمام الوحدة يعني اعتماد جميع دروسها المنشورة '
                  'بنفس التسجيل الحالي. لا تعني هذه النسبة نجاحًا في درجات رسمية.'),
              const SizedBox(height: 12),
              if (widget.units.isNotEmpty)
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _unit,
                    decoration: const InputDecoration(labelText: 'الوحدة'),
                    items: [
                      for (final unit in widget.units)
                        DropdownMenuItem<String>(
                            value: unit['id'] as String,
                            child: Text(unit['title'] as String)),
                    ],
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                              _unit = v;
                              _report = null;
                              _current = false;
                            })),
              const SizedBox(height: 8),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _cohort,
                  enabled: !_busy,
                  onChanged: (_) => setState(() {
                        _report = null;
                        _current = false;
                      }),
                  decoration: const InputDecoration(
                      labelText: 'معرّف الشعبة المعتمدة')),
              const SizedBox(height: 12),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    onPressed: _busy ? null : _scan,
                    icon: const Icon(Icons.calculate_outlined),
                    label: const Text('حساب / استكمال النسبة')),
                OutlinedButton.icon(
                    onPressed:
                        _busy ? () => setState(() => _stop = true) : _status,
                    icon: Icon(_busy ? Icons.pause : Icons.refresh),
                    label: Text(_busy ? 'إيقاف بعد الصفحة' : 'تحديث الحالة')),
                OutlinedButton.icon(
                    onPressed: _canExport ? _export : null,
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('تصدير CSV مكتمل')),
              ]),
              if (_busy) const LinearProgressIndicator(),
              if (_message != null)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(_message!)),
              if (_report != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  _report!['complete'] == true && _current
                                      ? 'نسبة إنجاز مكتملة'
                                      : 'حساب غير مكتمل أو قديم',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 8),
                              Text(
                                  _report!['complete'] == true && _current
                                      ? '${_report!['completionRatePercent'] ?? 'غير متاحة'}%'
                                      : 'لا تُعرض نسبة قبل اكتمال جميع صفحات الشعبة',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium),
                              Text('مرشحو التسجيل: ${_report!['candidates']}'),
                              Text(_report!['complete'] == true && _current
                                  ? 'مسجلون معتمدون (المقام النهائي): ${_report!['verifiedEnrolled']}'
                                  : 'مسجلون معتمدون مفحوصون حتى الآن: ${_report!['verifiedEnrolled']}'),
                              Text(_report!['complete'] == true && _current
                                  ? 'أتموا الوحدة (البسط النهائي): ${_report!['completedCount']}'
                                  : 'أتموا الوحدة بين المفحوصين: ${_report!['completedCount']}'),
                              Text('لم يكملوا: ${_report!['incompleteCount']}'),
                              Text(
                                  'مستبعدون لعدم اعتماد القبول: ${_report!['excludedUnadmitted']}'),
                              Text('الصفحات المفحوصة: ${_report!['pages']}'),
                              if (_report!['verifyingOneStudent'] == true)
                                Text('جارٍ فحص إثباتات دروس أحد الطلاب: '
                                    '${_report!['verifiedLessonCountInCurrentStudent']} درسًا مفحوصًا'),
                              if (_report!['completedAtUtc'] != null)
                                Text(
                                    'وقت الإتمام UTC: ${_report!['completedAtUtc']}'),
                              if (!_current)
                                const Text(
                                    'تغيرت البيانات أو انتهت صلاحية الفحص؛ يلزم إعادة الحساب.'),
                            ]))),
              const SizedBox(height: 12),
              const Text(
                  'قد يستغرق فحص الشعب الكبيرة عدة دفعات. يستأنف المسح من آخر صفحة محفوظة، '
                  'ولا يصدر نسبة نهائية إذا تغير قبول أو تسجيل أو قرار إنجاز أو محتوى الدورة أثناء الفحص.'),
            ])),
      );
}
