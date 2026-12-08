import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_course_cloud.dart';
import '../../core/academy/academy_lesson_cloud.dart';
import '../../core/academy/academy_program.dart';
import '../../core/security/academy_firebase.dart';
import 'academy_program_admissions_screen.dart';
import 'academy_department_enterprise_screen.dart';
import 'academy_lesson_assets_screen.dart';
import 'academy_units_management_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Server-authoritative workflow. This screen never writes to local curriculum
/// or directly to protected Firestore catalog documents.
class AcademyCloudGovernanceScreen extends StatefulWidget {
  const AcademyCloudGovernanceScreen({super.key, this.initialType = 'field'});
  final String initialType;
  @override
  State<AcademyCloudGovernanceScreen> createState() =>
      _AcademyCloudGovernanceScreenState();
}

class _AcademyCloudGovernanceScreenState
    extends State<AcademyCloudGovernanceScreen> {
  final _id = TextEditingController();
  final _title = TextEditingController();
  final _parent = TextEditingController();
  final _department = TextEditingController();
  final _description = TextEditingController();
  final _entry = TextEditingController();
  final _outcomes = TextEditingController();
  final _hours = TextEditingController();
  final _departmentCode = TextEditingController();
  final _academicOwner = TextEditingController();
  final _mission = TextEditingController();
  final _objectives = TextEditingController();
  final _capacity = TextEditingController(text: '0');
  final _reviewMonths = TextEditingController(text: '12');
  final _departmentColor = TextEditingController(text: '#234E70');
  final _keywords = TextEditingController();
  final _programInstructors = TextEditingController();
  final _programStart = TextEditingController();
  final _programEnd = TextEditingController();
  final _programDeadline = TextEditingController();
  final _programSeats = TextEditingController();
  final _programPercent = TextEditingController();
  final _programCertificate = TextEditingController();
  final _courseCode = TextEditingController();
  final _courseEntry = TextEditingController();
  final _courseOutcomes = TextEditingController();
  final _courseInstructors = TextEditingController();
  final _coursePercent = TextEditingController();
  final _courseOutline = TextEditingController();
  final _lessonUnit = TextEditingController();
  final _lessonSequence = TextEditingController();
  final _lessonDuration = TextEditingController();
  final _lessonPrerequisites = TextEditingController();
  final _lessonBlocks = TextEditingController();
  String _courseLevel = 'beginner';
  String _courseMode = 'self_paced';
  String _programMode = 'self_paced';
  String _language = 'ar';
  String _listType = 'all';
  String _listStatus = 'all';
  String _listSearch = '';
  static const _pageSize = 60;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _previousPages = [];
  QueryDocumentSnapshot<Map<String, dynamic>>? _pageAfter;
  String _level = 'beginner';
  String _deliveryMode = 'self_paced';
  String _kind = 'field';
  bool _busy = false;
  String? _message;
  String? _institution;
  String? _role;
  @override
  void initState() {
    super.initState();
    if (const [
      'field',
      'department',
      'discipline',
      'track',
      'program',
      'course',
      'lesson'
    ].contains(widget.initialType)) {
      _kind = widget.initialType;
      if (const ['program', 'course', 'lesson'].contains(_kind)) {
        _listType = _kind;
      }
    }
    _loadIdentity();
  }

  void _clearForm() {
    _id.clear();
    _title.clear();
    _parent.clear();
    _department.clear();
    _description.clear();
    _entry.clear();
    _outcomes.clear();
    _hours.clear();
    _departmentCode.clear();
    _academicOwner.clear();
    _mission.clear();
    _objectives.clear();
    _capacity.text = '0';
    _reviewMonths.text = '12';
    _departmentColor.text = '#234E70';
    _keywords.clear();
    _language = 'ar';
    _level = 'beginner';
    _deliveryMode = 'self_paced';
    _programInstructors.clear();
    _programStart.clear();
    _programEnd.clear();
    _programDeadline.clear();
    _programSeats.clear();
    _programPercent.clear();
    _programCertificate.clear();
    _programMode = 'self_paced';
    _courseCode.clear();
    _courseEntry.clear();
    _courseOutcomes.clear();
    _courseInstructors.clear();
    _coursePercent.clear();
    _courseOutline.clear();
    _courseLevel = 'beginner';
    _courseMode = 'self_paced';
    _lessonUnit.clear();
    _lessonSequence.clear();
    _lessonDuration.clear();
    _lessonPrerequisites.clear();
    _lessonBlocks.clear();
  }

  void _editRecord(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final row = doc.data();
    setState(() {
      _clearForm();
      _id.text = doc.id;
      _kind = row['type']?.toString() ?? 'field';
      _title.text = row['title']?.toString() ?? '';
      _description.text = row['description']?.toString() ?? '';
      _parent.text = row['parentId']?.toString() ?? '';
      _department.text = row['departmentId']?.toString() ?? '';
      if (_kind == 'department') {
        _departmentCode.text = row['departmentCode']?.toString() ?? '';
        _academicOwner.text = row['academicOwner']?.toString() ?? '';
        _mission.text = row['mission']?.toString() ?? '';
        _objectives.text =
            (row['learningObjectives'] as List?)?.join('\n') ?? '';
        _capacity.text = row['studentCapacity']?.toString() ?? '0';
        _reviewMonths.text = row['reviewCycleMonths']?.toString() ?? '12';
        _departmentColor.text = row['departmentColor']?.toString() ?? '#234E70';
        _keywords.text = (row['departmentKeywords'] as List?)?.join('، ') ?? '';
        if (const ['ar', 'en', 'bilingual'].contains(row['language'])) {
          _language = row['language'] as String;
        }
      }
      if (_kind == 'track') {
        _entry.text = row['entryRequirements']?.toString() ?? '';
        _outcomes.text = (row['learningOutcomes'] as List?)?.join('\n') ?? '';
        _hours.text = row['plannedHours']?.toString() ?? '';
        final level = row['level']?.toString();
        final mode = row['deliveryMode']?.toString();
        if (const ['beginner', 'intermediate', 'advanced'].contains(level)) {
          _level = level!;
        }
        if (const ['self_paced', 'blended', 'instructor_led'].contains(mode)) {
          _deliveryMode = mode!;
        }
      }
      if (_kind == 'program') {
        _programInstructors.text =
            (row['instructors'] as List?)?.join('، ') ?? '';
        _programStart.text = row['startDate']?.toString() ?? '';
        _programEnd.text = row['endDate']?.toString() ?? '';
        _programDeadline.text = row['enrollmentDeadline']?.toString() ?? '';
        _programSeats.text = row['seatCapacity']?.toString() ?? '';
        _programPercent.text = row['completionPercent']?.toString() ?? '';
        _programCertificate.text = row['certificateTitle']?.toString() ?? '';
        final mode = row['deliveryMode']?.toString();
        if (AcademyProgram.deliveryModes.containsKey(mode)) {
          _programMode = mode!;
        }
      }
      if (_kind == 'course') {
        _courseCode.text = row['courseCode']?.toString() ?? '';
        _courseEntry.text = row['entryRequirements']?.toString() ?? '';
        _courseOutcomes.text =
            (row['learningOutcomes'] as List?)?.join('\n') ?? '';
        _courseInstructors.text =
            (row['instructors'] as List?)?.join('، ') ?? '';
        _coursePercent.text = row['completionPercent']?.toString() ?? '';
        _courseOutline.text = AcademyCourseCloud.outlineText(row['outline']);
        if (AcademyCourseCloud.levels.containsKey(row['level'])) {
          _courseLevel = row['level'] as String;
        }
        if (AcademyCourseCloud.deliveryModes.containsKey(row['deliveryMode'])) {
          _courseMode = row['deliveryMode'] as String;
        }
      }
      if (_kind == 'lesson') {
        _lessonUnit.text = row['unitId']?.toString() ?? '';
        _lessonSequence.text = row['sequence']?.toString() ?? '';
        _lessonDuration.text = row['durationSeconds']?.toString() ?? '';
        _lessonPrerequisites.text =
            (row['prerequisites'] as List?)?.join('، ') ?? '';
        _lessonBlocks.text =
            AcademyLessonCloud.blocksText(row['contentBlocks']);
      }
      _message =
          'جُلب السجل ${doc.id} للمحرر. الحفظ ينشئ مراجعة جديدة عند الحاجة.';
    });
  }

  Future<void> _loadIdentity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل دخول ببريد مؤكد');
      }
      final token = await user.getIdTokenResult();
      if (!mounted) return;
      setState(() {
        _institution = token.claims?['institutionId']?.toString();
        _role = token.claims?['role']?.toString();
      });
    } catch (e) {
      if (mounted) setState(() => _message = describeError(e));
    }
  }

  CollectionReference<Map<String, dynamic>> get _catalog =>
      FirebaseFirestore.instance
          .collection('institutions')
          .doc(_institution!)
          .collection('academy_catalog');
  Future<void> _save() async {
    if (_institution == null || _institution!.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final recordId = _id.text.trim();
      if (!RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(recordId)) {
        throw StateError('المعرف غير صالح');
      }
      if (_kind == 'track' && int.tryParse(_hours.text.trim()) == null) {
        throw StateError(
            'حدد الساعات المخططة كعدد صحيح (0 للمسودة غير المكتملة)');
      }
      if (_kind == 'department' &&
          (int.tryParse(_capacity.text.trim()) == null ||
              int.tryParse(_reviewMonths.text.trim()) == null)) {
        throw StateError('أدخل السعة ودورية المراجعة كأعداد صحيحة');
      }
      if (_kind == 'program' &&
          (_programSeats.text.trim().isNotEmpty &&
                  int.tryParse(_programSeats.text.trim()) == null ||
              _programPercent.text.trim().isNotEmpty &&
                  int.tryParse(_programPercent.text.trim()) == null)) {
        throw StateError(
            'أدخل السعة ونسبة الإتمام كأعداد صحيحة أو اتركهما فارغين في المسودة');
      }
      if (_kind == 'course' &&
          _coursePercent.text.trim().isNotEmpty &&
          int.tryParse(_coursePercent.text.trim()) == null) {
        throw StateError('نسبة إتمام الدورة يجب أن تكون عددًا صحيحًا');
      }
      final courseOutline = _kind == 'course'
          ? AcademyCourseCloud.parseOutline(_courseOutline.text)
          : <Map<String, dynamic>>[];
      final lessonSequence = _kind == 'lesson'
          ? (_lessonSequence.text.trim().isEmpty
              ? 0
              : int.parse(_lessonSequence.text.trim()))
          : 0;
      final lessonDuration = _kind == 'lesson'
          ? (_lessonDuration.text.trim().isEmpty
              ? 0
              : int.parse(_lessonDuration.text.trim()))
          : 0;
      final lessonBlocks = _kind == 'lesson'
          ? AcademyLessonCloud.parseBlocks(_lessonBlocks.text)
          : <Map<String, dynamic>>[];
      final lessonPrerequisites = _kind == 'lesson'
          ? AcademyLessonCloud.parsePrerequisites(_lessonPrerequisites.text)
          : <String>[];
      final existing = await _catalog
          .doc(recordId)
          .get(const GetOptions(source: Source.server));
      final revision = (existing.data()?['revision'] as num?)?.toInt() ?? 0;
      await ensureAcademyAppCheck();
      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academySaveDraft')
          .call(<String, dynamic>{
        'institutionId': _institution,
        'recordId': recordId,
        'type': _kind,
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'parentId': _kind == 'field' ? null : _parent.text.trim(),
        if (_kind == 'discipline')
          'departmentId':
              _department.text.trim().isEmpty ? null : _department.text.trim(),
        if (_kind == 'department') ...{
          'departmentCode': _departmentCode.text.trim(),
          'academicOwner': _academicOwner.text.trim(),
          'mission': _mission.text.trim(),
          'learningObjectives': _objectives.text
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(),
          'studentCapacity': int.parse(_capacity.text.trim()),
          'reviewCycleMonths': int.parse(_reviewMonths.text.trim()),
          'language': _language,
          'departmentColor': _departmentColor.text.trim(),
          'departmentKeywords': _keywords.text
              .split(RegExp(r'[,،]'))
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(),
        },
        if (_kind == 'track') ...{
          'entryRequirements': _entry.text.trim(),
          'learningOutcomes': _outcomes.text
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(),
          'plannedHours': int.parse(_hours.text.trim()),
          'level': _level,
          'deliveryMode': _deliveryMode,
        },
        if (_kind == 'program') ...{
          'instructors': _programInstructors.text
              .split(RegExp(r'[,،\n]'))
              .map((name) => name.trim())
              .where((name) => name.isNotEmpty)
              .toList(),
          'deliveryMode': _programMode,
          'startDate': _programStart.text.trim(),
          'endDate': _programEnd.text.trim(),
          'enrollmentDeadline': _programDeadline.text.trim(),
          'seatCapacity': _programSeats.text.trim().isEmpty
              ? null
              : int.parse(_programSeats.text.trim()),
          'completionPercent': _programPercent.text.trim().isEmpty
              ? null
              : int.parse(_programPercent.text.trim()),
          'certificateTitle': _programCertificate.text.trim(),
        },
        if (_kind == 'course') ...{
          'courseCode': _courseCode.text.trim(),
          'entryRequirements': _courseEntry.text.trim(),
          'learningOutcomes': _courseOutcomes.text
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(),
          'instructors': _courseInstructors.text
              .split(RegExp(r'[,،\n]'))
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(),
          'level': _courseLevel,
          'deliveryMode': _courseMode,
          'completionPercent': _coursePercent.text.trim().isEmpty
              ? null
              : int.parse(_coursePercent.text.trim()),
          'outline': courseOutline,
        },
        if (_kind == 'lesson') ...{
          'unitId': _lessonUnit.text.trim(),
          'sequence': lessonSequence,
          'durationSeconds': lessonDuration,
          'prerequisites': lessonPrerequisites,
          'contentBlocks': lessonBlocks,
        },
        'expectedRevision': revision,
      });
      if (mounted) {
        setState(() =>
            _message = 'حُفظت المسودة على الخادم. راجع الحالة قبل المتابعة.');
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => _message = 'فشل الحفظ دون تعديل محلي: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decision(String id, int revision, String action) async {
    if (_busy || _institution == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ensureAcademyAppCheck();
      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyReview')
          .call(<String, dynamic>{
        'institutionId': _institution,
        'recordId': id,
        'expectedRevision': revision,
        'action': action,
      });
      if (mounted) setState(() => _message = 'تم تسجيل القرار على الخادم');
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'رفض الخادم القرار: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _id.dispose();
    _title.dispose();
    _parent.dispose();
    _department.dispose();
    _description.dispose();
    _entry.dispose();
    _outcomes.dispose();
    _hours.dispose();
    _departmentCode.dispose();
    _academicOwner.dispose();
    _mission.dispose();
    _objectives.dispose();
    _capacity.dispose();
    _reviewMonths.dispose();
    _departmentColor.dispose();
    _keywords.dispose();
    _programInstructors.dispose();
    _programStart.dispose();
    _programEnd.dispose();
    _programDeadline.dispose();
    _programSeats.dispose();
    _programPercent.dispose();
    _programCertificate.dispose();
    _courseCode.dispose();
    _courseEntry.dispose();
    _courseOutcomes.dispose();
    _courseInstructors.dispose();
    _coursePercent.dispose();
    _courseOutline.dispose();
    _lessonUnit.dispose();
    _lessonSequence.dispose();
    _lessonDuration.dispose();
    _lessonPrerequisites.dispose();
    _lessonBlocks.dispose();
    super.dispose();
  }

  Widget _programDate(TextEditingController controller, String label) {
    return TextField(
        inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
        controller: controller,
        decoration: InputDecoration(
          labelText: '$label (YYYY-MM-DD)',
          suffixIcon: IconButton(
              tooltip: 'اختيار $label',
              icon: const Icon(Icons.calendar_today_outlined),
              onPressed: _busy
                  ? null
                  : () async {
                      final candidate = DateTime.tryParse(controller.text);
                      final initial = candidate != null &&
                              !candidate.isBefore(DateTime(1900)) &&
                              !candidate.isAfter(DateTime(2200, 12, 31))
                          ? candidate
                          : DateTime.now();
                      final value = await showDatePicker(
                          context: context,
                          initialDate: initial,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2200, 12, 31));
                      if (value != null && mounted) {
                        controller.text =
                            '${value.year.toString().padLeft(4, '0')}-'
                            '${value.month.toString().padLeft(2, '0')}-'
                            '${value.day.toString().padLeft(2, '0')}';
                      }
                    }),
        ));
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final editor = _role == 'teacher' || _role == 'admin';
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('الحوكمة المؤسسية للمناهج والدورات')),
        body: _institution == null || _institution!.isEmpty
            ? Center(
                child:
                    Text(_message ?? 'لا توجد مؤسسة مصرح بها في بيانات الدخول'))
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text('المؤسسة: $_institution • الدور: ${_role ?? 'غير محدد'}'),
                OutlinedButton.icon(
                    icon: const Icon(Icons.account_tree_outlined),
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => AcademyDepartmentEnterpriseScreen(
                                institutionId: _institution!,
                                role: _role ?? 'teacher'))),
                    label: const Text(
                        'إدارة الأقسام المؤسسية: الكادر والخطط والشعب والتقويم والصلاحيات')),
                const Text(
                    'السجلات السحابية مستقلة عن المنهج المحلي؛ لا تتم مزامنة تلقائية. اعتماد البرامج والدورات والدروس يتيح وصف الخطة والمحتوى للمطالعة فقط، ولا ينشئ تسجيل طلاب أو درجات أو شهادات.'),
                OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                const AcademyProgramAdmissionsScreen())),
                    icon: const Icon(Icons.how_to_reg_outlined),
                    label: const Text(
                        'بوابة برامج المؤسسة: الطلبات والمقاعد وقائمة الانتظار')),
                if (editor) ...[
                  Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                          onPressed: _busy ? null : () => setState(_clearForm),
                          icon: const Icon(Icons.add_circle_outline),
                          label: const Text('سجل جديد'))),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: _id,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                          labelText: 'معرف السجل (لاتيني)')),
                  AcademyDropdown<String>(
                      value: _kind,
                      items: const [
                        DropdownMenuItem(value: 'field', child: Text('مجال')),
                        DropdownMenuItem(
                            value: 'department', child: Text('قسم تعليمي')),
                        DropdownMenuItem(
                            value: 'discipline', child: Text('تخصص')),
                        DropdownMenuItem(
                            value: 'track', child: Text('مسار تعليمي')),
                        DropdownMenuItem(
                            value: 'program', child: Text('برنامج تعليمي')),
                        DropdownMenuItem(
                            value: 'course', child: Text('دورة مؤسسية')),
                        DropdownMenuItem(
                            value: 'lesson', child: Text('درس ضمن دورة')),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) => setState(() {
                                _clearForm();
                                _kind = v!;
                              })),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: _title,
                      decoration: const InputDecoration(labelText: 'الاسم')),
                  if (_kind != 'field')
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _parent,
                        onSubmitted: (_) => setState(() {}),
                        decoration: InputDecoration(
                            labelText: _kind == 'lesson'
                                ? 'معرف الدورة المنشورة على الخادم'
                                : _kind == 'course'
                                    ? 'معرف البرنامج المنشور على الخادم'
                                    : _kind == 'program'
                                        ? 'معرف المسار المنشور على الخادم'
                                        : _kind == 'track'
                                            ? 'معرف التخصص المنشور على الخادم'
                                            : 'معرف المجال المنشور على الخادم')),
                  if (_kind != 'field')
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: _catalog
                            .where('type',
                                isEqualTo: _kind == 'lesson'
                                    ? 'course'
                                    : _kind == 'course'
                                        ? 'program'
                                        : _kind == 'program'
                                            ? 'track'
                                            : _kind == 'track'
                                                ? 'discipline'
                                                : 'field')
                            .limit(250)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Text(
                                'تعذر قراءة المستويات العليا: ${describeError(snapshot.error)}');
                          }
                          if (!snapshot.hasData) {
                            return const Text(
                                'جارٍ قراءة المستويات العليا المنشورة...');
                          }
                          final parents = snapshot.data!.docs
                              .where(
                                  (doc) => doc.data()['status'] == 'published')
                              .toList();
                          if (parents.isEmpty) {
                            return const HorizonInlineEmpty(
                                'لا توجد مستويات عليا منشورة. يجب اعتماد الأب أولاً.');
                          }
                          return Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final parent in parents.take(15))
                              ActionChip(
                                  label: Text(
                                      '${parent.data()['title'] ?? parent.id} (${parent.id})'),
                                  onPressed: _busy
                                      ? null
                                      : () => setState(
                                          () => _parent.text = parent.id)),
                            if (parents.length > 15)
                              Text(
                                  'تعرض 15 اختيارًا؛ أدخل معرف البقية في الحقل أعلاه.'),
                          ]);
                        }),
                  if (_kind == 'discipline') ...[
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _department,
                        decoration: const InputDecoration(
                            labelText:
                                'القسم التعليمي المرتبط بالتخصص (اختياري للتخصصات القديمة)')),
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                        stream: _catalog
                            .where('type', isEqualTo: 'department')
                            .limit(250)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Text(
                                'تعذر قراءة الأقسام: ${describeError(snapshot.error)}');
                          }
                          if (!snapshot.hasData) {
                            return const Text(
                                'جارٍ قراءة الأقسام التعليمية...');
                          }
                          final available = snapshot.data!.docs
                              .where((doc) =>
                                  doc.data()['status'] == 'published' &&
                                  doc.data()['parentId'] == _parent.text.trim())
                              .toList();
                          if (available.isEmpty) {
                            return const HorizonInlineEmpty(
                                'لا يوجد قسم منشور في المجال المحدد. الربط اختياري للتخصص القديم.');
                          }
                          return Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final item in available.take(15))
                              ActionChip(
                                  label: Text(
                                      '${item.data()['title'] ?? item.id} (${item.id})'),
                                  onPressed: _busy
                                      ? null
                                      : () => setState(
                                          () => _department.text = item.id)),
                          ]);
                        }),
                  ],
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.long)
                      ],
                      controller: _description,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'الوصف')),
                  if (_kind == 'department') ...[
                    const Text(
                        'الملف الأكاديمي للقسم: يسمح بحفظ مسودة ناقصة، ولا يعتمدها الخادم قبل اكتمال الرمز والمسؤول والرسالة والأهداف.'),
                    TextField(
                        controller: _departmentCode,
                        maxLength: 32,
                        decoration: const InputDecoration(
                            labelText: 'رمز القسم (فريد داخل المجال)')),
                    TextField(
                        controller: _academicOwner,
                        maxLength: 180,
                        decoration: const InputDecoration(
                            labelText: 'المسؤول الأكاديمي')),
                    TextField(
                        controller: _mission,
                        maxLength: 2000,
                        maxLines: 3,
                        decoration:
                            const InputDecoration(labelText: 'رسالة القسم')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _objectives,
                        maxLines: 4,
                        decoration: const InputDecoration(
                            labelText:
                                'الأهداف التعليمية (حتى 12؛ هدف في كل سطر)')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _capacity,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'الطاقة الاستيعابية التخطيطية')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _reviewMonths,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'المراجعة الدورية (1–36 شهرًا)')),
                    AcademyDropdownFormField<String>(
                        isExpanded: true,
                        initialValue: _language,
                        decoration:
                            const InputDecoration(labelText: 'لغة التدريس'),
                        items: const [
                          DropdownMenuItem(value: 'ar', child: Text('العربية')),
                          DropdownMenuItem(
                              value: 'en', child: Text('الإنجليزية')),
                          DropdownMenuItem(
                              value: 'bilingual', child: Text('ثنائي اللغة')),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _language = v ?? 'ar')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _departmentColor,
                        decoration: const InputDecoration(
                            labelText: 'لون هوية القسم (#RRGGBB)')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _keywords,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText: 'الكلمات المفتاحية (حتى 20، بفواصل)')),
                  ],
                  if (_kind == 'track') ...[
                    const Text(
                        'الملف الأكاديمي للمسار: يمكن حفظ مسودة ناقصة، لكن لا يمكن اعتمادها قبل إكمال جميع المتطلبات.'),
                    TextField(
                        controller: _entry,
                        maxLength: 2000,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText: 'متطلبات الدخول إلى المسار')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _outcomes,
                        maxLines: 4,
                        decoration: const InputDecoration(
                            labelText:
                                'مخرجات التعلم (سطر لكل مخرج، 12 حد أقصى)')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _hours,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText:
                                'الساعات المخططة (1–2000 عند الاعتماد)')),
                    AcademyDropdownFormField<String>(
                        isExpanded: true,
                        key: ValueKey('level-$_level'),
                        initialValue: _level,
                        decoration: const InputDecoration(labelText: 'المستوى'),
                        items: const [
                          DropdownMenuItem(
                              value: 'beginner', child: Text('مبتدئ')),
                          DropdownMenuItem(
                              value: 'intermediate', child: Text('متوسط')),
                          DropdownMenuItem(
                              value: 'advanced', child: Text('متقدم')),
                        ],
                        onChanged:
                            _busy ? null : (v) => setState(() => _level = v!)),
                    AcademyDropdownFormField<String>(
                        isExpanded: true,
                        key: ValueKey('mode-$_deliveryMode'),
                        initialValue: _deliveryMode,
                        decoration: const InputDecoration(
                            labelText: 'أسلوب تقديم المسار'),
                        items: const [
                          DropdownMenuItem(
                              value: 'self_paced', child: Text('تعلم ذاتي')),
                          DropdownMenuItem(
                              value: 'blended', child: Text('مدمج')),
                          DropdownMenuItem(
                              value: 'instructor_led',
                              child: Text('بإشراف مدرب')),
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _deliveryMode = v!)),
                  ],
                  if (_kind == 'program') ...[
                    const Text(
                        'اعتماد وصف البرنامج يتطلب مسارًا معتمدًا، ومدرّسًا واحدًا على الأقل، ونمط تقديم وتواريخ صحيحة ونسبة إتمام. لا يُحجز أي مقعد من هذه الشاشة.'),
                    const Text(
                        'لفتح طلبات الالتحاق في البوابة يجب تحديد سعة مقاعد صحيحة واعتماد البرنامج. إذا كانت له طلبات نشطة فلن يسمح الخادم بإلغاء نشره عبر تحرير مسودة جديدة.'),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _programInstructors,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText: 'المدرّسون (مفصولون بفواصل، حتى 10)')),
                    AcademyDropdownFormField<String>(
                        isExpanded: true,
                        initialValue: _programMode,
                        decoration:
                            const InputDecoration(labelText: 'نمط التقديم'),
                        items: [
                          for (final option
                              in AcademyProgram.deliveryModes.entries)
                            DropdownMenuItem(
                                value: option.key, child: Text(option.value))
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(
                                () => _programMode = v ?? 'self_paced')),
                    _programDate(_programStart, 'بداية البرنامج'),
                    _programDate(_programEnd, 'نهاية البرنامج'),
                    _programDate(_programDeadline, 'آخر موعد لطلب الالتحاق'),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _programSeats,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'المقاعد المخططة (اختياري، 1–100000)')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _programPercent,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText:
                                'نسبة الإتمام المطلوبة (1–100 عند الاعتماد)')),
                    TextField(
                        controller: _programCertificate,
                        maxLength: 120,
                        decoration: const InputDecoration(
                            labelText:
                                'عنوان الشهادة المقترحة (لا يصدر شهادة)')),
                  ],
                  if (_kind == 'course') ...[
                    const Text(
                        'الدورة تابعة لبرنامج منشور. يمكن حفظ مسودة ناقصة، أما الاعتماد فيتطلب رمزًا ومخرجات تعلم ومدرّسًا ومستوى ونمط تقديم ونسبة إتمام ووحدة واحدة على الأقل.'),
                    const Text(
                        'تُراجع الدورة وتعتمد من شخص مختلف عن منشئها. هذا وصف أكاديمي للمنهج فقط، ولا يُنشئ تسجيلًا أو تقدمًا تعليميًا معتمدًا أو شهادة.'),
                    TextField(
                        controller: _courseCode,
                        maxLength: 32,
                        decoration: const InputDecoration(
                            labelText:
                                'رمز الدورة (لاتيني، فريد داخل البرنامج)')),
                    TextField(
                        controller: _courseEntry,
                        maxLength: 2000,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText: 'متطلبات الالتحاق المعرفية')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _courseOutcomes,
                        maxLines: 4,
                        decoration: const InputDecoration(
                            labelText:
                                'مخرجات التعلم (مخرج في كل سطر، حتى 12)')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _courseInstructors,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText: 'المدرّسون (بفواصل، حتى 10)')),
                    AcademyDropdownFormField<String>(
                        isExpanded: true,
                        key: ValueKey('course-level-$_courseLevel'),
                        initialValue: _courseLevel,
                        decoration:
                            const InputDecoration(labelText: 'مستوى الدورة'),
                        items: [
                          for (final option
                              in AcademyCourseCloud.levels.entries)
                            DropdownMenuItem(
                                value: option.key, child: Text(option.value))
                        ],
                        onChanged: _busy
                            ? null
                            : (v) =>
                                setState(() => _courseLevel = v ?? 'beginner')),
                    AcademyDropdownFormField<String>(
                        isExpanded: true,
                        key: ValueKey('course-mode-$_courseMode'),
                        initialValue: _courseMode,
                        decoration: const InputDecoration(
                            labelText: 'نمط تقديم الدورة'),
                        items: [
                          for (final option
                              in AcademyCourseCloud.deliveryModes.entries)
                            DropdownMenuItem(
                                value: option.key, child: Text(option.value))
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(
                                () => _courseMode = v ?? 'self_paced')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _coursePercent,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText:
                                'نسبة الإتمام المطلوبة (1–100 عند الاعتماد)')),
                    const Text(
                        'الخطة: سطر لكل وحدة بتنسيق «unit_1 | عنوان الوحدة | مخرج الوحدة | 3601». المدة تُحفظ بالثواني دون تقريب؛ 100 وحدة و864000 ثانية إجمالًا كحد أقصى.'),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _courseOutline,
                        minLines: 4,
                        maxLines: 10,
                        decoration: const InputDecoration(
                            labelText: 'وحدات الدورة بالثواني',
                            hintText: 'unit_1 | مقدمة | يفهم المبادئ | 3601')),
                  ],
                  if (_kind == 'lesson') ...[
                    const Text(
                        'الدرس تابع لدورة منشورة ووحدة موجودة في خطتها. يراجع الخادم كل مستوى من سلسلة الاعتماد، ثم يراجع مدرس آخر/مسؤول إداري المحتوى قبل نشره.'),
                    if (RegExp(r'^[A-Za-z0-9_-]{1,120}$')
                        .hasMatch(_id.text.trim()))
                      OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) => AcademyLessonAssetsScreen(
                                          lessonId: _id.text.trim(),
                                          lessonTitle:
                                              _title.text.trim().isEmpty
                                                  ? 'درس مؤسسي'
                                                  : _title.text.trim()))),
                          icon: const Icon(Icons.attach_file_outlined),
                          label: const Text(
                              'مكتبة مرفقات هذا الدرس: رفع ومراجعة ونشر')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _lessonUnit,
                        decoration: const InputDecoration(
                            labelText:
                                'معرف الوحدة من خطة الدورة (مثل unit_1)')),
                    StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                        stream: _parent.text.trim().isEmpty
                            ? null
                            : _catalog.doc(_parent.text.trim()).snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return Text(
                                'تعذر قراءة وحدات الدورة: ${describeError(snapshot.error)}');
                          }
                          final row = snapshot.data?.data();
                          if (row?['type'] != 'course' ||
                              row?['status'] != 'published') {
                            return const Text(
                                'أدخل معرف دورة منشورة لاختيار الوحدة.');
                          }
                          final units = row?['outline'];
                          if (units is! List) {
                            return const Text('لا توجد وحدات في خطة الدورة.');
                          }
                          return Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final unit in units.whereType<Map>().take(100))
                              if (unit['id'] is String)
                                ActionChip(
                                    label: Text(
                                        '${unit['title'] ?? unit['id']} (${unit['id']})'),
                                    onPressed: _busy
                                        ? null
                                        : () => setState(() => _lessonUnit
                                            .text = unit['id'] as String)),
                          ]);
                        }),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _lessonSequence,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText:
                                'ترتيب الدرس داخل الوحدة (1–100 عند الاعتماد)')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: _lessonDuration,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText:
                                'المدة التخطيطية بالثواني (1–86400 عند الاعتماد)')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _lessonPrerequisites,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText:
                                'معرفات دروس سابقة منشورة من الوحدة نفسها (حتى 8؛ بفواصل)')),
                    const Text(
                        'قطع المحتوى: كل سطر بنمط «text | عنوان | الشرح» أو «video | عنوان | https://example.org/video» أو «file | عنوان | HTTPS» أو «link | عنوان | HTTPS». 20 قطعة كحد أقصى. الروابط خارجية؛ رفع الملفات يتم بشكل مستقل في مكتبة مرفقات الدرس.'),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: _lessonBlocks,
                        minLines: 4,
                        maxLines: 10,
                        decoration: const InputDecoration(
                            labelText: 'محتوى الدرس ومراجعه',
                            hintText:
                                'text | مقدمة | يشرح المعلم الفكرة الأساسية')),
                    const Text(
                        'نشر الدرس لا يسجل مشاهدة أو إنجازًا أو درجات. لا يمكن إعادة درس منشور إلى المسودة إن كانت هناك دروس منشورة تعتمد عليه.'),
                  ],
                  FilledButton(
                      onPressed: _busy ? null : _save,
                      child: const Text('حفظ مسودة خادمية')),
                ],
                if (_message != null) Text(_message!),
                const Divider(),
                if (editor)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.view_module_outlined),
                    label: const Text(
                        'التحكم الكامل بوحدات الدورات ومراجعة التعديلات'),
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => AcademyUnitsManagementScreen(
                                initialCourseId: _kind == 'course' &&
                                        _id.text.trim().isNotEmpty
                                    ? _id.text.trim()
                                    : null))),
                  ),
                const Text('السجلات والقرارات الخادمية'),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  SizedBox(
                      width: 180,
                      child: AcademyDropdownFormField<String>(
                          isExpanded: true,
                          initialValue: _listType,
                          decoration:
                              const InputDecoration(labelText: 'نوع السجل'),
                          items: const [
                            DropdownMenuItem(value: 'all', child: Text('الكل')),
                            DropdownMenuItem(
                                value: 'field', child: Text('مجال')),
                            DropdownMenuItem(
                                value: 'department', child: Text('قسم تعليمي')),
                            DropdownMenuItem(
                                value: 'discipline', child: Text('تخصص')),
                            DropdownMenuItem(
                                value: 'track', child: Text('مسار')),
                            DropdownMenuItem(
                                value: 'program', child: Text('برنامج')),
                            DropdownMenuItem(
                                value: 'course', child: Text('دورة')),
                            DropdownMenuItem(
                                value: 'lesson', child: Text('درس')),
                          ],
                          onChanged: (v) =>
                              setState(() => _listType = v ?? 'all'))),
                  SizedBox(
                      width: 175,
                      child: AcademyDropdownFormField<String>(
                          isExpanded: true,
                          initialValue: _listStatus,
                          decoration:
                              const InputDecoration(labelText: 'حالة القرار'),
                          items: const [
                            DropdownMenuItem(value: 'all', child: Text('الكل')),
                            DropdownMenuItem(
                                value: 'draft', child: Text('مسودة')),
                            DropdownMenuItem(
                                value: 'submitted',
                                child: Text('قيد المراجعة')),
                            DropdownMenuItem(
                                value: 'published', child: Text('منشور')),
                          ],
                          onChanged: (v) =>
                              setState(() => _listStatus = v ?? 'all'))),
                ]),
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    onChanged: (v) =>
                        setState(() => _listSearch = v.trim().toLowerCase()),
                    decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText:
                            'بحث في العنوان أو المعرف (داخل الصفحة الحالية)')),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: (_pageAfter == null
                          ? _catalog
                              .orderBy(FieldPath.documentId)
                              .limit(_pageSize)
                          : _catalog
                              .orderBy(FieldPath.documentId)
                              .startAfterDocument(_pageAfter!)
                              .limit(_pageSize))
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text(
                          'تعذر قراءة السجلات: ${describeError(snapshot.error)}');
                    }
                    if (!snapshot.hasData) {
                      return const LinearProgressIndicator();
                    }
                    final docs = snapshot.data!.docs.where((doc) {
                      final row = doc.data();
                      if (_listType != 'all' && row['type'] != _listType) {
                        return false;
                      }
                      if (_listStatus != 'all' &&
                          row['status'] != _listStatus) {
                        return false;
                      }
                      return _listSearch.isEmpty ||
                          doc.id.toLowerCase().contains(_listSearch) ||
                          (row['title']?.toString().toLowerCase() ?? '')
                              .contains(_listSearch);
                    }).toList();
                    if (snapshot.data!.docs.isEmpty) {
                      return Column(children: [
                        const HorizonInlineEmpty(
                            'لا توجد سجلات في هذه الصفحة.'),
                        if (_pageAfter != null)
                          TextButton(
                              onPressed: () => setState(() {
                                    _pageAfter = _previousPages.isEmpty
                                        ? null
                                        : _previousPages.removeLast();
                                  }),
                              child: const Text('العودة للصفحة السابقة')),
                      ]);
                    }
                    return Column(children: [
                      Text(
                          'الصفحة ${_previousPages.length + 1} • النتائج المطابقة هنا ${docs.length} • البحث والفرز المعروضان ضمن هذه الصفحة فقط'),
                      if (docs.isEmpty)
                        const HorizonInlineEmpty(
                            'لا توجد عناصر مطابقة لهذه التصفية؛ جرّب صفحة أخرى.'),
                      for (final doc in docs)
                        Builder(builder: (context) {
                          final row = doc.data();
                          final status = row['status']?.toString() ?? 'draft';
                          final revision =
                              (row['revision'] as num?)?.toInt() ?? 0;
                          return Card(
                              child: ListTile(
                            title: Text(row['title']?.toString() ?? doc.id),
                            subtitle: Text(
                                '${row['type']} • $status • المراجعة $revision'
                                '${row['parentId'] == null ? '' : ' • الأب: ${row['parentId']}'}'
                                '${row['departmentId'] == null ? '' : ' • القسم: ${row['departmentId']}'}'
                                '${row['type'] == 'track' ? ' • ${row['plannedHours'] ?? 0} ساعة مخططة' : ''}'
                                '${row['type'] == 'program' ? ' • ${AcademyProgram.deliveryModes[row['deliveryMode']] ?? 'غير محدد'} • مقاعد مخططة: ${row['seatCapacity'] ?? 'غير محددة'} • آخر موعد للطلب: ${row['enrollmentDeadline']?.toString().isNotEmpty == true ? row['enrollmentDeadline'] : 'غير محدد'}' : ''}'
                                '${row['type'] == 'course' ? ' • الرمز: ${row['courseCode'] ?? '—'} • ${AcademyCourseCloud.exactDuration((row['plannedSeconds'] as num?)?.toInt() ?? 0)} • وحدات: ${(row['outline'] as List?)?.length ?? 0}' : ''}'
                                '${row['type'] == 'lesson' ? ' • الوحدة: ${row['unitId'] ?? '—'} • الترتيب: ${row['sequence'] ?? 0} • ${AcademyCourseCloud.exactDuration((row['durationSeconds'] as num?)?.toInt() ?? 0)}' : ''}'),
                            isThreeLine: true,
                            trailing: editor
                                ? PopupMenuButton<String>(
                                    tooltip: 'إجراءات السجل',
                                    enabled: !_busy,
                                    onSelected: (action) {
                                      if (action == 'edit') {
                                        _editRecord(doc);
                                        return;
                                      }
                                      if (action == 'units' &&
                                          row['type'] == 'course') {
                                        Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    AcademyUnitsManagementScreen(
                                                        initialCourseId:
                                                            doc.id)));
                                        return;
                                      }
                                      if (action == 'assets' &&
                                          row['type'] == 'lesson') {
                                        Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    AcademyLessonAssetsScreen(
                                                        lessonId: doc.id,
                                                        lessonTitle: row[
                                                                    'title']
                                                                ?.toString() ??
                                                            doc.id)));
                                        return;
                                      }
                                      _decision(doc.id, revision, action);
                                    },
                                    itemBuilder: (context) => [
                                          const PopupMenuItem(
                                              value: 'edit',
                                              child: Text('فتح في المحرر')),
                                          if (row['type'] == 'course')
                                            const PopupMenuItem(
                                                value: 'units',
                                                child: Text(
                                                    'إدارة الوحدات كاملة')),
                                          if (row['type'] == 'lesson')
                                            const PopupMenuItem(
                                                value: 'assets',
                                                child: Text('مرفقات الدرس')),
                                          if (status == 'draft')
                                            const PopupMenuItem(
                                                value: 'submit',
                                                child: Text('إرسال للمراجعة')),
                                          if (_role == 'admin' &&
                                              status == 'submitted') ...const [
                                            PopupMenuItem(
                                                value: 'approve',
                                                child: Text('اعتماد')),
                                            PopupMenuItem(
                                                value: 'reject',
                                                child:
                                                    Text('رفض وإعادة للمسودة')),
                                          ],
                                        ])
                                : null,
                          ));
                        }),
                      HorizonFlow(spacing: 12, children: [
                        TextButton.icon(
                            onPressed: _pageAfter == null
                                ? null
                                : () => setState(() {
                                      _pageAfter = _previousPages.isEmpty
                                          ? null
                                          : _previousPages.removeLast();
                                    }),
                            icon: const Icon(Icons.chevron_right),
                            label: const Text('السابق')),
                        TextButton.icon(
                            onPressed: snapshot.data!.docs.length < _pageSize
                                ? null
                                : () => setState(() {
                                      if (_pageAfter != null) {
                                        _previousPages.add(_pageAfter!);
                                      }
                                      _pageAfter = snapshot.data!.docs.last;
                                    }),
                            icon: const Icon(Icons.chevron_left),
                            label: const Text('التالي')),
                      ]),
                    ]);
                  },
                ),
              ]));
  }
}
