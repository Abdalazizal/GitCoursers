import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/security/academy_firebase.dart';

import '../../core/errors/academy_error_text.dart';

/// Discussion and externally hosted live sessions for ONE verified lesson/cohort.
/// No comment, meeting link or self-reported participation is official evidence.
class LearningHallCommunityScreen extends StatefulWidget {
  const LearningHallCommunityScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.lessonId,
      required this.cohortId,
      this.staff = false,
      this.initialLive = false});
  final String institutionId, courseId, lessonId, cohortId;
  final bool staff, initialLive;
  @override
  State<LearningHallCommunityScreen> createState() => _CommunityState();
}

class _CommunityState extends State<LearningHallCommunityScreen> {
  final _post = TextEditingController(), _reason = TextEditingController();
  final _title = TextEditingController(), _url = TextEditingController();
  final _duration = TextEditingController(text: '60');
  final _reportReason = TextEditingController();
  String _error = '', _uid = '';
  List<Map<String, dynamic>> _posts = [], _sessions = [];
  String? _next;
  Map<String, dynamic>? _editingPost, _editingSession;
  List<Map<String, dynamic>> _reports = [];
  bool _showReports = false;
  DateTime? _start;
  bool _busy = false, _live = false;

  @override
  void initState() {
    super.initState();
    _live = widget.initialLive;
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    for (final c in [_post, _reason, _title, _url, _duration, _reportReason]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(
      String function, String action, Map<String, dynamic> fields) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_uid.isNotEmpty && user.uid != _uid)) {
      throw StateError('تم تغيير الحساب أو لم يُوثق البريد الإلكتروني');
    }
    final claims = (await user.getIdTokenResult()).claims;
    if (claims?['institutionId'] != widget.institutionId ||
        (widget.staff
            ? !['admin', 'teacher'].contains(claims?['role'])
            : claims?['role'] != 'student')) {
      throw StateError('ليس لهذا الحساب صلاحية في مساحة الدراسة');
    }
    _uid = user.uid;
    await ensureAcademyAppCheck();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(function)
        .call(<String, dynamic>{
      'institutionId': widget.institutionId,
      'courseId': widget.courseId,
      'lessonId': widget.lessonId,
      'cohortId': widget.cohortId,
      'action': action,
      ...fields,
    });
    if (result.data is! Map) {
      throw const FormatException('استجابة الخادم غير صالحة');
    }
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await work();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذرت العملية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() => _run(() async {
        if (_live) {
          final data = await _call('academyLearningHallSessions', 'list', {});
          if (data['scope'] !=
                  'scheduled_external_live_class_not_attendance_evidence' ||
              data['items'] is! List) {
            throw const FormatException('بيانات الجلسات غير معتمدة');
          }
          if (mounted) {
            setState(() => _sessions = [
                  for (final row in data['items'] as List)
                    if (row is Map) Map<String, dynamic>.from(row)
                ]);
          }
        } else {
          final data = await _call('academyLearningHallDiscussion', 'list', {});
          if (data['scope'] != 'moderated_discussion_not_official_evidence' ||
              data['items'] is! List) {
            throw const FormatException('بيانات النقاشات غير معتمدة');
          }
          if (mounted) {
            setState(() {
              _posts = [
                for (final row in data['items'] as List)
                  if (row is Map) Map<String, dynamic>.from(row)
              ];
              _next = data['nextPage'] as String?;
            });
          }
        }
      });

  Future<void> _more() => _run(() async {
        final after = _next;
        if (after == null) return;
        final data = await _call(
            'academyLearningHallDiscussion', 'list', {'afterId': after});
        if (data['scope'] != 'moderated_discussion_not_official_evidence' ||
            data['items'] is! List) {
          throw const FormatException('صفحة غير متوافقة');
        }
        if (mounted) {
          setState(() {
            _posts = [
              ..._posts,
              for (final row in data['items'] as List)
                if (row is Map) Map<String, dynamic>.from(row)
            ];
            _next = data['nextPage'] as String?;
          });
        }
      });

  Future<void> _postQuestion() => _run(() async {
        final text = _post.text.replaceAll('\r\n', '\n').trim();
        if (text.length < 3 || text.length > 1500) {
          throw const FormatException('المشاركة من 3 إلى 1500 حرف');
        }
        final editing = _editingPost;
        await _call('academyLearningHallDiscussion',
            editing == null ? 'post' : 'edit', {
          'text': text,
          if (editing != null) 'postId': editing['id'],
          if (editing != null) 'expectedRevision': editing['revision'],
        });
        _post.clear();
        _editingPost = null;
        if (mounted) {
          setState(() => _error = editing == null
              ? 'أُرسلت المشاركة للمراجعة، ولم تُنشر بعد.'
              : 'حُفظ تعديل المشاركة المعلقة.');
        }
      });

  static String _statusLabel(Object? status) =>
      const {
        'pending': 'بانتظار المراجعة',
        'published': 'منشورة',
        'rejected': 'مرفوضة',
        'hidden': 'مخفية',
        'deleted': 'محذوفة',
      }[status] ??
      '$status';

  /// Server times are ISO-8601 UTC; shown as local date and minute.
  static String _stamp(Object? value) {
    final time = DateTime.tryParse('$value')?.toLocal();
    if (time == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${time.year}/${two(time.month)}/${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
  }

  Future<void> _action(Map<String, dynamic> item, String action,
          {String? decision}) =>
      _run(() async {
        final postId = item['id'], revision = item['revision'];
        if (postId is! String || revision is! int) {
          throw const FormatException('مرجع المشاركة غير صالح');
        }
        final fields = <String, dynamic>{
          'postId': postId,
          if (action != 'report') 'expectedRevision': revision,
          if (decision != null) 'decision': decision,
          if (action == 'report') 'reason': _reportReason.text.trim(),
          if (action == 'moderate' || action == 'feature')
            'reason': _reason.text.trim(),
        };
        await _call('academyLearningHallDiscussion', action, fields);
        if (mounted) {
          setState(() => _error = action == 'report'
              ? 'سُجل البلاغ للمراجعة'
              : 'نُفذ القرار على الخادم. حدّث الصفحة.');
        }
      });

  Future<void> _chooseStart() async {
    final now = DateTime.now();
    final day = await showDatePicker(
        context: context,
        initialDate: _start ?? now.add(const Duration(days: 1)),
        firstDate: now,
        lastDate: now.add(const Duration(days: 365)));
    if (day == null || !mounted) return;
    final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(
            _start ?? now.add(const Duration(hours: 1))));
    if (time == null || !mounted) return;
    setState(() => _start =
        DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  Future<void> _schedule() => _run(() async {
        final start = _start, minutes = int.tryParse(_duration.text.trim());
        if (start == null || minutes == null || minutes < 1 || minutes > 240) {
          throw const FormatException('اختر وقتًا ومدّة بين 1 و240 دقيقة');
        }
        final editing = _editingSession;
        await _call('academyLearningHallSessions',
            editing == null ? 'schedule' : 'update', {
          'title': _title.text.trim(),
          'joinUrl': _url.text.trim(),
          'startsAt': start.toUtc().toIso8601String(),
          'endsAt':
              start.add(Duration(minutes: minutes)).toUtc().toIso8601String(),
          if (editing != null) 'sessionId': editing['id'],
          if (editing != null) 'expectedRevision': editing['revision'],
        });
        _editingSession = null;
        if (mounted) {
          setState(() => _error = editing == null
              ? 'أُنشئ موعد عبر المزود الخارجي. ليس إثبات حضور.'
              : 'حُفظ تعديل موعد الجلسة.');
        }
      });

  Future<void> _cancelMeeting(Map<String, dynamic> row) => _run(() async {
        if (row['id'] is! String ||
            row['revision'] is! int ||
            _reason.text.trim().length < 8) {
          throw const FormatException('أدخل سبب إلغاء من 8 أحرف');
        }
        await _call('academyLearningHallSessions', 'cancel', {
          'sessionId': row['id'],
          'expectedRevision': row['revision'],
          'reason': _reason.text.trim(),
        });
        if (mounted) {
          setState(() =>
              _error = 'أُلغي الموعد هنا؛ ألغِ رابط اللقاء من المزود أيضًا.');
        }
      });

  Future<void> _loadReports() => _run(() async {
        final data =
            await _call('academyLearningHallDiscussion', 'reports', {});
        if (data['scope'] != 'moderated_discussion_not_official_evidence' ||
            data['items'] is! List) {
          throw const FormatException('قائمة البلاغات غير موثوقة');
        }
        if (mounted) {
          setState(() {
            _showReports = true;
            _reports = [
              for (final raw in data['items'] as List)
                if (raw is Map) Map<String, dynamic>.from(raw)
            ];
          });
        }
      });

  Future<void> _resolveReport(Map<String, dynamic> report, String decision) =>
      _run(() async {
        if (_reason.text.trim().length < 8) {
          throw const FormatException('أدخل سبب القرار في حقل الإشراف');
        }
        await _call('academyLearningHallDiscussion', 'resolveReport', {
          'reportId': report['id'],
          'expectedRevision': report['revision'],
          'decision': decision,
          'reason': _reason.text.trim(),
        });
        if (mounted) {
          setState(() => _error = 'حُفظ قرار البلاغ. حدّث قائمة البلاغات.');
        }
      });

  Future<void> _join(Map<String, dynamic> row) async {
    try {
      if (row['joinAllowed'] != true || row['joinUrl'] is! String) {
        throw StateError('رابط الدخول ليس متاحًا في وقت الجلسة');
      }
      final url = Uri.tryParse(row['joinUrl'] as String);
      final host = url?.host.toLowerCase() ?? '';
      if (url == null ||
          url.scheme != 'https' ||
          !(host == 'meet.google.com' ||
              host == 'teams.microsoft.com' ||
              host == 'teams.live.com' ||
              host == 'whereby.com' ||
              host == 'zoom.us' ||
              host.endsWith('.zoom.us'))) {
        throw const FormatException('مزود اللقاء غير معتمد');
      }
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw StateError('تعذر فتح تطبيق الاجتماعات الخارجي');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر الانضمام: ${describeError(e)}');
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(
            title: const Text('نقاشات الدرس والحصص المباشرة'),
            actions: [
              IconButton(
                  onPressed: _busy ? null : _refresh,
                  tooltip: 'تحديث من الخادم',
                  icon: const Icon(Icons.refresh_rounded)),
            ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
              'النقاشات والجلسات أدوات تعلم وليست حضورًا أو درجات أو إنجازًا رسميًا. '
              'الطالب يخضع للتسجيل والمتطلبات والسياسات المؤسسية.'),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                    value: false,
                    label: Text('النقاشات'),
                    icon: Icon(Icons.forum_outlined)),
                ButtonSegment(
                    value: true,
                    label: Text('الحصص المباشرة'),
                    icon: Icon(Icons.video_call_outlined)),
              ],
              selected: {
                _live
              },
              onSelectionChanged: _busy
                  ? null
                  : (values) {
                      setState(() {
                        _live = values.first;
                        _error = '';
                      });
                      _refresh();
                    }),
          if (_busy) const LinearProgressIndicator(),
          if (_error.isNotEmpty)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: SelectableText(_error)),
          if (!_live) ...[
            if (!widget.staff) ...[
              TextField(
                  controller: _post,
                  maxLength: 1500,
                  maxLines: 4,
                  decoration: const InputDecoration(
                      labelText: 'سؤال أو مشاركة للدرس',
                      helperText:
                          'تُنشر بعد موافقة المعلم؛ لا تُدخل روابط أو بيانات شخصية',
                      border: OutlineInputBorder())),
              FilledButton.icon(
                  onPressed: _busy ? null : _postQuestion,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(_editingPost == null
                      ? 'إرسال للمراجعة'
                      : 'حفظ تعديل المشاركة')),
              if (_editingPost != null)
                TextButton(
                    onPressed: () => setState(() {
                          _editingPost = null;
                          _post.clear();
                        }),
                    child: const Text('إلغاء تعديل المشاركة')),
            ] else
              TextField(
                  controller: _reason,
                  maxLength: 300,
                  decoration: const InputDecoration(
                      labelText:
                          'سبب قرار الإشراف أو التمييز (8 أحرف على الأقل)')),
            if (widget.staff)
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                    onPressed: _busy ? null : _loadReports,
                    icon: const Icon(Icons.report_outlined),
                    label: const Text('مراجعة بلاغات الطلاب')),
                if (_showReports)
                  TextButton(
                      onPressed: () => setState(() => _showReports = false),
                      child: const Text('إخفاء قائمة البلاغات')),
              ]),
            if (widget.staff && _showReports) ...[
              if (_reports.isEmpty)
                const ListTile(title: HorizonInlineEmpty('لا توجد بلاغات')),
              for (final report in _reports)
                Card(
                    child: ListTile(
                  title: Text(
                      'بلاغ عن منشور ${report['postId']} • ${report['status']}'),
                  subtitle: Text('${report['reason']}'),
                  trailing: report['status'] != 'unreviewed'
                      ? null
                      : HorizonFlow(children: [
                          TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _resolveReport(report, 'confirm'),
                              child: const Text('تأكيد')),
                          TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _resolveReport(report, 'dismiss'),
                              child: const Text('إغلاق')),
                        ]),
                )),
            ],
            if (_posts.isEmpty)
              HorizonEmptyState(
                  icon: Icons.question_answer_outlined,
                  title: 'لا توجد مشاركات معروضة',
                  body: widget.staff
                      ? 'تظهر هنا مشاركات الطلاب لمراجعتها واعتمادها.'
                      : 'اكتب سؤالك أو فكرتك عن الدرس؛ تظهر لزملائك بعد مراجعة المعلم.'),
            // Teacher-featured contributions first, then server order.
            for (final item in [
              ..._posts.where((p) => p['featured'] == true),
              ..._posts.where((p) => p['featured'] != true),
            ])
              Card(
                  shape: item['featured'] == true
                      ? RoundedRectangleBorder(
                          borderRadius:
                              AcademyDesignMetrics.scaled(context, 12),
                          side: BorderSide(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1.4))
                      : null,
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item['featured'] == true)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Chip(
                                      visualDensity: VisualDensity.compact,
                                      avatar: const Icon(
                                          Icons.workspace_premium_outlined,
                                          size: 18),
                                      label: const Text(
                                          'مشاركة مميزة من المعلم (ليست درجة)'))),
                            Text(
                                '${item['authorLabel']} • ${_statusLabel(item['status'])} • ${_stamp(item['createdAt'])}',
                                style: Theme.of(context).textTheme.labelMedium),
                            const SizedBox(height: 6),
                            SelectableText('${item['text']}'),
                            Wrap(spacing: 8, children: [
                              if (!widget.staff &&
                                  item['own'] != true &&
                                  item['status'] == 'published')
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(item, 'report'),
                                    child: const Text('إبلاغ')),
                              if (!widget.staff &&
                                  item['own'] == true &&
                                  item['status'] == 'pending')
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(item, 'remove'),
                                    child: const Text('حذف مشاركتي المعلقة')),
                              if (!widget.staff &&
                                  item['own'] == true &&
                                  item['status'] == 'pending')
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => setState(() {
                                              _editingPost = item;
                                              _post.text = '${item['text']}';
                                            }),
                                    child: const Text('تعديل')),
                              if (widget.staff &&
                                  item['status'] == 'pending') ...[
                                FilledButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(item, 'moderate',
                                            decision: 'approve'),
                                    child: const Text('اعتماد')),
                                OutlinedButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(item, 'moderate',
                                            decision: 'reject'),
                                    child: const Text('رفض')),
                              ],
                              if (widget.staff && item['status'] == 'published')
                                OutlinedButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(item, 'moderate',
                                            decision: 'hide'),
                                    child: const Text('إخفاء')),
                              if (widget.staff && item['status'] == 'published')
                                TextButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _action(item, 'feature',
                                            decision: item['featured'] == true
                                                ? 'unfeature'
                                                : 'feature'),
                                    icon: Icon(item['featured'] == true
                                        ? Icons.star_outline_rounded
                                        : Icons.star_rounded),
                                    label: Text(item['featured'] == true
                                        ? 'إلغاء التمييز'
                                        : 'تمييز المشاركة')),
                            ]),
                          ]))),
            if (!widget.staff)
              TextField(
                  controller: _reportReason,
                  maxLength: 300,
                  decoration: const InputDecoration(
                      labelText: 'سبب البلاغ عن المشاركة (8 أحرف فأكثر)')),
            if (_next != null)
              OutlinedButton(
                  onPressed: _busy ? null : _more,
                  child: const Text('المزيد من المشاركات')),
          ] else ...[
            if (widget.staff) ...[
              const SizedBox(height: 8),
              TextField(
                  controller: _title,
                  maxLength: 140,
                  decoration: const InputDecoration(
                      labelText: 'عنوان الجلسة', border: OutlineInputBorder())),
              TextField(
                  controller: _url,
                  maxLength: 550,
                  decoration: const InputDecoration(
                      labelText: 'رابط لقاء Meet أو Teams أو Zoom',
                      border: OutlineInputBorder())),
              OutlinedButton.icon(
                  onPressed: _busy ? null : _chooseStart,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(_start == null
                      ? 'اختر اليوم والساعة'
                      : 'الموعد: $_start')),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _duration,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'مدة الجلسة بالدقائق (1–240)')),
              FilledButton.icon(
                  onPressed: _busy ? null : _schedule,
                  icon: const Icon(Icons.event_available_outlined),
                  label: Text(_editingSession == null
                      ? 'جدولة لقاء خارجي'
                      : 'حفظ تعديل الجلسة')),
              if (_editingSession != null)
                TextButton(
                    onPressed: () => setState(() => _editingSession = null),
                    child: const Text('إلغاء تعديل الجلسة')),
              TextField(
                  controller: _reason,
                  maxLength: 300,
                  decoration: const InputDecoration(
                      labelText: 'سبب الإلغاء (8 أحرف على الأقل)')),
            ],
            if (_sessions.isEmpty)
              const ListTile(
                  title:
                      HorizonInlineEmpty('لا توجد حصص ضمن هذا الدرس والشعبة')),
            for (final session in _sessions)
              Card(
                  child: ListTile(
                leading: const Icon(Icons.video_call_outlined),
                title: Text('${session['title']}'),
                subtitle: Text(
                    'من ${session['startsAt']} إلى ${session['endsAt']} • ${session['status']}'),
                onTap: session['joinAllowed'] == true
                    ? () => _join(session)
                    : null,
                trailing: Wrap(spacing: 4, children: [
                  if (session['joinAllowed'] == true)
                    IconButton(
                        onPressed: () => _join(session),
                        tooltip: 'انضمام عبر مزود خارجي',
                        icon: const Icon(Icons.open_in_new_rounded)),
                  if (widget.staff && session['status'] == 'scheduled')
                    IconButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _editingSession = session;
                                  _title.text = '${session['title']}';
                                  _url.text = '${session['joinUrl']}';
                                  _start = DateTime.tryParse(
                                          '${session['startsAt']}')
                                      ?.toLocal();
                                  final begin = DateTime.tryParse(
                                      '${session['startsAt']}');
                                  final end =
                                      DateTime.tryParse('${session['endsAt']}');
                                  if (begin != null && end != null) {
                                    _duration.text =
                                        '${end.difference(begin).inMinutes}';
                                  }
                                }),
                        tooltip: 'تعديل الموعد',
                        icon: const Icon(Icons.edit_calendar_outlined)),
                  if (widget.staff && session['status'] == 'scheduled')
                    IconButton(
                        onPressed: _busy ? null : () => _cancelMeeting(session),
                        tooltip: 'إلغاء الموعد',
                        icon: const Icon(Icons.event_busy_outlined)),
                ]),
              )),
          ],
        ]),
      );
}
