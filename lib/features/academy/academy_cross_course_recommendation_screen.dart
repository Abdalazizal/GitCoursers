import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../core/academy/academy_cross_course_recommendation.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'widgets/academy_recommendation_item.dart';
import 'academy_learning_directory_screen.dart';
import 'academy_recommendation_walk_screen.dart';

class AcademyCrossCourseRecommendationScreen extends StatelessWidget {
  const AcademyCrossCourseRecommendationScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.cohortId});

  final String institutionId, courseId, cohortId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'توصياتي عبر الدورات',
      builder: (_) => _AcademyCrossCourseRecommendationScreenBody(
          institutionId: institutionId,
          courseId: courseId,
          cohortId: cohortId));
}

class _AcademyCrossCourseRecommendationScreenBody extends StatefulWidget {
  const _AcademyCrossCourseRecommendationScreenBody(
      {required this.institutionId,
      required this.courseId,
      required this.cohortId});

  final String institutionId, courseId, cohortId;

  @override
  State<_AcademyCrossCourseRecommendationScreenBody> createState() =>
      _RecommendationState();
}

class _RecommendationState
    extends State<_AcademyCrossCourseRecommendationScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  final _course = <TextEditingController>[],
      _cohort = <TextEditingController>[];
  StreamSubscription<User?>? _sub;
  AcademyCrossCourseRecommendation? _result;
  bool _busy = false, _invalid = false;
  String? _error;
  int _round = 0;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _course.add(TextEditingController(text: widget.courseId));
    _cohort.add(TextEditingController(text: widget.cohortId));
    _sub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _result = null;
          for (final c in [..._course, ..._cohort]) {
            c.clear();
          }
          _error = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    for (final c in [..._course, ..._cohort]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(int index) async {
    if (!_same || _busy) return;
    final c = await Navigator.push<AcademyRecommendationCourse>(
        context,
        MaterialPageRoute(
            builder: (_) => AcademyLearningDirectoryScreen(
                institutionId: widget.institutionId)));
    if (!mounted || !_same || c == null || index >= _course.length) return;
    if (_course
        .asMap()
        .entries
        .any((e) => e.key != index && e.value.text.trim() == c.courseId)) {
      setState(() => _error = 'الدورة محددة مسبقًا.');
      return;
    }
    setState(() {
      _course[index].text = c.courseId;
      _cohort[index].text = c.cohortId;
      _reset();
    });
  }

  void _reset() {
    _result = null;
    _round = 0;
    _error = null;
  }

  Future<void> _load({bool next = false}) async {
    if (_busy || !_same) return;
    final selected = next
        ? (_result?.next ?? <AcademyRecommendationCourse>[])
        : [
            for (var i = 0; i < _course.length; i++)
              AcademyRecommendationCourse(
                  _course[i].text.trim(), _cohort[i].text.trim())
          ];
    if (selected.isEmpty ||
        selected.any((c) =>
            !AcademyRecommendationCourse.validId(c.courseId) ||
            !AcademyRecommendationCourse.validId(c.cohortId)) ||
        selected.map((c) => c.courseId).toSet().length != selected.length) {
      setState(
          () => _error = 'تحقق من معرفات الدورات والشعب وعدم تكرار الدورة.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      if (!next) _reset();
    });
    try {
      await ensureAcademyAppCheck();
      if (!_same) throw StateError('account');
      final token = await FirebaseAuth.instance.currentUser!.getIdTokenResult();
      if (!_same ||
          token.claims?['institutionId'] != widget.institutionId ||
          token.claims?['role'] != 'student') {
        throw StateError('scope');
      }
      final response = await FirebaseFunctions.instanceFor(
              region: 'us-central1')
          .sessionCallable('academyCrossCourseRecommendations',
              options:
                  HttpsCallableOptions(timeout: const Duration(seconds: 180)))
          .call({
        'institutionId': widget.institutionId,
        'courses': selected.map((c) => c.toJson()).toList()
      });
      if (!mounted || !_same) return;
      final result = AcademyCrossCourseRecommendation.parse(
          Map<String, dynamic>.from(response.data as Map),
          widget.institutionId,
          selected);
      setState(() {
        _result = result;
        _round++;
      });
    } catch (_) {
      if (mounted && _same) {
        setState(
            () => _error = 'تعذر تحميل التوصيات؛ تحقق من التسجيل والاتصال.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('توصياتي عبر الدورات'),
                actions: [
                  IconButton(
                      tooltip: 'مسح التسجيلات تلقائيًا',
                      onPressed: _busy || !_same
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      AcademyRecommendationWalkScreen(
                                          institutionId:
                                              widget.institutionId))),
                      icon: const Icon(Icons.auto_awesome_outlined))
                ]),
            body: !_same
                ? const Center(child: Text('تغير الحساب.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    const Text(
                        'اختر حتى ثلاث دورات مسجل فيها. التوصيات مبنية على الأنشطة التدريبية الموثقة والمتاحة، ولا تمثل الدرجات الرسمية أو توصيات ذكاء اصطناعي.'),
                    for (var i = 0; i < _course.length; i++)
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(children: [
                                Text('الدورة ${i + 1}'),
                                OutlinedButton.icon(
                                    onPressed: _busy ? null : () => _pick(i),
                                    icon: const Icon(Icons.school_outlined),
                                    label: const Text(
                                        'اختيار من تسجيلاتي المعتمدة')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: _course[i],
                                    enabled: !_busy,
                                    decoration: const InputDecoration(
                                        labelText: 'معرف الدورة'),
                                    onChanged: (_) => setState(_reset)),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: _cohort[i],
                                    enabled: !_busy,
                                    decoration: const InputDecoration(
                                        labelText: 'معرف الشعبة'),
                                    onChanged: (_) => setState(_reset)),
                                if (i > 0)
                                  TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => setState(() {
                                                _course.removeAt(i).dispose();
                                                _cohort.removeAt(i).dispose();
                                                _reset();
                                              }),
                                      child: const Text('إزالة الدورة'))
                              ]))),
                    if (_course.length < 3)
                      OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _course.add(TextEditingController());
                                    _cohort.add(TextEditingController());
                                    _reset();
                                  }),
                          icon: const Icon(Icons.add),
                          label: const Text('إضافة دورة')),
                    FilledButton(
                        onPressed: _busy ? null : () => _load(),
                        child: const Text('تحليل الصفحات الأولى')),
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null) Text(_error!),
                    if (r != null) ...[
                      Text(
                          'دفعة المقارنة $_round — تعرض الدفعة الحالية فقط؛ قد تتغير البيانات بين الطلبات.'),
                      for (final c in r.courses)
                        ListTile(
                            title: Text('${c['courseId']}'),
                            subtitle: Text(c['status'] == 'available'
                                ? 'دروس متاحة في الدفعة: ${c['scannedLessons']}${c['hasMore'] == true ? ' • توجد صفحات أخرى' : ''}'
                                : 'تعذر الوصول أو التحقق من هذه الدورة.')),
                      if (r.items.isEmpty)
                        const HorizonInlineEmpty(
                            'لا توجد توصيات في هذه الدفعة؛ لا يعني ذلك إكمال جميع الدورات.'),
                      for (final item in r.items)
                        AcademyRecommendationItem(row: item),
                      if (r.next.isNotEmpty)
                        OutlinedButton(
                            onPressed: _busy ? null : () => _load(next: true),
                            child: const Text(
                                'تحليل الصفحات التالية للدورات المتبقية'))
                    ]
                  ])));
  }
}
