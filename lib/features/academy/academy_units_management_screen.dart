import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_course_cloud.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_unit_lesson_transfers_screen.dart';
import 'academy_unit_availability_screen.dart';
import 'academy_unit_report_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// A dedicated, server-reviewed unit editor. No direct client catalog writes.
/// The existing course outline is the canonical storage for lesson unitId links.
class AcademyUnitsManagementScreen extends StatefulWidget {
  const AcademyUnitsManagementScreen({super.key, this.initialCourseId});
  final String? initialCourseId;
  @override
  State<AcademyUnitsManagementScreen> createState() =>
      _AcademyUnitsManagementScreenState();
}

class _AcademyUnitsManagementScreenState
    extends State<AcademyUnitsManagementScreen> {
  static final _validId = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
  final _search = TextEditingController();
  final _reason = TextEditingController();
  final _courseId = TextEditingController();
  List<Map<String, dynamic>> _units = [];
  Map<String, int> _lessonCounts = {};
  Map<String, int> _publishedCounts = {};
  Map<String, int> _draftCounts = {};
  bool _lessonCountTruncated = false;
  String? _institution;
  String? _role;
  String? _uid;
  String? _courseTitle;
  String? _loadedCourseId;
  String? _courseStatus;
  int? _revision;
  bool _busy = false;
  bool _loaded = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _courseId.text = widget.initialCourseId ?? '';
    _loadIdentity();
  }

  @override
  void dispose() {
    _search.dispose();
    _reason.dispose();
    _courseId.dispose();
    super.dispose();
  }

  CollectionReference<Map<String, dynamic>> get _catalog =>
      FirebaseFirestore.instance
          .collection('institutions')
          .doc(_institution!)
          .collection('academy_catalog');
  CollectionReference<Map<String, dynamic>> get _requests =>
      FirebaseFirestore.instance
          .collection('institutions')
          .doc(_institution!)
          .collection('academy_unit_change_requests');

  Future<void> _loadIdentity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول ببريد مؤكد');
      }
      final token = await user.getIdTokenResult();
      final inst = token.claims?['institutionId'];
      final role = token.claims?['role'];
      if (inst is! String ||
          inst.isEmpty ||
          !const {'teacher', 'admin'}.contains(role)) {
        throw StateError('يقتصر تحرير الوحدات على المعلم والإدارة المفوضة');
      }
      if (!mounted) return;
      setState(() {
        _uid = user.uid;
        _institution = inst;
        _role = role as String;
      });
      if (_courseId.text.isNotEmpty) await _loadCourse();
    } catch (e) {
      if (mounted) setState(() => _message = describeError(e));
    }
  }

  Future<void> _loadCourse() async {
    if (_institution == null || _busy) return;
    final id = _courseId.text.trim();
    if (!_validId.hasMatch(id)) {
      setState(() => _message = 'أدخل معرف دورة صحيحًا');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _loaded = false;
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.uid != _uid || !user.emailVerified) {
        throw StateError('تغيّر الحساب، أعد فتح المحرر');
      }
      final snap =
          await _catalog.doc(id).get(const GetOptions(source: Source.server));
      final data = snap.data();
      if (data == null ||
          data['type'] != 'course' ||
          data['recordId'] != id ||
          data['institutionId'] != _institution ||
          !const {'draft', 'published'}.contains(data['status']) ||
          data['revision'] is! int ||
          data['outline'] is! List) {
        throw StateError('الدورة غير متاحة أو قيد المراجعة حاليًا');
      }
      // Staff-only bounded scan; the server still performs authoritative
      // referential integrity checks when a proposal is approved.
      final lessonPage = await _catalog
          .where('parentId', isEqualTo: id)
          .limit(301)
          .get(const GetOptions(source: Source.server));
      final counts = <String, int>{};
      final published = <String, int>{};
      final drafts = <String, int>{};
      for (final doc in lessonPage.docs) {
        final lesson = doc.data();
        if (lesson['type'] == 'lesson' &&
            lesson['institutionId'] == _institution &&
            lesson['unitId'] is String) {
          final unitId = lesson['unitId'] as String;
          counts[unitId] = (counts[unitId] ?? 0) + 1;
          if (lesson['status'] == 'published') {
            published[unitId] = (published[unitId] ?? 0) + 1;
          } else {
            drafts[unitId] = (drafts[unitId] ?? 0) + 1;
          }
        }
      }
      final outline = <Map<String, dynamic>>[];
      for (final item in (data['outline'] as List)) {
        if (item is! Map ||
            item['id'] is! String ||
            item['title'] is! String ||
            item['outcome'] is! String ||
            item['durationSeconds'] is! int) {
          throw StateError('بيانات وحدة غير صالحة، يلزم تصحيحها إداريًا');
        }
        outline.add({
          'id': item['id'],
          'title': item['title'],
          'outcome': item['outcome'],
          'durationSeconds': item['durationSeconds'],
        });
      }
      if (!mounted) return;
      setState(() {
        _units = outline;
        _lessonCounts = counts;
        _publishedCounts = published;
        _draftCounts = drafts;
        _lessonCountTruncated = lessonPage.docs.length >= 301;
        _loadedCourseId = id;
        _revision = data['revision'] as int;
        _courseTitle = data['title']?.toString() ?? id;
        _courseStatus = data['status'] as String;
        _loaded = true;
        _message =
            'تم تحميل أحدث خطة معتمدة من الخادم؛ يمكن تعديلها وإرسالها للمراجعة.';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر تحميل الدورة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _seconds => _units.fold<int>(
      0, (total, unit) => total + (unit['durationSeconds'] as int));
  bool get _editor => _role == 'teacher' || _role == 'admin';
  void _move(int index, int offset) {
    final target = index + offset;
    if (target < 0 || target >= _units.length || _busy) return;
    setState(() {
      final moved = _units.removeAt(index);
      _units.insert(target, moved);
    });
  }

  Future<void> _editUnit({int? index, bool duplicate = false}) async {
    final previous = index == null ? null : _units[index];
    final suffix = DateTime.now().microsecondsSinceEpoch.toString();
    final id = TextEditingController(
        text: duplicate || previous == null
            ? 'unit_$suffix'
            : previous['id'] as String);
    final title =
        TextEditingController(text: previous?['title'] as String? ?? '');
    final outcome =
        TextEditingController(text: previous?['outcome'] as String? ?? '');
    final seconds = TextEditingController(
        text: (previous?['durationSeconds'] as int? ?? 3600).toString());
    final edit = previous != null && !duplicate;
    try {
      final result = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (context) => DiscardChangesGuard(
              controllers: [id, title, outcome, seconds],
              child: AlertDialog(
                title: Text(edit
                    ? 'تعديل الوحدة'
                    : duplicate
                        ? 'نسخ الوحدة'
                        : 'إضافة وحدة'),
                content: SizedBox(
                    width: 480,
                    child: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: id,
                          readOnly: edit,
                          decoration: const InputDecoration(
                              labelText: 'معرف الوحدة الثابت')),
                      TextField(
                          controller: title,
                          maxLength: 160,
                          decoration:
                              const InputDecoration(labelText: 'عنوان الوحدة')),
                      TextField(
                          controller: outcome,
                          maxLength: 300,
                          maxLines: 3,
                          decoration:
                              const InputDecoration(labelText: 'مخرج التعلم')),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: seconds,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'المدة المخططة بالثواني')),
                    ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        final unitId = id.text.trim(),
                            text = title.text.trim(),
                            goal = outcome.text.trim();
                        final duration = int.tryParse(seconds.text.trim());
                        if (!_validId.hasMatch(unitId) ||
                            text.isEmpty ||
                            goal.isEmpty ||
                            text.contains('|') ||
                            goal.contains('|') ||
                            text.contains('\n') ||
                            goal.contains('\n') ||
                            duration == null ||
                            duration < 1 ||
                            duration > 86400) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text(
                                  'تحقق من المعرف والعنوان والمخرج والمدة من 1 إلى 86400 ثانية')));
                          return;
                        }
                        Navigator.pop(context, {
                          'id': unitId,
                          'title': text,
                          'outcome': goal,
                          'durationSeconds': duration
                        });
                      },
                      child: const Text('حفظ الوحدة')),
                ],
              )));
      if (result == null || !mounted) return;
      if (_units.any((unit) =>
          unit['id'] == result['id'] &&
          (!edit || _units.indexOf(unit) != index))) {
        setState(
            () => _message = 'معرف الوحدة مستخدم بالفعل، اختر معرفًا جديدًا');
        return;
      }
      if (!edit && _units.length >= 100) {
        setState(() => _message = 'بلغت خطة الدورة الحد الأعلى (100 وحدة)');
        return;
      }
      setState(() {
        if (edit) {
          _units[index!] = result;
        } else {
          _units.add(result);
        }
        _message = 'تم تعديل الخطة محليًا، أرسلها للمراجعة لاعتمادها بالخادم.';
      });
    } finally {
      id.dispose();
      title.dispose();
      outcome.dispose();
      seconds.dispose();
    }
  }

  Future<void> _remove(int index) async {
    if (_busy) return;
    final unit = _units[index];
    if ((_lessonCounts[unit['id']] ?? 0) > 0) {
      setState(() => _message =
          'لا يمكن حذف وحدة مرتبطة بدروس. انقل الدروس بطريقة معتمدة أولًا.');
      return;
    }
    final confirmed = await showSettledDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('حذف الوحدة من الخطة؟'),
              content: Text(
                  '«${unit['title']}» — سيرفض الخادم الحذف إذا وُجد درس مرتبط بها، ولو كان مسودة.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('حذف من المقترح'))
              ],
            ));
    if (confirmed == true && mounted) setState(() => _units.removeAt(index));
  }

  Future<void> _submitPlan() async {
    if (_busy || !_loaded || _institution == null || _revision == null) return;
    if (_courseId.text.trim() != _loadedCourseId) {
      setState(() => _message = 'حمّل الدورة المطلوبة قبل إرسال أي تغيير');
      return;
    }
    if (_units.length > 100 ||
        _seconds > 864000 ||
        _units.any((u) =>
            (u['durationSeconds'] as int) < 1 ||
            (u['durationSeconds'] as int) > 86400)) {
      setState(
          () => _message = 'الخطة تتجاوز حدود عدد الوحدات أو المدة المسموحة');
      return;
    }
    if (_reason.text.trim().length < 5) {
      setState(() => _message = 'اكتب سببًا واضحًا للتعديل (5 حروف على الأقل)');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final call = FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyUnitPropose');
      final result = await call.call(<String, dynamic>{
        'institutionId': _institution,
        'courseId': _loadedCourseId,
        'expectedCourseRevision': _revision,
        'outline': _units,
        'reason': _reason.text.trim(),
      });
      if (!mounted) return;
      _reason.clear();
      setState(() => _message = 'أُرسلت الخطة للمراجعة المستقلة، رقم الطلب: '
          '${(result.data as Map)['requestId']}. لن تظهر للطلاب قبل اعتماد الإدارة.');
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر إرسال المقترح: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(String requestId, int revision, String action) async {
    if (_busy || _institution == null) return;
    String reason = '';
    if (action == 'approve') {
      final confirmed = await showSettledDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('اعتماد خطة الوحدات؟'),
                content: const Text(
                    'راجع تفاصيل الوحدات أولًا. اعتماد التغييرات سيحدّث نسخة '
                    'الدورة ويستلزم إعادة التحقق من إثباتات الإتمام القديمة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('تأكيد الاعتماد'))
                ],
              ));
      if (confirmed != true || !mounted) return;
    }
    if (action == 'reject') {
      final ctl = TextEditingController();
      try {
        final result = await showSettledDialog<String>(
            context: context,
            builder: (context) => DiscardChangesGuard(
                controllers: [ctl],
                child: AlertDialog(
                  title: const Text('سبب رفض خطة الوحدات'),
                  content: TextField(
                      controller: ctl,
                      maxLength: 500,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          labelText: 'سبب الرفض (مطلوب)')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(context, ctl.text.trim()),
                        child: const Text('تأكيد الرفض'))
                  ],
                )));
        if (result == null || result.length < 5 || !mounted) return;
        reason = result;
      } finally {
        ctl.dispose();
      }
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyUnitDecide')
          .call(<String, dynamic>{
        'institutionId': _institution,
        'courseId': _loadedCourseId,
        'requestId': requestId,
        'expectedRevision': revision,
        'action': action,
        if (action == 'reject') 'decisionReason': reason,
      });
      if (!mounted) return;
      setState(() => _message = action == 'approve'
          ? 'اعتُمدت خطة الوحدات مع سجل تدقيق.'
          : action == 'reject'
              ? 'رُفض المقترح مع الاحتفاظ به في السجل.'
              : 'أُلغي الطلب.');
      if (action == 'approve') {
        setState(() => _busy = false);
        await _loadCourse();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر تنفيذ القرار: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _requestList() {
    if (_institution == null || !_loaded) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _requests
            .where('courseId', isEqualTo: _loadedCourseId)
            .limit(30)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(
                'تعذر عرض طلبات المراجعة: ${describeError(snapshot.error)}');
          }
          if (!snapshot.hasData) return const LinearProgressIndicator();
          final docs = snapshot.data!.docs.toList()
            ..sort((a, b) => a.id.compareTo(b.id));
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('طلبات تعديل الوحدات — آخر صفحة متاحة (حتى 30 طلبًا)',
                    style: Theme.of(context).textTheme.titleMedium),
                if (docs.isEmpty)
                  const HorizonInlineEmpty('لا توجد طلبات تعديل لهذه الدورة.'),
                for (final doc in docs)
                  Builder(builder: (context) {
                    final row = doc.data(),
                        status = row['status']?.toString() ?? '—';
                    final canApprove = _role == 'admin' &&
                        status == 'submitted' &&
                        row['requestedByUid'] != _uid;
                    final canCancel =
                        status == 'submitted' && row['requestedByUid'] == _uid;
                    return Card(
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('طلب ${doc.id} • $status',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  Text(row['reason']?.toString() ?? ''),
                                  Text(
                                      'مراجعة الدورة الأصلية: ${row['baseCourseRevision']} • '
                                      'الوحدات المقترحة: ${(row['proposedOutline'] as List?)?.length ?? 0}'),
                                  if (row['decisionReason'] is String &&
                                      (row['decisionReason'] as String)
                                          .isNotEmpty)
                                    Text(
                                        'سبب القرار: ${row['decisionReason']}'),
                                  if (row['proposedOutline'] is List)
                                    ExpansionTile(
                                      title: const Text(
                                          'عرض تفاصيل الوحدات المقترحة قبل القرار'),
                                      children: [
                                        for (final unit
                                            in (row['proposedOutline'] as List)
                                                .whereType<Map>())
                                          ListTile(
                                              dense: true,
                                              title: Text(
                                                  unit['title']?.toString() ??
                                                      '—'),
                                              subtitle: Text(
                                                  '${unit['id']} • ${unit['outcome']}'),
                                              trailing: Text(
                                                  '${unit['durationSeconds']} ثانية')),
                                        if ((row['removedUnitIds'] as List?)
                                                ?.isNotEmpty ==
                                            true)
                                          Text(
                                              'وحدات مقترح حذفها: ${(row['removedUnitIds'] as List).join('، ')}'),
                                      ],
                                    ),
                                  HorizonFlow(spacing: 8, children: [
                                    if (canApprove)
                                      FilledButton(
                                          onPressed: _busy
                                              ? null
                                              : () => _decide(
                                                  doc.id,
                                                  (row['revision'] as num?)
                                                          ?.toInt() ??
                                                      0,
                                                  'approve'),
                                          child: const Text('اعتماد مستقل')),
                                    if (canApprove)
                                      OutlinedButton(
                                          onPressed: _busy
                                              ? null
                                              : () => _decide(
                                                  doc.id,
                                                  (row['revision'] as num?)
                                                          ?.toInt() ??
                                                      0,
                                                  'reject'),
                                          child: const Text('رفض')),
                                    if (canCancel)
                                      TextButton(
                                          onPressed: _busy
                                              ? null
                                              : () => _decide(
                                                  doc.id,
                                                  (row['revision'] as num?)
                                                          ?.toInt() ??
                                                      0,
                                                  'cancel'),
                                          child: const Text('إلغاء طلبي')),
                                  ]),
                                ])));
                  }),
              ]);
        });
  }

  Widget _coursePicker() {
    if (_institution == null) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream:
            _catalog.where('type', isEqualTo: 'course').limit(50).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(
                'تعذر عرض قائمة الدورات: ${describeError(snapshot.error)}');
          }
          if (!snapshot.hasData) return const LinearProgressIndicator();
          return Wrap(spacing: 6, runSpacing: 6, children: [
            for (final doc in snapshot.data!.docs)
              ActionChip(
                  label: Text(doc.data()['title']?.toString() ?? doc.id),
                  onPressed: _busy
                      ? null
                      : () {
                          _courseId.text = doc.id;
                          _loadCourse();
                        }),
          ]);
        });
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
          appBar: AcademyAppBar(title: const Text('مركز التحكم في الوحدات')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'إدارة مؤسسية للوحدات: إنشاء وتعديل ونسخ وترتيب وحذف آمن، '
                'مع موافقة مستقلة قبل تغيير خطة الدورة المعتمدة.'),
            const SizedBox(height: 12),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _courseId,
                decoration: InputDecoration(
                    labelText: 'معرف الدورة',
                    suffixIcon: IconButton(
                        tooltip: 'تحميل الدورة',
                        icon: const Icon(Icons.search),
                        onPressed: _busy ? null : _loadCourse))),
            const SizedBox(height: 8),
            _coursePicker(),
            if (_busy) const LinearProgressIndicator(),
            if (_message != null)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(_message!)),
            if (_loaded) ...[
              const Divider(),
              Text('$_courseTitle • $_courseStatus • المراجعة $_revision',
                  style: Theme.of(context).textTheme.titleLarge),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Chip(label: Text('${_units.length}/100 وحدة')),
                Chip(
                    label: Text(
                        'المدة ${AcademyCourseCloud.exactDuration(_seconds)}')),
                if (_lessonCountTruncated)
                  const Chip(
                      label:
                          Text('فهرس الدروس أكبر من 300؛ الحذف محمي خادميًا')),
                OutlinedButton.icon(
                    onPressed: _busy || _loadedCourseId == null
                        ? null
                        : () async {
                            await Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        AcademyUnitLessonTransfersScreen(
                                            courseId: _loadedCourseId!)));
                            if (mounted) await _loadCourse();
                          },
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('نقل الدروس بين الوحدات')),
                OutlinedButton.icon(
                    onPressed: _busy || _loadedCourseId == null
                        ? null
                        : () async {
                            await Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        AcademyUnitAvailabilityScreen(
                                            courseId: _loadedCourseId!)));
                            if (mounted) await _loadCourse();
                          },
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('نشر وإخفاء وجدولة الوحدات')),
                if (_role == 'admin')
                  OutlinedButton.icon(
                      onPressed: _busy || _loadedCourseId == null
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) => AcademyUnitReportScreen(
                                      courseId: _loadedCourseId!))),
                      icon: const Icon(Icons.analytics_outlined),
                      label: const Text('تقارير الوحدات والتصفية والتصدير')),
                OutlinedButton.icon(
                    onPressed: _busy ? null : _loadCourse,
                    icon: const Icon(Icons.refresh),
                    label: const Text('استرجاع النسخة المعتمدة')),
                if (_editor)
                  FilledButton.icon(
                      onPressed: _busy || _units.length >= 100
                          ? null
                          : () => _editUnit(),
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة وحدة')),
              ]),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'بحث بالعنوان أو المعرف')),
              for (var i = 0; i < _units.length; i++)
                if (_search.text.trim().isEmpty ||
                    (_units[i]['title'] as String)
                        .contains(_search.text.trim()) ||
                    (_units[i]['id'] as String).contains(_search.text.trim()))
                  Card(
                      child: ListTile(
                    leading: CircleAvatar(child: Text('${i + 1}')),
                    title: Text(_units[i]['title'] as String),
                    subtitle: Text(
                        '${_units[i]['id']} • ${_units[i]['outcome']} • '
                        '${AcademyCourseCloud.exactDuration(_units[i]['durationSeconds'] as int)}'
                        ' • الدروس المرتبطة: ${_lessonCounts[_units[i]['id']] ?? 0}'
                        ' (منشور: ${_publishedCounts[_units[i]['id']] ?? 0}'
                        '، غير منشور: ${_draftCounts[_units[i]['id']] ?? 0})'),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                        enabled: !_busy,
                        onSelected: (action) {
                          if (action == 'edit') _editUnit(index: i);
                          if (action == 'duplicate') {
                            _editUnit(index: i, duplicate: true);
                          }
                          if (action == 'up') _move(i, -1);
                          if (action == 'down') _move(i, 1);
                          if (action == 'delete') _remove(i);
                        },
                        itemBuilder: (_) => [
                              const PopupMenuItem(
                                  value: 'edit', child: Text('تعديل')),
                              const PopupMenuItem(
                                  value: 'duplicate', child: Text('نسخ')),
                              if (i > 0)
                                const PopupMenuItem(
                                    value: 'up', child: Text('أعلى')),
                              if (i < _units.length - 1)
                                const PopupMenuItem(
                                    value: 'down', child: Text('أسفل')),
                              PopupMenuItem(
                                  value: 'delete',
                                  enabled:
                                      (_lessonCounts[_units[i]['id']] ?? 0) ==
                                          0,
                                  child: const Text('حذف آمن')),
                            ]),
                  )),
              const SizedBox(height: 12),
              TextField(
                  controller: _reason,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'سبب التعديل المطلوب للمراجع')),
              FilledButton.icon(
                  onPressed: _busy ? null : _submitPlan,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('إرسال الخطة للمراجعة المستقلة')),
              const Text(
                  'تنبيه: اعتماد التغييرات يحدّث إصدار الدورة ويُبطل صلاحية '
                  'إثباتات الإتمام القديمة عند تغيّر المحتوى. لن تُحذف وحدة مرتبطة بأي درس.'),
              const Divider(),
              _requestList(),
            ],
          ]),
        ),
      );
}
