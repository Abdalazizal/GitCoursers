import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_course_cloud.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_lesson_directory_screen.dart';
import 'academy_course_progress_screen.dart';
import 'academy_participation_wallet_screen.dart';
import 'academy_learning_completion_screen.dart';
import 'academy_units_management_screen.dart';
import 'academy_lesson_studio_screen.dart';
import 'academy_competencies_screen.dart';
import 'academy_week_control_screen.dart';
import 'academy_unit_proof_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Published institutional course descriptions for one approved programme.
/// Read-only: no application, roster, LMS progress or certificate is created.
class AcademyCourseDirectoryScreen extends StatelessWidget {
  const AcademyCourseDirectoryScreen({
    super.key,
    required this.programId,
    required this.programTitle,
  });

  final String programId;
  final String programTitle;

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: _CourseDirectoryView(
            programId: programId, programTitle: programTitle),
      );
}

class _CourseDirectoryView extends StatefulWidget {
  const _CourseDirectoryView(
      {required this.programId, required this.programTitle});
  final String programId;
  final String programTitle;

  @override
  State<_CourseDirectoryView> createState() => _CourseDirectoryViewState();
}

class _CourseDirectoryViewState extends State<_CourseDirectoryView> {
  static const pageSize = 30;
  final _search = TextEditingController();
  final _courses = <Map<String, dynamic>>[];
  QueryDocumentSnapshot<Map<String, dynamic>>? _cursor;
  String? _studentCursor;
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

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadIdentity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول ببريد إلكتروني مؤكد');
      }
      final token = await user.getIdTokenResult();
      final institution = token.claims?['institutionId'];
      final role = token.claims?['role'];
      if (institution is! String ||
          institution.isEmpty ||
          !const {'student', 'teacher', 'admin'}.contains(role)) {
        throw StateError('لا توجد صلاحية مؤسسية لعرض الدورات');
      }
      if (!mounted) return;
      setState(() {
        _uid = user.uid;
        _institution = institution;
        _role = role as String;
      });
      await _loadMore();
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
        throw StateError('تغيّر الحساب؛ أعد فتح قائمة الدورات');
      }
      final token = await user.getIdTokenResult();
      if (token.claims?['institutionId'] != _institution) {
        throw StateError('تغيّرت المؤسسة؛ أعد فتح قائمة الدورات');
      }
      if (_role == 'student') {
        // The public-description callable redacts private unit titles. Firestore
        // cannot safely filter nested unit titles from a course document.
        final response =
            await FirebaseFunctions.instanceFor(region: 'us-central1')
                .sessionCallable('academyUnitAvailability')
                .call({
          'action': 'publicCourses',
          'institutionId': _institution,
          'programId': widget.programId,
          if (_studentCursor != null) 'cursor': _studentCursor,
        });
        final payload = Map<String, dynamic>.from(response.data as Map);
        final seen = _courses.map((row) => row['id']).toSet();
        final valid = <Map<String, dynamic>>[];
        for (final raw in (payload['items'] as List? ?? [])) {
          final row = AcademyCourseCloud.publishedCourse(raw,
              programId: widget.programId, institutionId: _institution);
          if (row != null && seen.add(row['id'])) valid.add(row);
        }
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
        setState(() {
          _courses.addAll(valid);
          _studentCursor = payload['nextCursor'] as String?;
          _hasMore = payload['hasMore'] == true;
        });
        return;
      }
      Query<Map<String, dynamic>> query = FirebaseFirestore.instance
          .collection('institutions')
          .doc(_institution!)
          .collection('academy_catalog')
          .where('parentId', isEqualTo: widget.programId)
          .where('type', isEqualTo: 'course')
          .where('status', isEqualTo: 'published')
          .orderBy(FieldPath.documentId)
          .limit(pageSize);
      if (_cursor != null) query = query.startAfterDocument(_cursor!);
      final page = await query.get(const GetOptions(source: Source.server));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
      final known = _courses.map((row) => row['id']).toSet();
      final valid = <Map<String, dynamic>>[];
      for (final document in page.docs) {
        final record = AcademyCourseCloud.publishedCourse(document.data(),
            programId: widget.programId, institutionId: _institution);
        if (record != null &&
            record['id'] == document.id &&
            known.add(document.id)) {
          valid.add(record);
        }
      }
      setState(() {
        _courses.addAll(valid);
        _cursor = page.docs.isEmpty ? _cursor : page.docs.last;
        _hasMore = page.docs.length == pageSize;
      });
    } catch (error) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر تحميل الدورات المنشورة: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _courseCard(Map<String, dynamic> row) {
    final outline = row['outline'] as List<Map<String, dynamic>>;
    final outcomes = row['outcomes'] as List<String>;
    final instructors = row['instructors'] as List<String>;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(Icons.menu_book_outlined,
            color: AcademyProgramVisualIdentity.token(
                context, AcademyProgramVisualIdentity.royalBlue)),
        title: Text('${row['title']} • ${row['code']}',
            style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: HorizonFlow(spacing: 6, runSpacing: 4, children: [
          HorizonInfoChip(
              label: Text(AcademyCourseCloud.levels[row['level']] ?? '—')),
          HorizonInfoChip(
              label:
                  Text(AcademyCourseCloud.deliveryModes[row['mode']] ?? '—')),
          HorizonInfoChip(label: Text('وحدات: ${outline.length}')),
          HorizonInfoChip(
              label: Text(
                  'المدة ${AcademyCourseCloud.exactDuration(row['seconds'] as int)}')),
        ]),
        childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((row['description'] as String).isNotEmpty)
            Text(row['description'] as String),
          Text('المدرّسون: ${instructors.join('، ')}'),
          Text(
              'نسبة الإتمام المخططة: ${row['completionPercent']}٪ (ليست نتيجة محققة)'),
          if ((row['requirements'] as String).isNotEmpty)
            Text('المتطلبات المعرفية: ${row['requirements']}'),
          const SizedBox(height: 8),
          Text('مخرجات التعلم', style: Theme.of(context).textTheme.titleMedium),
          for (final outcome in outcomes) Text('• $outcome'),
          const SizedBox(height: 8),
          Text('الوحدات المخططة',
              style: Theme.of(context).textTheme.titleMedium),
          for (var index = 0; index < outline.length; index++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('${index + 1}. ${outline[index]['title']}'),
              subtitle: Text(outline[index]['outcome'] as String),
              trailing: Text(AcademyCourseCloud.exactDuration(
                  outline[index]['durationSeconds'] as int)),
            ),
          if (_role == 'student' && outline.length > 1) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.lock_open_outlined),
              label: const Text('تحقق متطلبات فتح الوحدات الكبيرة'),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => AcademyUnitProofScreen(
                          courseId: row['id'] as String,
                          programId: widget.programId,
                          units: outline))),
            ),
          ],
          if (_role == 'student' || _role == 'admin') ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.verified_user_outlined),
              label: const Text('سجل إتمام الدورة المدقق'),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => AcademyLearningCompletionScreen(
                          courseId: row['id'] as String,
                          courseTitle: row['title'] as String,
                          programId: widget.programId))),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.insights_outlined),
            label: const Text('مركز تقدم الدورة والأنشطة التدريبية'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AcademyCourseProgressScreen(
                    courseId: row['id'] as String,
                    courseTitle: row['title'] as String,
                    programId: widget.programId))),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.psychology_alt_outlined),
            label: Text(_role == 'student'
                ? 'مهاراتي وكفاءاتي'
                : 'مركز قيادة المهارات والكفاءات'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AcademyCompetenciesScreen(
                    courseId: row['id'] as String,
                    courseTitle: row['title'] as String,
                    programId: widget.programId))),
          ),
          if (_role == 'teacher' || _role == 'admin') ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.dashboard_customize_outlined),
              label: const Text('مركز القيادة المؤسسي للدروس'),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => AcademyLessonStudioScreen(
                          courseId: row['id'] as String,
                          courseTitle: row['title'] as String,
                          programId: widget.programId))),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.view_module_outlined),
              label: const Text('مركز التحكم في وحدات الدورة'),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => AcademyUnitsManagementScreen(
                          initialCourseId: row['id'] as String))),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_view_week_outlined),
            label: Text(_role == 'student'
                ? 'أسابيع الدورة المعتمدة'
                : 'مركز القيادة الأسبوعية'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AcademyWeekControlScreen(
                    courseId: row['id'] as String,
                    courseTitle: row['title'] as String))),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.play_lesson_outlined),
            label: const Text('استعراض الدروس والمراجع المنشورة'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AcademyLessonDirectoryScreen(
                    courseId: row['id'] as String,
                    programId: widget.programId,
                    courseTitle: row['title'] as String,
                    outline: outline))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final search = _search.text.trim().toLowerCase();
    final visible = _courses
        .where((row) =>
            (row['title'] as String).toLowerCase().contains(search) ||
            (row['code'] as String).toLowerCase().contains(search))
        .toList();
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('دورات البرنامج المنشورة')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        HorizonPanel(
            padding: const EdgeInsets.all(20),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.programTitle,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              const Text(
                  'الدورات المعتمدة للنشر تحت هذا البرنامج فقط. خطط الوحدات ومددها بالثواني، ولا تعني هذه القائمة وجود مقعد محجوز أو تسجيل أكاديمي أو نتيجة أو شهادة.'),
              const SizedBox(height: 10),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText:
                          'ابحث في الدورات التي تم تحميلها بالاسم أو الرمز')),
            ])),
        const SizedBox(height: 12),
        if (_role == 'student' && _institution != null)
          OutlinedButton.icon(
              icon: const Icon(Icons.workspace_premium_outlined),
              label: const Text('محفظة إنجازاتي عبر دورات المؤسسة'),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => AcademyParticipationWalletScreen(
                          institutionId: _institution!)))),
        if (_institution == null && _error == null)
          const LinearProgressIndicator(),
        if (_error != null)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16), child: Text(_error!))),
        if (_institution != null && _courses.isEmpty && !_loading)
          const HorizonInlineEmpty('لا توجد دورات منشورة ضمن الصفحة المحمّلة.'),
        Text('المحمّل: ${_courses.length} • المطابق للبحث: ${visible.length}'),
        for (final course in visible) _courseCard(course),
        if (_loading) const LinearProgressIndicator(),
        if (_hasMore && _institution != null)
          OutlinedButton.icon(
              onPressed: _loading ? null : _loadMore,
              icon: const Icon(Icons.expand_more),
              label: const Text('تحميل المزيد من الدورات المنشورة')),
      ]),
    );
  }
}
