import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Transfers require an independently approved, server-verified transaction.
/// The UI does not write directly to academy_catalog or transfer records.
class AcademyUnitLessonTransfersScreen extends StatefulWidget {
  const AcademyUnitLessonTransfersScreen({super.key, required this.courseId});
  final String courseId;
  @override
  State<AcademyUnitLessonTransfersScreen> createState() =>
      _AcademyUnitLessonTransfersScreenState();
}

class _AcademyUnitLessonTransfersScreenState
    extends State<AcademyUnitLessonTransfersScreen> {
  final _reason = TextEditingController();
  final _sequence = TextEditingController(text: '1');
  String? _institution, _role, _userId, _selectedLesson, _target;
  Map<String, dynamic>? _course;
  List<Map<String, dynamic>> _lessons = [];
  List<Map<String, dynamic>> _requests = [];
  bool _busy = false, _truncated = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
    _sequence.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> payload) async {
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyUnitLessonMove')
        .call(<String, dynamic>{
      'institutionId': _institution,
      'courseId': widget.courseId,
      ...payload,
    });
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول ببريد مؤكد');
      }
      final identity = await user.getIdTokenResult();
      final role = identity.claims?['role'];
      final institution = identity.claims?['institutionId'];
      if (!const {'teacher', 'admin'}.contains(role) ||
          institution is! String ||
          institution.isEmpty) {
        throw StateError('التحكم في نقل الدروس مخصص للمعلم والإدارة');
      }
      _institution = institution;
      _role = role as String;
      _userId = user.uid;
      final catalog = FirebaseFirestore.instance
          .collection('institutions')
          .doc(institution)
          .collection('academy_catalog');
      final courseDoc = await catalog
          .doc(widget.courseId)
          .get(const GetOptions(source: Source.server));
      final course = courseDoc.data();
      if (course == null ||
          course['type'] != 'course' ||
          course['recordId'] != widget.courseId ||
          course['status'] != 'published' ||
          course['institutionId'] != institution ||
          course['outline'] is! List) {
        throw StateError('يلزم أن تكون الدورة منشورة وصالحة لإدارة نقل الدروس');
      }
      final page = await catalog
          .where('parentId', isEqualTo: widget.courseId)
          .limit(301)
          .get(const GetOptions(source: Source.server));
      final lessons = <Map<String, dynamic>>[];
      for (final doc in page.docs) {
        final item = doc.data();
        if (item['type'] == 'lesson' &&
            item['institutionId'] == institution &&
            const {'draft', 'published'}.contains(item['status']) &&
            item['sequence'] is int &&
            item['unitId'] is String) {
          lessons.add({...item, 'recordId': doc.id});
        }
      }
      _course = course;
      final responses = await _call({'action': 'list'});
      final requests = <Map<String, dynamic>>[];
      for (final item in (responses['items'] as List? ?? [])) {
        if (item is Map) requests.add(Map<String, dynamic>.from(item));
      }
      if (!mounted) return;
      setState(() {
        _course = course;
        _lessons = lessons;
        _requests = requests;
        _truncated = page.docs.length > 300 || responses['truncated'] == true;
        if (!_lessons.any((item) => item['recordId'] == _selectedLesson)) {
          _selectedLesson = null;
        }
        if (!_units.any((item) => item['id'] == _target)) _target = null;
        _notice = 'تم تحميل بيانات الدورة والطلبات من الخادم.';
      });
    } catch (error) {
      if (mounted) {
        setState(
            () => _notice = 'تعذر تحميل البيانات: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Map<String, dynamic>> get _units {
    final raw = _course?['outline'];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Map<String, dynamic>? get _lesson {
    for (final row in _lessons) {
      if (row['recordId'] == _selectedLesson) return row;
    }
    return null;
  }

  Future<void> _propose() async {
    final lesson = _lesson;
    if (_busy || lesson == null || _target == null || _course == null) return;
    final nextSequence = int.tryParse(_sequence.text.trim());
    if (nextSequence == null ||
        nextSequence < 1 ||
        nextSequence > 100 ||
        _reason.text.trim().length < 5) {
      setState(() =>
          _notice = 'أدخل موضعًا من 1 إلى 100 وسببًا من 5 أحرف على الأقل.');
      return;
    }
    if (_lessons.any((other) =>
        other['recordId'] != _selectedLesson &&
        other['unitId'] == _target &&
        other['sequence'] == nextSequence)) {
      setState(() => _notice = 'موضع الدرس مستخدم بالفعل في الوحدة المستهدفة.');
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final response = await _call({
        'action': 'propose',
        'lessonId': _selectedLesson,
        'expectedLessonRevision': lesson['revision'],
        'expectedCourseRevision': _course!['revision'],
        'toUnitId': _target,
        'toSequence': nextSequence,
        'reason': _reason.text.trim(),
      });
      if (!mounted) return;
      _reason.clear();
      setState(() =>
          _notice = 'تم إرسال طلب النقل للمراجعة: ${response['requestId']}.');
    } catch (error) {
      if (mounted) {
        setState(
            () => _notice = 'تعذر إرسال طلب النقل: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  Future<void> _decision(Map<String, dynamic> request, String action) async {
    if (_busy) return;
    String reason = '';
    if (action == 'approve') {
      final ok = await showSettledDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('اعتماد نقل الدرس'),
                content: const Text(
                    'سيُنقل الدرس إلى وحدة أخرى مع الاحتفاظ بمعرّفه، '
                    'وتغيير مراجعة الدرس وإعادة تقييم أدلة الإتمام السابقة. '
                    'لا يمكن النقل عند وجود متطلبات سابقة أو دروس تعتمد على هذا الدرس.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('اعتماد مستقل')),
                ],
              ));
      if (ok != true || !mounted) return;
    }
    if (action == 'reject') {
      final controller = TextEditingController();
      try {
        final result = await showSettledDialog<String>(
            context: context,
            builder: (context) => DiscardChangesGuard(
                controllers: [controller],
                child: AlertDialog(
                  title: const Text('سبب رفض النقل'),
                  content: TextField(
                      controller: controller,
                      maxLength: 500,
                      decoration: const InputDecoration(labelText: 'سبب الرفض'),
                      maxLines: 3),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(context, controller.text.trim()),
                        child: const Text('رفض الطلب')),
                  ],
                )));
        if (result == null || result.length < 5 || !mounted) return;
        reason = result;
      } finally {
        controller.dispose();
      }
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await _call({
        'action': action,
        'requestId': request['requestId'],
        'expectedRevision': request['revision'],
        if (action == 'reject') 'decisionReason': reason,
      });
      if (mounted) {
        setState(() => _notice = 'تم تنفيذ قرار $action وحفظ سجل التدقيق.');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _notice = 'تعذر تنفيذ القرار: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('نقل الدروس بين الوحدات'),
              actions: [
                IconButton(
                    onPressed: _busy ? null : _load,
                    icon: const Icon(Icons.refresh),
                    tooltip: 'تحديث من الخادم'),
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'نقل مدقّق بإذن المعلم واعتماد الإدارة، دون فقدان ملف الدرس أو أنشطته.'),
            if (_busy) const LinearProgressIndicator(),
            if (_notice != null)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(_notice!)),
            if (_course != null) ...[
              Text(_course!['title']?.toString() ?? widget.courseId,
                  style: Theme.of(context).textTheme.titleLarge),
              if (_truncated)
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('النتائج أكبر من حد القراءة الآمن. '
                            'سيمنع الخادم اعتماد النقل قبل فحص جميع الروابط المطلوبة.'))),
              AcademyDropdownFormField<String>(
                  initialValue: _selectedLesson,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'اختر الدرس المطلوب نقله'),
                  items: [
                    for (final row in _lessons)
                      DropdownMenuItem(
                          value: row['recordId'] as String,
                          child: Text(
                              '${row['title'] ?? row['recordId']} — ${row['unitId']} '
                              '(ترتيب ${row['sequence']})',
                              overflow: TextOverflow.ellipsis))
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _selectedLesson = value)),
              const SizedBox(height: 10),
              AcademyDropdownFormField<String>(
                  initialValue: _target,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'الوحدة المستهدفة'),
                  items: [
                    for (final unit in _units)
                      DropdownMenuItem(
                          value: unit['id'] as String,
                          child: Text(
                              unit['title']?.toString() ??
                                  unit['id'].toString(),
                              overflow: TextOverflow.ellipsis))
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _target = value)),
              const SizedBox(height: 10),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _sequence,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'ترتيب الدرس في الوحدة (1–100)')),
              TextField(
                  controller: _reason,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'سبب النقل للمراجع المستقل')),
              if (_lesson != null &&
                  (_lesson!['prerequisites'] as List?)?.isNotEmpty == true)
                const Text(
                    'هذا الدرس له متطلبات سابقة؛ النقل مرفوض حتى تُعالج تبعياته.'),
              FilledButton.icon(
                  onPressed: _busy || _selectedLesson == null || _target == null
                      ? null
                      : _propose,
                  icon: const Icon(Icons.move_down_outlined),
                  label: const Text('إرسال طلب نقل')),
              const Divider(),
              Text('طلبات النقل والمراجعة',
                  style: Theme.of(context).textTheme.titleMedium),
              if (_requests.isEmpty)
                const HorizonInlineEmpty('لا توجد طلبات في الصفحة الحالية.'),
              for (final request in _requests)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  '${request['lessonId']}  •  ${request['status']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              Text(
                                  '${request['fromUnitId']} ← ${request['toUnitId']} '
                                  '• موضع ${request['toSequence']}'),
                              Text(request['reason']?.toString() ?? ''),
                              if ((request['decisionReason']?.toString() ?? '')
                                  .isNotEmpty)
                                Text(
                                    'سبب القرار: ${request['decisionReason']}'),
                              if (request['status'] == 'submitted')
                                Wrap(spacing: 8, children: [
                                  if (_role == 'admin' &&
                                      request['requestedByUid'] != _userId) ...[
                                    FilledButton(
                                        onPressed: _busy
                                            ? null
                                            : () =>
                                                _decision(request, 'approve'),
                                        child: const Text('اعتماد')),
                                    OutlinedButton(
                                        onPressed: _busy
                                            ? null
                                            : () =>
                                                _decision(request, 'reject'),
                                        child: const Text('رفض')),
                                  ],
                                  if (request['requestedByUid'] == _userId)
                                    TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () =>
                                                _decision(request, 'cancel'),
                                        child: const Text('إلغاء طلبي')),
                                ]),
                            ]))),
            ],
          ]),
        ),
      );
}
