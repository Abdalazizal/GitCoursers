import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/academy_date_field.dart';

import '../../app/widgets/horizon_surfaces.dart';
import '../../core/academy/academy_training_cloud.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Non-official lesson assignments. All mutations and reads use App Check
/// callables; submitted answers are never fetched directly from Firestore.
class AcademyTrainingAssignmentsScreen extends StatefulWidget {
  const AcademyTrainingAssignmentsScreen(
      {super.key,
      required this.lessonId,
      required this.lessonTitle,
      required this.programId});
  final String lessonId, lessonTitle, programId;
  @override
  State<AcademyTrainingAssignmentsScreen> createState() =>
      _TrainingAssignmentsState();
}

class _TrainingAssignmentsState
    extends State<AcademyTrainingAssignmentsScreen> {
  final _items = <Map<String, dynamic>>[];
  String? _inst, _uid, _role, _cohortId, _error;
  bool _busy = false;
  bool get _staff => _role == 'teacher' || _role == 'admin';
  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _identity() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_uid != null && _uid != user.uid)) {
      throw StateError('يلزم تسجيل الدخول ببريد موثّق إلى حسابك المؤسسي');
    }
    final claims = (await user.getIdTokenResult()).claims;
    final inst = claims?['institutionId'], role = claims?['role'];
    if (inst is! String ||
        inst.isEmpty ||
        !const {'student', 'teacher', 'admin'}.contains(role) ||
        (_inst != null && _inst != inst) ||
        (_role != null && _role != role)) {
      throw StateError('تغيّرت صلاحيات المستخدم؛ أعد فتح الشاشة');
    }
    if (_inst == null) {
      _inst = inst;
      _role = role as String;
      _uid = user.uid;
    }
  }

  Future<Map<String, dynamic>> _call(
      String action, Map<String, dynamic> data) async {
    await _identity();
    await ensureAcademyAppCheck();
    final response = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyTraining')
        .call(<String, dynamic>{
      'institutionId': _inst!,
      'action': action,
      ...data,
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> _initialize() async {
    try {
      await _identity();
      if (!mounted) return;
      setState(() {});
      if (_staff) await _load();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<void> _load() async {
    if (_busy || _inst == null || (!_staff && _cohortId == null)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await _call('directory', {
        'lessonId': widget.lessonId,
        if (!_staff) 'cohortId': _cohortId,
      });
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(AcademyTrainingCloud.assignments(response['items'],
              lessonId: widget.lessonId, staff: _staff));
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل الواجبات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseCohort() async {
    if (_busy || _role != 'student' || _inst == null) return;
    setState(() => _busy = true);
    try {
      await _identity();
      await ensureAcademyAppCheck();
      String? cursor;
      var pages = 0;
      final options = <Map<String, dynamic>>[];
      do {
        final raw = await FirebaseFunctions.instanceFor(region: 'us-central1')
            .sessionCallable('academyProgramAdmissions')
            .call(<String, dynamic>{
          'institutionId': _inst,
          'action': 'registrationCohorts',
          'programId': widget.programId,
          if (cursor != null) 'cursor': cursor,
        });
        final data = Map<String, dynamic>.from(raw.data as Map);
        for (final item in data['items'] as List? ?? []) {
          if (item is Map && item['id'] is String && item['title'] is String) {
            options.add(Map<String, dynamic>.from(item));
          }
        }
        cursor = data['nextCursor'] as String?;
        // An explicit bound protects the phone against unbounded pagination.
        if (options.length >= 100 || ++pages >= 10) break;
      } while (cursor != null);
      if (!mounted) return;
      final selected = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
              title: const Text('اختر تسجيلك المعتمد في الشعبة'),
              children: options.isEmpty
                  ? [
                      const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                              'ليس لديك تسجيل شعبة معتمد في هذا البرنامج. قبول البرنامج وحده لا يكفي.'))
                    ]
                  : options
                      .map((row) => SimpleDialogOption(
                          onPressed: () =>
                              Navigator.pop(ctx, row['id'] as String),
                          child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.verified_outlined),
                              title: Text(row['title'] as String),
                              subtitle: const Text('تسجيل مستقل ومعتمد'))))
                      .toList()));
      if (!mounted || selected == null) return;
      setState(() {
        _cohortId = selected;
        _items.clear();
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر التحقق من الشعب: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (_cohortId != null) await _load();
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<String?> _input(
      {required String title,
      String initial = '',
      int lines = 3,
      bool date = false}) async {
    final controller = TextEditingController(text: initial);
    try {
      return await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: Text(title),
                  content: date
                      ? AcademyDateField(
                          controller: controller,
                          label: title,
                          helperText: 'اتركه فارغًا إن لم يكن له موعد',
                          decoration: const InputDecoration(
                              border: OutlineInputBorder()))
                      : TextField(
                          controller: controller,
                          maxLines: lines,
                          maxLength: lines == 1 ? 160 : 5000,
                          decoration: const InputDecoration(
                              border: OutlineInputBorder())),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(ctx, controller.text.trim()),
                        child: const Text('تأكيد')),
                  ])));
    } finally {
      controller.dispose();
    }
  }

  // V6.32 reminder registration stays opt-in and is verified on the server.
  Future<Map<String, dynamic>> _reminder(
      String action, Map<String, dynamic> payload) async {
    await _identity();
    await ensureAcademyAppCheck();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyTrainingReminder')
        .call(<String, dynamic>{
      'institutionId': _inst!,
      'action': action,
      ...payload,
    });
    if (result.data is! Map) throw StateError('استجابة التذكير غير صالحة');
    final parsed = Map<String, dynamic>.from(result.data as Map);
    if (parsed['scope'] != 'opt_in_training_deadline_in_app_reminders_only') {
      throw StateError('نوع خدمة التذكير غير متوافق');
    }
    return parsed;
  }

  Future<void> _manageReminder(Map<String, dynamic> assignment) async {
    if (_busy || _role != 'student' || _cohortId == null) return;
    final payload = <String, dynamic>{
      'assignmentId': assignment['assignmentId'],
      'cohortId': _cohortId,
    };
    setState(() => _busy = true);
    try {
      final response = await _reminder('status', payload);
      if (!mounted) return;
      final raw = response['item'];
      final previous = raw is Map ? Map<String, dynamic>.from(raw) : null;
      final status = previous?['status'] as String?;
      final stateLabel = switch (status) {
        'armed' => 'مشترك بالتذكير',
        'delivered' => 'أُنشئ التذكير',
        'skipped' => 'لم يعد التذكير صالحًا',
        'cancelled' => 'ملغي',
        _ => 'غير مشترك',
      };
      final accepted = await showSettledDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                title: const Text('تذكير بموعد تسليم الواجب'),
                content: Text('آخر موعد: ${assignment['dueOn']} حسب تاريخ UTC. '
                    'يُحفظ تنبيه داخل التطبيق قبل الموعد بيوم ويُفحص دوريًا كل 6 ساعات. '
                    'لا يصل إشعار Push إلى الهاتف عند إغلاق التطبيق. '
                    '\n\nالحالة: $stateLabel'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('إغلاق')),
                  if (status == 'armed')
                    OutlinedButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('إلغاء التذكير')),
                  if (status == null ||
                      status == 'cancelled' ||
                      status == 'skipped')
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const Text('تفعيل التذكير')),
                ],
              ));
      if (accepted == null) return;
      await _reminder(accepted ? 'subscribe' : 'unsubscribe', {
        ...payload,
        'expectedRevision': previous?['revision'] ?? 0,
      });
      _notice(accepted
          ? 'فُعّل التذكير الداخلي بعد التحقق من تسجيلك'
          : 'أُلغي التذكير الداخلي');
    } catch (e) {
      _notice('تعذر تحديث التذكير: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({Map<String, dynamic>? editing}) async {
    if (!_staff || _busy) return;
    final title = await _input(
        title: 'عنوان الواجب',
        initial: editing?['title']?.toString() ?? '',
        lines: 1);
    if (title == null || !mounted) return;
    final text = await _input(
        title: 'التعليمات التدريبية',
        initial: editing?['instructions']?.toString() ?? '',
        lines: 6);
    if (text == null || !mounted) return;
    final due = await _input(
        title: 'آخر موعد (بتوقيت UTC)',
        initial: editing?['dueOn']?.toString() ?? '',
        lines: 1,
        date: true);
    if (due == null || !mounted) return;
    final attemptValue = editing?['maxAttempts'];
    final currentAttempts = attemptValue is int ? attemptValue : 2;
    final attempts = await showSettledDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
                title: const Text('عدد محاولات التسليم المسموح'),
                children: [
                  for (final count in [1, 2, 3])
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, count),
                        child: ListTile(
                            leading: Icon(count == currentAttempts
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked),
                            title: Text(
                                '$count ${count == 1 ? 'محاولة' : 'محاولات'}')))
                ]));
    if (attempts == null || !mounted) return;
    if (!AcademyTrainingCloud.validAssignment(
        title: title, instructions: text, dueOn: due, maxAttempts: attempts)) {
      _notice('عنوان 3 أحرف، تعليمات 15 حرفًا، وتاريخ صحيح أو فارغ');
      return;
    }
    await _mutate(
        'save',
        {
          'lessonId': widget.lessonId,
          'assignmentId':
              editing?['assignmentId'] ?? AcademyTrainingCloud.newId(),
          'expectedRevision': editing?['revision'] ?? 0,
          'title': title,
          'instructions': text,
          'dueOn': due,
          'maxAttempts': attempts,
        },
        'حُفظت مسودة الواجب؛ لا تظهر للطلاب قبل اعتمادها');
  }

  Future<void> _mutate(
      String action, Map<String, dynamic> payload, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _call(action, payload);
      _notice(success);
    } catch (e) {
      _notice('تعذر إكمال العملية: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  Future<void> _decision(Map<String, dynamic> row, String action) async {
    String reason = '';
    if (action == 'reject' || action == 'revoke') {
      final value =
          await _input(title: 'سبب ${action == 'reject' ? 'الرفض' : 'السحب'}');
      if (value == null) return;
      reason = value;
      if (reason.length < 10) {
        _notice('يجب كتابة سبب من 10 أحرف على الأقل');
        return;
      }
    }
    await _mutate(
        action,
        {
          'assignmentId': row['assignmentId'],
          'expectedRevision': row['revision'],
          'reason': reason
        },
        action == 'submit'
            ? 'أُرسل الواجب للمراجعة المستقلة'
            : action == 'approve'
                ? 'نُشر الواجب للطلاب'
                : action == 'reject'
                    ? 'أُعيدت المسودة للتصحيح'
                    : 'سُحب نشر الواجب');
  }

  Future<void> _answer(Map<String, dynamic> row) async {
    if (_role != 'student' || _cohortId == null || _busy) return;
    final prior = row['submission'] is Map
        ? Map<String, dynamic>.from(row['submission'] as Map)
        : null;
    final text = await _input(
        title: 'اكتب إجابتك التدريبية',
        initial: prior?['answerText']?.toString() ?? '',
        lines: 6);
    if (text == null || !mounted) return;
    final link = await _input(
        title: 'رابط الدليل HTTPS (اختياري)',
        initial: prior?['evidenceUrl']?.toString() ?? '',
        lines: 1);
    if (link == null || !mounted) return;
    if (text.isEmpty && link.isEmpty) {
      _notice('يلزم كتابة إجابة أو رابط دليل');
      return;
    }
    await _mutate(
        'answer',
        {
          'assignmentId': row['assignmentId'],
          'cohortId': _cohortId,
          'expectedAssignmentRevision': row['revision'],
          'expectedRevision': prior?['revision'] ?? 0,
          'answerText': text,
          'evidenceUrl': link,
        },
        'تم إرسال الواجب للتقييم التدريبي؛ لا يُنشئ درجة رسمية');
  }

  Future<void> _roster(Map<String, dynamic> row) async {
    if (!_staff || _busy) return;
    setState(() => _busy = true);
    List<Map<String, dynamic>> entries = [];
    try {
      final response =
          await _call('roster', {'assignmentId': row['assignmentId']});
      entries = (response['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (e) {
      _notice('تعذر عرض التسليمات: ${describeError(e)}');
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    await showSettledDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تسليمات الواجب التدريبي'),
                content: SizedBox(
                    width: 520,
                    height: 420,
                    child: ListView.builder(
                        itemCount: entries.length,
                        itemBuilder: (_, index) {
                          final item = entries[index];
                          return Card(
                              child: ExpansionTile(
                                  title: Text('الطالب ${item['studentUid']}'),
                                  subtitle: Text(AcademyTrainingCloud
                                          .submissionStates[item['status']] ??
                                      'حالة غير معروفة'),
                                  children: [
                                SelectableText(
                                    item['answerText']?.toString() ?? ''),
                                if ((item['evidenceUrl'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  SelectableText(
                                      item['evidenceUrl'].toString()),
                                if ((item['feedback'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  Text('ملاحظات المعلم: ${item['feedback']}'),
                                if (item['status'] == 'submitted')
                                  HorizonFlow(children: [
                                    TextButton(
                                        onPressed: () =>
                                            _feedback(ctx, row, item, 'return'),
                                        child: const Text('إعادة للتعديل')),
                                    FilledButton(
                                        onPressed: () => _feedback(
                                            ctx, row, item, 'reviewed'),
                                        child: const Text('إنهاء المراجعة')),
                                  ]),
                              ]));
                        })),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  Future<void> _feedback(BuildContext dialog, Map<String, dynamic> assignment,
      Map<String, dynamic> submission, String decision) async {
    final feedback = await _input(title: 'اكتب تغذية راجعة تدريبية واضحة');
    if (feedback == null || feedback.length < 10) {
      _notice('الملاحظات لا تقل عن 10 أحرف');
      return;
    }
    if (dialog.mounted) Navigator.pop(dialog);
    // Close the roster before mutation; no official result is generated.
    await _mutate(
        'feedback',
        {
          'assignmentId': assignment['assignmentId'],
          'studentUid': submission['studentUid'],
          'expectedRevision': submission['revision'],
          'decision': decision,
          'feedback': feedback,
        },
        'حُفظت المراجعة التدريبية');
  }

  Widget _card(Map<String, dynamic> row) {
    final status = row['status'] as String;
    final submission = row['submission'] is Map
        ? Map<String, dynamic>.from(row['submission'] as Map)
        : null;
    final subStatus = submission?['status'];
    return Card(
        margin: const EdgeInsets.symmetric(vertical: 7),
        child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(row['title'].toString(),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    Chip(
                        label: Text(
                            AcademyTrainingCloud.statuses[status] ?? status)),
                  ]),
              const SizedBox(height: 8),
              Text(row['instructions'].toString()),
              const SizedBox(height: 8),
              Text(
                  'آخر موعد UTC: ${row['dueOn'].toString().isEmpty ? 'مفتوح' : row['dueOn']} '
                  '• المحاولات: ${row['maxAttempts']}'),
              if (submission != null) ...[
                const Divider(),
                Text(AcademyTrainingCloud.submissionStates[subStatus] ?? ''),
                if ((submission['feedback'] ?? '').toString().isNotEmpty)
                  Text('تغذية راجعة: ${submission['feedback']}'),
              ],
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (_role == 'student' &&
                    status == 'published' &&
                    (submission == null || subStatus == 'returned'))
                  FilledButton.icon(
                      onPressed: _busy ? null : () => _answer(row),
                      icon: const Icon(Icons.assignment_turned_in_outlined),
                      label: Text(submission == null
                          ? 'تسليم الواجب'
                          : 'إعادة التسليم')),
                if (_role == 'student' &&
                    _cohortId != null &&
                    status == 'published' &&
                    (row['dueOn'] as String? ?? '').isNotEmpty)
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _manageReminder(row),
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('تذكير الموعد')),
                if (_staff &&
                    row['ownerUid'] == _uid &&
                    (status == 'draft' || status == 'rejected'))
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _save(editing: row),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('تحرير')),
                if (_staff && row['ownerUid'] == _uid && status == 'draft')
                  FilledButton(
                      onPressed: _busy ? null : () => _decision(row, 'submit'),
                      child: const Text('إرسال للمراجعة')),
                if (_role == 'admin' &&
                    row['ownerUid'] != _uid &&
                    status == 'submitted') ...[
                  FilledButton(
                      onPressed: _busy ? null : () => _decision(row, 'approve'),
                      child: const Text('اعتماد النشر')),
                  OutlinedButton(
                      onPressed: _busy ? null : () => _decision(row, 'reject'),
                      child: const Text('رفض')),
                ],
                if (_role == 'admin' && status == 'published')
                  OutlinedButton(
                      onPressed: _busy ? null : () => _decision(row, 'revoke'),
                      child: const Text('سحب النشر')),
                if (_staff && status == 'published')
                  TextButton.icon(
                      onPressed: _busy ? null : () => _roster(row),
                      icon: const Icon(Icons.groups_outlined),
                      label: const Text('تسليمات الطلاب ومراجعتها')),
              ]),
            ])));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('الواجبات التدريبية للدروس'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: _busy || _inst == null ? null : _load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          floatingActionButton: autoHideFab(_staff
              ? FloatingActionButton.extended(
                  onPressed: _busy ? null : () => _save(),
                  icon: const Icon(Icons.add),
                  label: const Text('واجب جديد'))
              : null),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            HorizonPanel(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.lessonTitle,
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      const Text(
                          'مهام وأنشطة تدريبية، مع مراجعة مستقلة قبل النشر وتغذية راجعة من المعلم. '
                          'لا تتحول المراجعة إلى درجة أو شهادة أو سجل حضور رسمي.'),
                      if (_role == 'student') ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                            onPressed: _busy ? null : _chooseCohort,
                            icon: const Icon(Icons.verified_user_outlined),
                            label: Text(_cohortId == null
                                ? 'اختيار شعبة مسجّلة ومعتمدة'
                                : 'تغيير الشعبة المعتمدة ($_cohortId)')),
                      ],
                    ])),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            if (!_busy && _role == 'student' && _cohortId == null)
              const Padding(
                  padding: EdgeInsets.all(12),
                  child:
                      Text('اختر شعبة ذات تسجيل معتمد لعرض واجباتك وتسليمها.')),
            for (final item in _items) _card(item),
            if (!_busy && _items.isEmpty && (_staff || _cohortId != null))
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('لا توجد واجبات متاحة في هذه الدورة.')),
            if ((_staff || _cohortId != null) && _items.isNotEmpty)
              TextButton.icon(
                  onPressed: _busy ? null : _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('تحديث الواجبات')),
            const SizedBox(height: 88),
          ])));
}
