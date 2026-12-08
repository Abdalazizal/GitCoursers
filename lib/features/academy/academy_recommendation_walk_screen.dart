import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'academy_saved_recommendations_screen.dart';
import 'academy_recommendation_automation_screen.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/academy/academy_recommendation_walk_cloud.dart';
import '../../core/academy/academy_recommendation_walk_buffer.dart';
import 'widgets/academy_recommendation_walk_buffer_panel.dart';
import '../../core/academy/academy_recommendation_walk_job.dart';
import '../../core/academy/academy_recommendation_walk_result.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'widgets/academy_recommendation_walk_status.dart';
import 'widgets/academy_recommendation_walk_controls.dart';
import 'widgets/academy_recommendation_walk_results.dart';

class AcademyRecommendationWalkScreen extends StatelessWidget {
  const AcademyRecommendationWalkScreen(
      {super.key, required this.institutionId});
  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مسح توصياتي عبر التسجيلات',
      builder: (_) =>
          _AcademyRecommendationWalkScreenBody(institutionId: institutionId));
}

class _AcademyRecommendationWalkScreenBody extends StatefulWidget {
  const _AcademyRecommendationWalkScreenBody({required this.institutionId});
  final String institutionId;

  @override
  State<_AcademyRecommendationWalkScreenBody> createState() => _WalkState();
}

class _WalkState extends State<_AcademyRecommendationWalkScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _sub;
  AcademyRecommendationWalkResult? _result;
  final _buffer = AcademyRecommendationWalkBuffer();
  bool _busy = false, _auto = false, _invalid = false, _loaded = false;
  String? _error;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  AcademyRecommendationWalkJob? get _job => _result?.job;
  @override
  void initState() {
    super.initState();
    _sub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _auto = false;
          _result = null;
          _buffer.clear();
          _loaded = false;
          _error = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _auto = false;
    _sub?.cancel();
    super.dispose();
  }

  Future<bool> _confirm(String text) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد العملية'),
                content: Text(text),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    return mounted && _same && ok == true;
  }

  Future<void> _start() async {
    final before = _job;
    if (before != null &&
        !await _confirm(
            'ستستبدل الجولة والنتائج المحفوظة السابقة وتبدأ من أول التسجيلات. احفظ الجولة المنتهية من خطة متابعتي إن أردت الاحتفاظ بها.')) {
      return;
    }
    if (!mounted || !_same || _job != before) return;
    await _run('start');
  }

  Future<void> _cancel() async {
    final before = _job;
    if (before == null ||
        !await _confirm(
            'إلغاء جولة المسح الحالية دون تغيير الدرجات أو التسجيلات؟')) {
      return;
    }
    if (!mounted || !_same || _job != before) return;
    await _run('cancel');
  }

  Future<void> _run(String action, {int count = 1}) async {
    if (_busy || !_same) return;
    setState(() {
      _busy = true;
      _auto = count > 1;
      _error = null;
    });
    try {
      final cloud = AcademyRecommendationWalkCloud(widget.institutionId, _uid!);
      for (var i = 0; i < count; i++) {
        if (!mounted || !_same || i > 0 && (!_auto || _job?.scanning != true)) {
          break;
        }
        final r = await cloud.request(action, _job);
        if (!mounted || !_same) return;
        setState(() {
          if (action == 'start' ||
              action == 'cancel' ||
              r.job?.id != _job?.id) {
            _buffer.clear();
          }
          _result = r;
          _loaded = true;
          _buffer.addAll(r.items);
        });
      }
    } catch (_) {
      if (mounted && _same) {
        setState(() {
          _loaded = false;
          _error =
              'تعذر تنفيذ الطلب أو تغيرت المهمة؛ حمّل الحالة المحفوظة مجددًا قبل المتابعة.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _auto = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('مسح توصياتي عبر التسجيلات')),
          body: !_same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      'يتابع المسح دليل الشعب والبرامج والدورات المعتمدة بالتتابع دون إدخال المعرفات. التوصيات تدريبية وليست درجات رسمية أو ذكاء اصطناعي خارجي.'),
                  OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      AcademySavedRecommendationsScreen(
                                          institutionId:
                                              widget.institutionId))),
                      icon: const Icon(Icons.bookmarks_outlined),
                      label: const Text('خطة متابعتي المحفوظة')),
                  OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      AcademyRecommendationAutomationScreen(
                                          institutionId:
                                              widget.institutionId))),
                      icon: const Icon(Icons.schedule),
                      label: const Text('التحكم بالتشغيل الخلفي')),
                  AcademyRecommendationWalkControls(
                      job: _loaded ? _job : null,
                      loaded: _loaded,
                      busy: _busy,
                      automatic: _auto,
                      onLoad: () => _run('get'),
                      onStart: _start,
                      onStep: () => _run('step'),
                      onBatch: () => _run('step', count: 5),
                      onPause: () => setState(() => _auto = false),
                      onCancel: _cancel),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null) Text(_error!),
                  if (_job != null) AcademyRecommendationWalkStatus(job: _job!),
                  if (_result != null)
                    AcademyRecommendationWalkResults(result: _result!),
                  AcademyRecommendationWalkBufferPanel(
                      buffer: _buffer,
                      busy: _busy,
                      onClear: () => setState(_buffer.clear))
                ])));
}
