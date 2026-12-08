import '../../app/widgets/academy_app_bar.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_course_cloud.dart';
import '../../core/academy/academy_lesson_cloud.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'academy_lesson_assets_screen.dart';
import 'academy_training_assignments_screen.dart';
import 'academy_practice_quizzes_screen.dart';
import 'academy_learning_activity_screen.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Published, read-only lesson material. No progress or enrollment is recorded.
class AcademyLessonDirectoryScreen extends StatefulWidget {
  const AcademyLessonDirectoryScreen(
      {super.key,
      required this.courseId,
      required this.courseTitle,
      required this.outline,
      required this.programId});

  final String courseId;
  final String programId;
  final String courseTitle;
  final List<Map<String, dynamic>> outline;

  @override
  State<AcademyLessonDirectoryScreen> createState() => _LessonDirectoryState();
}

class _LessonDirectoryState extends State<AcademyLessonDirectoryScreen> {
  static const _pageSize = 30;
  final _lessons = <Map<String, dynamic>>[];
  QueryDocumentSnapshot<Map<String, dynamic>>? _cursor;
  String? _studentCursor;
  String? _cohortId;
  String? _cohortTitle;
  String? _uid;
  String? _institution;
  String? _role;
  String? _error;
  bool _loading = false;
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  Future<void> _loadIdentity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول ببريد مؤكد');
      }
      final token = await user.getIdTokenResult();
      final institution = token.claims?['institutionId'];
      final role = token.claims?['role'];
      if (institution is! String ||
          institution.isEmpty ||
          !const {'student', 'teacher', 'admin'}.contains(role)) {
        throw StateError('لا توجد صلاحية مؤسسية لقراءة الدروس');
      }
      if (!mounted) return;
      setState(() {
        _uid = user.uid;
        _institution = institution;
        _role = role as String;
      });
      if (_role == 'student') {
        await _chooseCohort();
      } else {
        await _loadMore();
      }
    } catch (error) {
      if (mounted) setState(() => _error = describeError(error));
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore || _institution == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.uid != _uid || !user.emailVerified) {
        throw StateError('تغيّر الحساب، أعد فتح الدروس');
      }
      final token = await user.getIdTokenResult();
      if (token.claims?['institutionId'] != _institution) {
        throw StateError('تغيّرت المؤسسة، أعد فتح الدروس');
      }
      if (_role == 'student') {
        if (_cohortId == null) {
          throw StateError('اختر شعبة مسجلة ومعتمدة قبل قراءة الدروس');
        }
        // A Firestore query with hidden lessons would fail as rules are not filters.
        // This callable returns only currently accessible, published lessons.
        final result =
            await FirebaseFunctions.instanceFor(region: 'us-central1')
                .sessionCallable('academyUnitAvailability')
                .call({
          'action': 'studentDirectory',
          'institutionId': _institution,
          'courseId': widget.courseId,
          'cohortId': _cohortId,
          if (_studentCursor != null) 'cursor': _studentCursor,
        });
        final payload = Map<String, dynamic>.from(result.data as Map);
        final known = _lessons.map((r) => r['id']).toSet();
        final ids =
            widget.outline.map((u) => u['id']).whereType<String>().toSet();
        final valid = <Map<String, dynamic>>[];
        for (final raw in (payload['items'] as List? ?? [])) {
          if (raw is! Map) continue;
          final row = AcademyLessonCloud.publishedLesson(raw,
              courseId: widget.courseId,
              unitIds: ids,
              institutionId: _institution);
          if (row != null && known.add(row['id'] as String)) valid.add(row);
        }
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
        setState(() {
          _lessons.addAll(valid);
          _studentCursor = payload['nextCursor'] as String?;
          _hasMore = payload['hasMore'] == true;
        });
        return;
      }
      Query<Map<String, dynamic>> query = FirebaseFirestore.instance
          .collection('institutions')
          .doc(_institution!)
          .collection('academy_catalog')
          .where('parentId', isEqualTo: widget.courseId)
          .where('type', isEqualTo: 'lesson')
          .where('status', isEqualTo: 'published')
          .orderBy(FieldPath.documentId)
          .limit(_pageSize);
      if (_cursor != null) query = query.startAfterDocument(_cursor!);
      final page = await query.get(const GetOptions(source: Source.server));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
      final ids =
          widget.outline.map((unit) => unit['id']).whereType<String>().toSet();
      final known = _lessons.map((row) => row['id']).toSet();
      final valid = <Map<String, dynamic>>[];
      for (final doc in page.docs) {
        final lesson = AcademyLessonCloud.publishedLesson(doc.data(),
            courseId: widget.courseId,
            unitIds: ids,
            institutionId: _institution);
        if (lesson != null && lesson['id'] == doc.id && known.add(doc.id)) {
          valid.add(lesson);
        }
      }
      setState(() {
        _lessons.addAll(valid);
        if (page.docs.isNotEmpty) _cursor = page.docs.last;
        _hasMore = page.docs.length == _pageSize;
      });
    } catch (error) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر تحميل الدروس المنشورة: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chooseCohort() async {
    if (_loading || _institution == null) return;
    setState(() => _loading = true);
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyProgramAdmissions')
          .call({
        'action': 'registrationCohorts',
        'institutionId': _institution,
        'programId': widget.programId,
      });
      final payload = Map<String, dynamic>.from(result.data as Map);
      final options = (payload['items'] as List? ?? [])
          .whereType<Map>()
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
      if (!mounted) return;
      final selection = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialog) => SimpleDialog(
              title: const Text('اختر شعبة مسجلة ومعتمدة'),
              children: options.isEmpty
                  ? [
                      const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                              'لا توجد شعبة مسجلة؛ قبول البرنامج وحده لا يكفي.'))
                    ]
                  : options
                      .where((r) => r['id'] is String && r['title'] is String)
                      .map((r) => SimpleDialogOption(
                          onPressed: () => Navigator.pop(dialog, r),
                          child: Text(r['title'] as String)))
                      .toList()));
      if (selection != null && mounted) {
        setState(() {
          _cohortId = selection['id'] as String;
          _cohortTitle = selection['title'] as String;
          _studentCursor = null;
          _lessons.clear();
          _hasMore = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر اختيار الشعبة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (mounted && _cohortId != null) await _loadMore();
  }

  Widget _lessonCard(Map<String, dynamic> lesson) {
    final blocks = lesson['blocks'] as List<Map<String, String>>;
    final prerequisites = lesson['prerequisites'] as List<String>;
    return Card(
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          leading: Icon(Icons.play_lesson_outlined,
              color: AcademyProgramVisualIdentity.token(
                  context, AcademyProgramVisualIdentity.royalBlue)),
          title: Text('${lesson['sequence']}. ${lesson['title']}',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(
              'المدة المخططة ${AcademyCourseCloud.exactDuration(lesson['durationSeconds'] as int)}'),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          childrenPadding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
          children: [
            if ((lesson['description'] as String).isNotEmpty)
              Text(lesson['description'] as String),
            if (prerequisites.isNotEmpty)
              Text('الدروس السابقة الموصى بها: ${prerequisites.join('، ')}'),
            for (final block in blocks)
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${AcademyLessonCloud.labels[block['kind']] ?? ''} • ${block['title']}',
                            style: Theme.of(context).textTheme.titleSmall),
                        if (block['kind'] == 'text')
                          SelectableText(block['body'] ?? '')
                        else ...[
                          const Text(
                              'رابط خارجي للمطالعة؛ تحقّق من جهة المصدر قبل فتحه:'),
                          SelectableText(block['url'] ?? '',
                              style: TextStyle(
                                  color: AcademyProgramVisualIdentity.token(
                                      context,
                                      AcademyProgramVisualIdentity.royalBlue))),
                        ],
                      ])),
            const SizedBox(height: 14),
            OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => AcademyLessonAssetsScreen(
                            lessonId: lesson['id'] as String,
                            lessonTitle: lesson['title'] as String,
                            programId: widget.programId))),
                icon: const Icon(Icons.folder_shared_outlined),
                label: const Text('مرفقات الدرس المؤسسية المعتمدة')),
            OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => AcademyTrainingAssignmentsScreen(
                            lessonId: lesson['id'] as String,
                            lessonTitle: lesson['title'] as String,
                            programId: widget.programId))),
                icon: const Icon(Icons.assignment_outlined),
                label: const Text('الواجبات والتكليفات التدريبية')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => AcademyPracticeQuizzesScreen(
                            lessonId: lesson['id'] as String,
                            lessonTitle: lesson['title'] as String,
                            programId: widget.programId))),
                icon: const Icon(Icons.quiz_outlined),
                label: const Text('اختبارات قصيرة تدريبية (غير رسمية)')),
            if (_role == 'student') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => AcademyLearningActivityScreen(
                              lessonId: lesson['id'] as String,
                              lessonTitle: lesson['title'] as String,
                              programId: widget.programId))),
                  icon: const Icon(Icons.insights_outlined),
                  label: const Text('مركز نشاطي التدريبي (غير رسمي)')),
            ],
          ],
        ));
  }

  @override
  Widget build(BuildContext context) {
    final ordered = [..._lessons]..sort((a, b) {
        final unitA = widget.outline.indexWhere((u) => u['id'] == a['unitId']);
        final unitB = widget.outline.indexWhere((u) => u['id'] == b['unitId']);
        final byUnit = unitA.compareTo(unitB);
        return byUnit != 0
            ? byUnit
            : (a['sequence'] as int).compareTo(b['sequence'] as int);
      });
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
          appBar: AcademyAppBar(title: const Text('محتوى الدروس المنشورة')),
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
                          'المحتوى منشور بعد المراجعة الأكاديمية للمطالعة فقط. ترتيب الدروس ومددها تخطيطية؛ هذه الصفحة لا تثبت مشاهدة أو حضورًا أو إتمامًا أو نتيجة أو شهادة.'),
                      Text('الدروس المحمّلة: ${_lessons.length}'),
                      if (_role == 'student')
                        OutlinedButton.icon(
                            onPressed: _loading ? null : _chooseCohort,
                            icon: const Icon(Icons.how_to_reg_outlined),
                            label: Text(_cohortTitle == null
                                ? 'اختر الشعبة المعتمدة'
                                : 'الشعبة: $_cohortTitle')),
                    ])),
            if (_institution == null && _error == null)
              const LinearProgressIndicator(),
            if (_error != null)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16), child: Text(_error!))),
            for (final unit in widget.outline) ...[
              if (ordered.any((lesson) => lesson['unitId'] == unit['id'])) ...[
                const SizedBox(height: 16),
                Text(unit['title'] as String,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w900)),
                for (final lesson
                    in ordered.where((row) => row['unitId'] == unit['id']))
                  _lessonCard(lesson),
              ],
            ],
            if (_lessons.isEmpty && !_loading && _institution != null)
              const HorizonInlineEmpty(
                  'لا توجد دروس منشورة ضمن الصفحة المحمّلة.'),
            if (_loading) const LinearProgressIndicator(),
            if (_hasMore && _institution != null)
              OutlinedButton.icon(
                  onPressed: _loading ? null : _loadMore,
                  icon: const Icon(Icons.expand_more),
                  label: const Text('تحميل المزيد من الدروس المنشورة')),
          ]),
        ));
  }
}
