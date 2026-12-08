import '../../app/widgets/academy_app_bar.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Administrative, anonymized pages of audited SAVED course completion decisions.
/// This is not a live completion rate, a cohort headcount, or an official grade.
class AcademyCohortCompletionReportScreen extends StatefulWidget {
  const AcademyCohortCompletionReportScreen(
      {super.key,
      required this.courseId,
      required this.courseTitle,
      required this.cohortId});
  final String courseId, courseTitle, cohortId;
  @override
  State<AcademyCohortCompletionReportScreen> createState() =>
      _CohortReportState();
}

class _CohortReportState extends State<AcademyCohortCompletionReportScreen> {
  static const _scope =
      'stored_internal_completion_decisions_page_only_not_live_course_completion_rate';
  final _items = <Map<String, dynamic>>[];
  String _status = 'approved';
  String? _cursor, _error;
  bool _busy = false, _done = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    final generation = ++_generation;
    if (reset) {
      _items.clear();
      _cursor = null;
      _done = false;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم حساب إداري مؤسسي موثّق');
      }
      final claims = (await user.getIdTokenResult()).claims;
      if (claims?['role'] != 'admin' || claims?['institutionId'] is! String) {
        throw StateError('التقرير متاح للإدارة المخولة فقط');
      }
      await ensureAcademyAppCheck();
      final response =
          await FirebaseFunctions.instanceFor(region: 'us-central1')
              .sessionCallable('academyLearningCompletion')
              .call(<String, dynamic>{
        'institutionId': claims!['institutionId'],
        'action': 'cohortReport',
        'courseId': widget.courseId,
        'cohortId': widget.cohortId,
        'status': _status,
        if (_cursor != null) 'cursor': _cursor,
      });
      if (!mounted || generation != _generation) return;
      if (response.data is! Map) throw StateError('استجابة غير صالحة');
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['scope'] != _scope ||
          data['courseId'] != widget.courseId ||
          data['cohortId'] != widget.cohortId ||
          data['status'] != _status ||
          data['items'] is! List) {
        throw StateError('استجابة غير متوافقة مع نطاق التقرير');
      }
      final next = data['nextCursor'];
      if (next != null && next is! String) {
        throw StateError('مؤشر صفحة غير صالح');
      }
      final incoming = <Map<String, dynamic>>[];
      for (final raw in data['items'] as List) {
        if (raw is! Map) throw StateError('سجل تقرير غير صالح');
        final row = Map<String, dynamic>.from(raw);
        if (row['status'] != _status ||
            row['lessonCount'] is! int ||
            row['revision'] is! int ||
            row.containsKey('studentUid') ||
            row.containsKey('enrollmentRecordId')) {
          throw StateError('سجل غير صالح أو يحتوي معلومات شخصية');
        }
        incoming.add(row);
      }
      setState(() {
        _items.addAll(incoming);
        _cursor = next as String?;
        _done = next == null;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _error = 'تعذّر عرض التقرير: ${describeError(e)}');
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('تقرير إنجازات الشعبة'),
              actions: [
                IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: _busy ? null : () => _load(reset: true),
                    tooltip: 'تحديث التقرير'),
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            HorizonPanel(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.courseTitle,
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    const Text(
                        'تقرير إداري لسجلات القرارات المحفوظة والمدققة. الأعداد للصفحات المحمّلة فقط؛ لا تمثل نسبة إتمام الشعبة أو صلاحية الإتمام الحالية.'),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, children: [
                      ChoiceChip(
                          label: const Text('سجلات الاعتماد'),
                          selected: _status == 'approved',
                          onSelected: _busy
                              ? null
                              : (_) {
                                  setState(() => _status = 'approved');
                                  _load(reset: true);
                                }),
                      ChoiceChip(
                          label: const Text('سجلات سحب الاعتماد'),
                          selected: _status == 'revoked',
                          onSelected: _busy
                              ? null
                              : (_) {
                                  setState(() => _status = 'revoked');
                                  _load(reset: true);
                                }),
                    ]),
                    const SizedBox(height: 12),
                    Text('عدد السجلات في الصفحات المحمّلة: ${_items.length}',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ],
                )),
            const SizedBox(height: 12),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12), child: Text(_error!))),
            if (_items.isEmpty && !_busy && _error == null)
              const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('لا توجد سجلات محفوظة بالحالة المحددة.')),
            for (final row in _items)
              Card(
                  child: ListTile(
                leading: Icon(_status == 'approved'
                    ? Icons.verified_outlined
                    : Icons.gpp_bad_outlined),
                title: Text(_status == 'approved'
                    ? 'قرار اعتماد إتمام داخلي'
                    : 'قرار سحب اعتماد داخلي'),
                subtitle: Text('عدد دروس القرار: ${row['lessonCount']}\n'
                    'تاريخ القرار: ${row['recordedOn'] ?? 'غير محدد'}'),
                isThreeLine: true,
              )),
            if (!_done)
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: OutlinedButton(
                      onPressed: _busy ? null : _load,
                      child: const Text('تحميل المزيد من سجلات الشعبة'))),
            const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                    'لا تظهر أسماء الطلاب أو معرّفاتهم، ولا تُحتسب نسبة إتمام رسمية دون فحص حي لكل الدروس والتسجيلات.')),
          ]),
        ),
      );
}
