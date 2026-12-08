import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/academy/academy_learning_directory_client.dart';
import '../../core/academy/academy_cross_course_recommendation.dart';
import 'widgets/academy_directory_page_list.dart';
import 'widgets/academy_program_visual_identity.dart';

class AcademyLearningDirectoryScreen extends StatelessWidget {
  const AcademyLearningDirectoryScreen(
      {super.key, required this.institutionId});

  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'دليل تسجيلاتي المعتمدة',
      builder: (_) =>
          _AcademyLearningDirectoryScreenBody(institutionId: institutionId));
}

class _AcademyLearningDirectoryScreenBody extends StatefulWidget {
  const _AcademyLearningDirectoryScreenBody({required this.institutionId});

  final String institutionId;

  @override
  State<_AcademyLearningDirectoryScreenBody> createState() => _DirectoryState();
}

class _DirectoryState extends State<_AcademyLearningDirectoryScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _sub;
  String _action = 'cohorts';
  Map<String, dynamic>? _cohort, _program;
  String? _next, _error;
  final _rows = <Map<String, dynamic>>[];
  bool _busy = false, _invalid = false;
  int _generation = 0;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _sub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _generation++;
          _rows.clear();
          _cohort = null;
          _program = null;
          _next = null;
          _error = null;
        });
      }
    });
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (_busy || !_same || (more && _next == null)) return;
    final gen = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      if (!more) {
        _rows.clear();
        _next = null;
      }
    });
    try {
      final page =
          await AcademyLearningDirectoryClient(widget.institutionId, _uid!)
              .page(_action,
                  cursor: more ? _next : null,
                  cohort: _cohort,
                  programId: _program?['programId'] as String?);
      if (!mounted || !_same || gen != _generation) return;
      setState(() {
        _rows.addAll(page.items);
        _next = page.nextCursor;
      });
    } catch (_) {
      if (mounted && _same && gen == _generation) {
        setState(() => _error = 'تعذر التحقق من التسجيلات؛ أعد المحاولة.');
      }
    } finally {
      if (mounted && gen == _generation) setState(() => _busy = false);
    }
  }

  void _select(Map<String, dynamic> row) {
    if (!_same || _busy) return;
    if (_action == 'courses') {
      Navigator.pop(
          context,
          AcademyRecommendationCourse(
              row['courseId'] as String, row['cohortId'] as String));
      return;
    }
    setState(() {
      if (_action == 'cohorts') {
        _cohort = row;
        _action = 'programs';
      } else {
        _program = row;
        _action = 'courses';
      }
    });
    _load();
  }

  void _back() {
    if (_busy || !_same) return;
    setState(() {
      if (_action == 'courses') {
        _program = null;
        _action = 'programs';
      } else {
        _cohort = null;
        _program = null;
        _action = 'cohorts';
      }
    });
    _load();
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('دليل تسجيلاتي المعتمدة')),
          body: !_same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      'اختر الشعبة ثم البرنامج المقبول ثم الدورة المتاحة. قد تُستبعد سجلات غير مؤهلة أو تعذر التحقق منها؛ عدم ظهور دورة لا يثبت عدم التسجيل. تابع الصفحات الأخرى، ويعاد التحقق عند طلب التوصيات.'),
                  if (_action != 'cohorts')
                    TextButton.icon(
                        onPressed: _busy ? null : _back,
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('الرجوع إلى المستوى السابق')),
                  if (_cohort != null) Text('الشعبة: ${_cohort!['title']}'),
                  if (_program != null) Text('البرنامج: ${_program!['title']}'),
                  Text(switch (_action) {
                    'cohorts' => 'الشعب',
                    'programs' => 'البرامج',
                    'courses' => 'الدورات',
                    _ => ''
                  }),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null) Text(_error!),
                  OutlinedButton(
                      onPressed: _busy ? null : () => _load(),
                      child: const Text('إعادة البحث')),
                  AcademyDirectoryPageList(
                      rows: _rows,
                      busy: _busy,
                      more: _next != null,
                      onSelect: _select,
                      onMore: () => _load(more: true))
                ])));
}
