import '../../app/widgets/academy_app_bar.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/security/academy_firebase.dart';
import 'academy_learning_completion_screen.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Server-authorized review inbox. It is never a public student directory.
class AcademyCompletionReviewQueueScreen extends StatefulWidget {
  const AcademyCompletionReviewQueueScreen(
      {super.key,
      required this.courseId,
      required this.courseTitle,
      required this.programId,
      required this.cohortId});
  final String courseId, courseTitle, programId, cohortId;
  @override
  State<AcademyCompletionReviewQueueScreen> createState() =>
      _ReviewQueueState();
}

class _ReviewQueueState extends State<AcademyCompletionReviewQueueScreen> {
  final _rows = <Map<String, dynamic>>[];
  String? _cursor, _error;
  String _status = 'verified';
  bool _busy = false, _done = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch({bool reset = false}) async {
    if (_busy) return;
    final generation = ++_generation;
    if (reset) {
      _rows.clear();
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
        throw StateError('الحساب غير موثق');
      }
      final claims = (await user.getIdTokenResult()).claims;
      if (claims?['role'] != 'admin' || claims?['institutionId'] is! String) {
        throw StateError('تحتاج إلى اعتماد مستقل وتفويض القسم');
      }
      await ensureAcademyAppCheck();
      final response =
          await FirebaseFunctions.instanceFor(region: 'us-central1')
              .sessionCallable('academyLearningCompletion')
              .call(<String, dynamic>{
        'institutionId': claims!['institutionId'],
        'action': 'reviewQueue',
        'courseId': widget.courseId,
        'cohortId': widget.cohortId,
        'status': _status,
        if (_cursor != null) 'cursor': _cursor
      });
      if (!mounted || generation != _generation) return;
      if (response.data is! Map) throw StateError('استجابة مراجعة غير صالحة');
      final map = Map<String, dynamic>.from(response.data as Map);
      if (map['scope'] !=
              'internal_verified_course_completion_not_official_grade_or_certificate' ||
          map['courseId'] != widget.courseId ||
          map['cohortId'] != widget.cohortId ||
          map['status'] != _status ||
          map['items'] is! List) {
        throw StateError('عدم تطابق استجابة الشعبة والدورة');
      }
      final next = map['nextCursor'];
      if (next != null && next is! String) {
        throw StateError('مؤشر صفحة غير صالح');
      }
      final incoming = <Map<String, dynamic>>[];
      for (final raw in map['items'] as List) {
        if (raw is! Map) throw StateError('سجل مراجعة غير صالح');
        final record = Map<String, dynamic>.from(raw);
        if (record['studentUid'] is! String ||
            record['lessonId'] is! String ||
            record['lessonTitle'] is! String ||
            record['status'] != _status ||
            record['revision'] is! int ||
            record['stale'] is! bool) {
          throw StateError('سجل مراجعة ناقص');
        }
        incoming.add(record);
      }
      setState(() {
        _rows.addAll(incoming);
        _cursor = next as String?;
        _done = next == null;
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() => _error = 'تعذّر عرض القائمة: ${describeError(e)}');
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _open(Map<String, dynamic> row) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AcademyLearningCompletionScreen(
            courseId: widget.courseId,
            courseTitle: widget.courseTitle,
            programId: widget.programId,
            lessonId: row['lessonId'] as String,
            lessonTitle: row['lessonTitle'] as String,
            initialStudentUid: row['studentUid'] as String,
            initialCohortId: widget.cohortId)));
    if (mounted) _fetch(reset: true);
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('مراجعات إنجاز الدروس'),
              actions: [
                IconButton(
                    tooltip: 'تحديث قائمة المراجعة',
                    onPressed: _busy ? null : () => _fetch(reset: true),
                    icon: const Icon(Icons.refresh))
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            HorizonPanel(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.courseTitle,
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      const Text(
                          'قائمة محدودة الصفحات من سجلات التدقيق؛ التفويض والعضوية يتحقق منهما الخادم عند كل تحميل.'),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, children: [
                        ChoiceChip(
                            label: const Text('بانتظار اعتماد الإدارة'),
                            selected: _status == 'verified',
                            onSelected: _busy
                                ? null
                                : (_) {
                                    setState(() => _status = 'verified');
                                    _fetch(reset: true);
                                  }),
                        ChoiceChip(
                            label: const Text('بانتظار تحقق المعلم'),
                            selected: _status == 'requested',
                            onSelected: _busy
                                ? null
                                : (_) {
                                    setState(() => _status = 'requested');
                                    _fetch(reset: true);
                                  }),
                      ]),
                    ])),
            const SizedBox(height: 12),
            if (_error != null)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12), child: Text(_error!))),
            if (_busy) const LinearProgressIndicator(),
            if (!_busy && _rows.isEmpty && _error == null)
              const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('لا توجد طلبات في الحالة المحددة.')),
            for (final row in _rows)
              Card(
                  child: ListTile(
                      leading: Icon(row['stale'] == true
                          ? Icons.warning_amber
                          : Icons.fact_check_outlined),
                      title: Text(row['lessonTitle'] as String),
                      subtitle: Text('معرّف الطالب: ${row['studentUid']}\n'
                          '${row['stale'] == true ? 'المحتوى تغير؛ يلزم إعادة تحقق' : 'المراجعة متاحة حسب الصلاحية'}'),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => _open(row))),
            if (!_done)
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: OutlinedButton(
                      onPressed: _busy ? null : _fetch,
                      child: const Text('تحميل المزيد من سجلات المراجعة'))),
            const Padding(
                padding: EdgeInsets.all(12),
                child:
                    Text('لا تتحول طلبات الإنجاز إلى شهادة أو نتيجة رسمية.')),
          ])));
}
