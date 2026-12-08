import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_program.dart';
import '../../core/academy/academy_program_admissions.dart';
import '../../core/academy/academy_program_directory.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/horizon_theme_extension.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'academy_program_week_screen.dart';
import 'academy_course_directory_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Programme-specific applications. These do not create official SIS/LMS
/// enrollments, examination eligibility or certificates.
/// Programs deliberately uses the approved ice-blue academy identity while
/// the rest of the app keeps its existing customizable global appearance.
class AcademyProgramAdmissionsScreen extends StatelessWidget {
  const AcademyProgramAdmissionsScreen({super.key});

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: const _AcademyProgramAdmissionsView(),
      );
}

class _AcademyProgramAdmissionsView extends StatefulWidget {
  const _AcademyProgramAdmissionsView();

  @override
  State<_AcademyProgramAdmissionsView> createState() =>
      _AcademyProgramAdmissionsViewState();
}

class _AcademyProgramAdmissionsViewState
    extends State<_AcademyProgramAdmissionsView> {
  String? _uid;
  String? _role;
  String? _institution;
  String? _message;
  bool _busy = false;
  bool _messageError = false;
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchTimer;
  String _query = '';
  String _mode = 'all';
  String _state = 'all';
  String _sort = 'default';
  final _rosterSearchController = TextEditingController();
  Timer? _rosterSearchTimer;
  String _rosterQuery = '';
  String _rosterStatus = 'all';
  final List<Map<String, dynamic>> _programs = [];
  final List<Map<String, dynamic>> _roster = [];
  final List<Map<String, dynamic>> _messages = [];
  final List<Map<String, dynamic>> _cohortRequests = [];
  bool _cohortRequestsUnavailable = false;
  Map<String, dynamic>? _queueCandidate;
  int _queueSeats = 0;
  String? _nextMessage;
  String? _nextProgram;
  String? _nextRoster;
  String? _nextCohortRequests;
  Map<String, dynamic>? _selected;
  Map<String, dynamic>? _application;
  Map<String, dynamic>? _cohortRequest;
  Map<String, dynamic>? _statistics;

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _rosterSearchTimer?.cancel();
    _searchController.dispose();
    _rosterSearchController.dispose();
    super.dispose();
  }

  void _updateSearch(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _query = value);
    });
  }

  void _updateRosterSearch(String value) {
    _rosterSearchTimer?.cancel();
    _rosterSearchTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _rosterQuery = value);
    });
  }

  Future<void> _loadIdentity() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('سجّل الدخول بالبريد المؤكد لطلب الالتحاق.');
      }
      final claims = (await user.getIdTokenResult()).claims;
      final institution = claims?['institutionId'];
      final role = claims?['role'];
      if (institution is! String ||
          institution.isEmpty ||
          !const {'student', 'teacher', 'admin'}.contains(role)) {
        throw StateError('لا توجد صلاحيات مؤسسية صالحة لهذا الحساب.');
      }
      if (!mounted) return;
      setState(() {
        _uid = user.uid;
        _institution = institution;
        _role = role as String;
      });
      await _loadPrograms();
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'تعذر تحميل الحساب: ${describeError(error)}';
          _messageError = true;
        });
      }
    }
  }

  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> values = const {}]) async {
    final uid = _uid;
    final institution = _institution;
    if (uid == null || institution == null) {
      throw StateError('لا توجد جلسة مصرح بها.');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != uid || !user.emailVerified) {
      throw StateError('تغيّر المستخدم، أعد فتح الشاشة.');
    }
    final token = await user.getIdTokenResult();
    if (token.claims?['institutionId'] != institution ||
        token.claims?['role'] != _role) {
      throw StateError('تغيّرت الصلاحيات المؤسسية، أعد فتح الشاشة.');
    }
    await ensureAcademyAppCheck();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyProgramAdmissions',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 90)))
        .call(<String, dynamic>{
      'institutionId': institution,
      'expectedActorUid': uid,
      'action': action,
      ...values,
    });
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('تغيّر الحساب أثناء الاتصال.');
    }
    if (result.data is! Map) {
      throw const FormatException('استجابة خادم البرامج غير صالحة.');
    }
    return Map<String, dynamic>.from(result.data as Map);
  }

  List<Map<String, dynamic>> _items(Map<String, dynamic> response) =>
      (response['items'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();

  Future<void> _loadPrograms({bool more = false}) async {
    if (_busy || _institution == null || (more && _nextProgram == null)) return;
    setState(() {
      _busy = true;
      _message = null;
      _messageError = false;
    });
    try {
      final result = await _call('directory', {
        if (more && _nextProgram != null) 'cursor': _nextProgram,
      });
      if (!mounted) return;
      setState(() {
        if (!more) _programs.clear();
        final known = _programs.map((item) => item['id']).toSet();
        _programs.addAll(_items(result).where((row) => known.add(row['id'])));
        _nextProgram = result['nextCursor'] as String?;
        final selectedId = _selected?['id'];
        for (final row in _programs) {
          if (row['id'] == selectedId) {
            _selected = row;
            break;
          }
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'تعذر قراءة قائمة البرامج: ${describeError(error)}';
          _messageError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _select(Map<String, dynamic> program) async {
    setState(() {
      _selected = program;
      _application = null;
      _cohortRequest = null;
      _statistics = null;
      _message = null;
      _roster.clear();
      _messages.clear();
      _cohortRequests.clear();
      _cohortRequestsUnavailable = false;
      _queueCandidate = null;
      _queueSeats = 0;
      _nextMessage = null;
      _nextRoster = null;
      _nextCohortRequests = null;
      _rosterSearchTimer?.cancel();
      _rosterSearchController.clear();
      _rosterQuery = '';
      _rosterStatus = 'all';
    });
    await _refreshSelection();
  }

  /// Parallel independent reads reduce details' network waterfall. Each
  /// server action still revalidates identity and authorization independently.
  Future<void> _refreshSelection() async {
    final selected = _selected;
    if (_busy || selected == null) return;
    final id = selected['id'] as String;
    setState(() => _busy = true);
    try {
      if (_role == 'student') {
        final results = await Future.wait<Map<String, dynamic>>([
          _call('my', {'programId': id}),
          _call('messages', {'programId': id}),
          _call('cohortMy', {'programId': id}),
        ]);
        if (!mounted || _selected?['id'] != id) return;
        setState(() {
          _application = results[0]['application'] is Map
              ? Map<String, dynamic>.from(results[0]['application'] as Map)
              : null;
          _messages
            ..clear()
            ..addAll(_items(results[1]));
          _nextMessage = results[1]['nextCursor'] as String?;
          _cohortRequest = results[2]['request'] is Map
              ? Map<String, dynamic>.from(results[2]['request'] as Map)
              : null;
        });
      } else if (_role == 'admin') {
        // The programme manager may lack the separate department view grant.
        // Do not break existing admissions controls in that case.
        Future<Map<String, dynamic>?> optionalCohortRequests() async {
          try {
            return await _call('cohortRequests', {'programId': id});
          } catch (_) {
            return null;
          }
        }

        final cohortFuture = optionalCohortRequests();
        final results = await Future.wait<Map<String, dynamic>>([
          _call('stats', {'programId': id}),
          _call('roster', {'programId': id}),
          _call('queue', {'programId': id}),
        ]);
        final cohortResponse = await cohortFuture;
        if (!mounted || _selected?['id'] != id) return;
        setState(() {
          _statistics = results[0];
          _roster
            ..clear()
            ..addAll(_items(results[1]));
          _nextRoster = results[1]['nextCursor'] as String?;
          final queue = results[2];
          _queueCandidate = queue['candidate'] is Map
              ? Map<String, dynamic>.from(queue['candidate'] as Map)
              : null;
          _queueSeats = queue['remainingSeats'] is int
              ? queue['remainingSeats'] as int
              : 0;
          _cohortRequests.clear();
          _cohortRequestsUnavailable = cohortResponse == null;
          if (cohortResponse != null) {
            _cohortRequests.addAll(_items(cohortResponse));
          }
          _nextCohortRequests = cohortResponse?['nextCursor'] as String?;
        });
      } else {
        final stats = await _call('stats', {'programId': id});
        if (mounted && _selected?['id'] == id) {
          setState(() => _statistics = stats);
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'تعذر تحديث طلبات البرنامج: ${describeError(error)}';
          _messageError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _moreRoster() async {
    final id = _selected?['id'];
    if (_busy || id is! String || _nextRoster == null) return;
    setState(() => _busy = true);
    try {
      final result = await _call('roster', {
        'programId': id,
        'cursor': _nextRoster,
      });
      if (mounted && _selected?['id'] == id) {
        setState(() {
          _roster.addAll(_items(result));
          _nextRoster = result['nextCursor'] as String?;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() =>
            _message = 'تعذر تحميل بقية الطلبات: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _moreCohortRequests() async {
    final id = _selected?['id'];
    if (_busy || id is! String || _nextCohortRequests == null) return;
    setState(() => _busy = true);
    try {
      final response = await _call('cohortRequests', {
        'programId': id,
        'cursor': _nextCohortRequests,
      });
      if (mounted && _selected?['id'] == id) {
        setState(() {
          _cohortRequests.addAll(_items(response));
          _nextCohortRequests = response['nextCursor'] as String?;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'تعذر تحميل بقية طلبات الشعب: ${describeError(error)}';
          _messageError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _chooseRequestableCohort(String programId) async {
    final first = await _call('cohortOptions', {'programId': programId});
    if (!mounted || _selected?['id'] != programId) return null;
    final options = AcademyProgramAdmissions.requestableCohorts(first['items']);
    String? cursor = first['nextCursor'] as String?;
    bool loading = false;
    String? errorText;
    return showSettledDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
            builder: (ctx, updateDialog) => AlertDialog(
                  title: const Text('طلب التسجيل في شعبة'),
                  content: SizedBox(
                      width: 460,
                      height: 340,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('اختر شعبة نشطة ومعتمدة في مسار برنامجك. '
                              'الاختيار يرسل طلبًا للقسم فقط؛ لا ينشئ عضوية، '
                              'ولا يؤكد مقعدًا أو يمنح أهلية الاختبار.'),
                          const SizedBox(height: 10),
                          Expanded(
                              child: options.isEmpty
                                  ? const Center(
                                      child: Text('لا توجد شعب متاحة حاليًا. '
                                          'تواصل مع القسم لفتح شعبة معتمدة.'))
                                  : ListView.builder(
                                      itemCount: options.length,
                                      itemBuilder: (_, index) {
                                        final row = options[index];
                                        final seats =
                                            row['remainingSeats'] as int;
                                        return ListTile(
                                          key: ValueKey(
                                              'request-cohort-${row['id']}'),
                                          leading: const Icon(
                                              Icons.groups_2_outlined),
                                          title: Text(row['title'] as String),
                                          subtitle: Text(
                                              'المقاعد المتاحة حاليًا: $seats • '
                                              'نهاية الفصل: ${row['termEndDate'] ?? '—'}'),
                                          trailing: FilledButton(
                                              onPressed: seats == 0
                                                  ? null
                                                  : () => Navigator.of(
                                                          dialogContext)
                                                      .pop(row['id'] as String),
                                              child: const Text('اختيار')),
                                        );
                                      })),
                          if (errorText != null)
                            Text(errorText!,
                                style: TextStyle(
                                    color: Theme.of(ctx).colorScheme.error)),
                          if (cursor != null)
                            TextButton.icon(
                                onPressed: loading
                                    ? null
                                    : () async {
                                        final requestedCursor = cursor;
                                        updateDialog(() {
                                          loading = true;
                                          errorText = null;
                                        });
                                        try {
                                          final page =
                                              await _call('cohortOptions', {
                                            'programId': programId,
                                            'cursor': requestedCursor,
                                          });
                                          if (!ctx.mounted) return;
                                          updateDialog(() {
                                            options.addAll(
                                                AcademyProgramAdmissions
                                                    .requestableCohorts(
                                                        page['items']));
                                            cursor =
                                                page['nextCursor'] as String?;
                                          });
                                        } catch (error) {
                                          if (ctx.mounted) {
                                            updateDialog(() => errorText =
                                                'تعذر تحميل المزيد: ${describeError(error)}');
                                          }
                                        } finally {
                                          if (ctx.mounted) {
                                            updateDialog(() => loading = false);
                                          }
                                        }
                                      },
                                icon: const Icon(Icons.expand_more_outlined),
                                label: const Text('تحميل شعب أخرى')),
                        ],
                      )),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('إغلاق'))
                  ],
                )));
  }

  Future<void> _requestAcademicCohort() async {
    final id = _selected?['id'];
    if (_busy ||
        _role != 'student' ||
        id is! String ||
        !AcademyProgramAdmissions.canRequestCohort(
            _application?['status']?.toString(),
            _cohortRequest?['status']?.toString())) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _messageError = false;
    });
    try {
      final cohortId = await _chooseRequestableCohort(id);
      if (cohortId == null || !mounted || _selected?['id'] != id) return;
      await _call('cohortRequest', {
        'programId': id,
        'cohortId': cohortId,
        if (_cohortRequest?['revision'] is int)
          'expectedRevision': _cohortRequest!['revision'],
      });
      if (mounted) {
        setState(() => _message =
            'سُجل طلب الشعبة وأُحيل إلى قائمة مراجعة القسم. لم يتم تسجيل الطالب بعد.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'تعذر إرسال طلب الشعبة: ${describeError(error)}';
          _messageError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refreshSelection();
  }

  Future<void> _cancelAcademicCohort() async {
    final id = _selected?['id'];
    final revision = _cohortRequest?['revision'];
    if (_busy ||
        _role != 'student' ||
        id is! String ||
        _cohortRequest?['status'] != 'pending' ||
        revision is! int) {
      return;
    }
    final confirmed = await showSettledDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إلغاء طلب الشعبة'),
                content: const Text(
                    'هل تريد إلغاء طلب الشعبة قبل مراجعته من القسم؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('تراجع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إلغاء الطلب')),
                ]));
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await _call(
          'cohortCancel', {'programId': id, 'expectedRevision': revision});
      if (mounted) setState(() => _message = 'أُلغي طلب الشعبة قبل ترحيله.');
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'تعذر إلغاء طلب الشعبة: ${describeError(error)}';
          _messageError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refreshSelection();
  }

  Future<void> _reviewCohortRequest(Map<String, dynamic> row,
      {required bool stage}) async {
    final id = _selected?['id'];
    if (_busy ||
        _role != 'admin' ||
        id is! String ||
        row['status'] != 'pending' ||
        row['revision'] is! int) {
      return;
    }
    final reasonController = TextEditingController();
    try {
      final confirmed = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [reasonController],
              child: AlertDialog(
                  title: Text(stage
                      ? 'ترحيل طلب الشعبة إلى القسم'
                      : 'الاعتذار عن طلب الشعبة'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(
                        'الطالب: ${row['studentUid']}\nالشعبة: ${row['cohortId']}'),
                    const SizedBox(height: 10),
                    Text(stage
                        ? 'سيُنشأ سجل تسجيل بحالة مسودة في إدارة القسم. '
                            'يجب تقديمه ثم اعتماده بواسطة مراجع مستقل؛ '
                            'لن تتغير عضوية الطالب الآن.'
                        : 'سيُحفظ سبب القرار مع مراجعة الطلب.'),
                    if (!stage)
                      TextField(
                          controller: reasonController,
                          maxLength: 500,
                          maxLines: 2,
                          decoration: const InputDecoration(
                              labelText: 'سبب الاعتذار (8 أحرف على الأقل)')),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('تراجع')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(
                            stage ? 'إنشاء مسودة القسم' : 'تأكيد الاعتذار')),
                  ])));
      if (confirmed != true || !mounted || _busy) return;
      setState(() => _busy = true);
      try {
        final result = await _call(stage ? 'cohortStage' : 'cohortDecline', {
          'programId': id,
          'studentUid': row['studentUid'],
          'expectedRevision': row['revision'],
          if (!stage) 'reason': reasonController.text.trim(),
        });
        if (mounted) {
          setState(() => _message = stage
              ? 'أُنشئت مسودة التسجيل ${result['recordId']} في إدارة القسم. '
                  'قدّمها للمراجعة ويجب اعتمادها من شخص آخر.'
              : 'حُفظ قرار الاعتذار مع سجل تدقيق الطلب.');
        }
      } catch (error) {
        if (mounted) {
          setState(() {
            _message = 'تعذر معالجة طلب الشعبة: ${describeError(error)}';
            _messageError = true;
          });
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      await _refreshSelection();
    } finally {
      reasonController.dispose();
    }
  }

  Future<void> _moreMessages() async {
    final id = _selected?['id'];
    if (_busy || id is! String || _nextMessage == null) return;
    setState(() => _busy = true);
    try {
      final response =
          await _call('messages', {'programId': id, 'cursor': _nextMessage});
      if (mounted && _selected?['id'] == id) {
        setState(() {
          _messages.addAll(_items(response));
          _nextMessage = response['nextCursor'] as String?;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
            () => _message = 'تعذر تحميل التنبيهات: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markMessageRead(String id) async {
    final program = _selected?['id'];
    if (_busy || program is! String || _role != 'student') return;
    setState(() => _busy = true);
    try {
      await _call('markRead', {'programId': program, 'messageId': id});
      if (mounted) {
        setState(() {
          for (final message in _messages) {
            if (message['id'] == id) message['read'] = true;
          }
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() =>
            _message = 'تعذر تحديد التنبيه كمقروء: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _promoteFirstWaitlisted() async {
    final program = _selected?['id'];
    final candidate = _queueCandidate;
    if (_busy ||
        _role != 'admin' ||
        program is! String ||
        candidate == null ||
        _queueSeats <= 0) {
      return;
    }
    final confirmed = await showSettledDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('اعتماد أقدم طلب في قائمة الانتظار'),
              content: Text('هل تعتمد قبول الطالب ${candidate['studentUid']}؟\n'
                  'الأولوية حسب تاريخ الطلب UTC، ثم معرّف الطالب عند تساوي اليوم. '
                  'لا يُنشئ هذا القرار تسجيلًا رسميًا في شعبة.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('اعتماد مع التدقيق')),
              ],
            ));
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await _call('promoteNext', {
        'programId': program,
        'studentUid': candidate['studentUid'],
        'expectedRevision': candidate['expectedRevision']
      });
      if (mounted) {
        setState(() => _message = 'تم اعتماد الطالب وفق أولوية الانتظار.');
      }
    } catch (error) {
      if (mounted) {
        setState(
            () => _message = 'تعذر اعتماد أقدم طلب: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refreshSelection();
  }

  /// All options come from an audited server-side membership query for this
  /// exact student and published programme. No hand-entered cohort ID can
  /// accidentally be mistaken for an authorized academic enrollment.
  Future<String?> _chooseAcademicCohort(String programId,
      {Map<String, dynamic>? applicant}) async {
    final admin = _role == 'admin';
    final subject = <String, dynamic>{
      if (admin) 'studentUid': applicant!['studentUid'],
      if (admin) 'expectedRevision': applicant!['revision'],
    };
    final first = await _call('registrationCohorts', {
      'programId': programId,
      ...subject,
    });
    if (!mounted || _selected?['id'] != programId) return null;
    final cohorts = AcademyProgramAdmissions.verifiedCohorts(first['items']);
    String? cursor = first['nextCursor'] as String?;
    bool loadingMore = false;
    String? pageError;
    return showSettledDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
            builder: (ctx, updateDialog) => AlertDialog(
                  title: const Text('اختيار الشعبة المعتمدة'),
                  content: SizedBox(
                      width: 440,
                      height: 320,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                              'تظهر هنا فقط الشعب المرتبطة بتسجيل أكاديمي داخلي '
                              'نشط ومعتمد لهذا الطالب وفي مسار البرنامج. لا يُنشئ '
                              'الاختيار تسجيلًا جديدًا أو يمنح أهلية الاختبار.'),
                          const SizedBox(height: 12),
                          Expanded(
                              child: cohorts.isEmpty
                                  ? const Center(
                                      child: Text(
                                          'لا توجد شعب موثّقة لهذا الطالب '
                                          'في البرنامج حاليًا. يجب اعتماد تسجيل الشعبة '
                                          'من نظام إدارة القسم أولًا.'))
                                  : ListView.builder(
                                      itemCount: cohorts.length,
                                      itemBuilder: (_, index) {
                                        final row = cohorts[index];
                                        return ListTile(
                                          key: ValueKey(
                                              'verified-cohort-${row['id']}'),
                                          title: Text(
                                              row['title']?.toString() ??
                                                  'شعبة معتمدة'),
                                          subtitle: Text('المراجعة المعتمدة: '
                                              '${row['cohortRevision']}'),
                                          leading: const Icon(
                                              Icons.verified_user_outlined),
                                          trailing:
                                              const Icon(Icons.chevron_left),
                                          onTap: () =>
                                              Navigator.of(dialogContext)
                                                  .pop(row['id'] as String),
                                        );
                                      },
                                    )),
                          if (pageError != null)
                            Text(pageError!,
                                style: TextStyle(
                                    color: Theme.of(ctx).colorScheme.error)),
                          if (cursor != null)
                            TextButton.icon(
                              onPressed: loadingMore
                                  ? null
                                  : () async {
                                      final requestedCursor = cursor;
                                      updateDialog(() {
                                        loadingMore = true;
                                        pageError = null;
                                      });
                                      try {
                                        final response =
                                            await _call('registrationCohorts', {
                                          'programId': programId,
                                          ...subject,
                                          'cursor': requestedCursor,
                                        });
                                        if (!ctx.mounted) return;
                                        updateDialog(() {
                                          cohorts.addAll(
                                              AcademyProgramAdmissions
                                                  .verifiedCohorts(
                                                      response['items']));
                                          cursor =
                                              response['nextCursor'] as String?;
                                        });
                                      } catch (error) {
                                        if (ctx.mounted) {
                                          updateDialog(() => pageError =
                                              'تعذر تحميل بقية الشعب: ${describeError(error)}');
                                        }
                                      } finally {
                                        if (ctx.mounted) {
                                          updateDialog(
                                              () => loadingMore = false);
                                        }
                                      }
                                    },
                              icon: loadingMore
                                  ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.expand_more),
                              label: const Text('تحميل شعب إضافية'),
                            ),
                        ],
                      )),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('إغلاق'),
                    )
                  ],
                )));
  }

  Future<void> _checkAcademicRegistration(
      {Map<String, dynamic>? applicant}) async {
    final programId = _selected?['id'];
    final role = _role;
    if (_busy ||
        programId is! String ||
        (role != 'student' && role != 'admin')) {
      return;
    }
    if (role == 'student' &&
        !AcademyProgramAdmissions.canCheckAcademicRegistration(
            _application?['status']?.toString())) {
      return;
    }
    if (role == 'admin' &&
        !AcademyProgramAdmissions.canCheckAcademicRegistration(
            applicant?['status']?.toString())) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final cohortId =
          await _chooseAcademicCohort(programId, applicant: applicant);
      if (cohortId == null || !mounted || _selected?['id'] != programId) return;
      // A selection is not proof: verify again at the moment it is displayed.
      final result = await _call('registrationStatus', {
        'programId': programId,
        'cohortId': cohortId,
        if (role == 'admin') ...{
          'studentUid': applicant!['studentUid'],
          'expectedRevision': applicant['revision'],
        },
      });
      if (!mounted || _selected?['id'] != programId) return;
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('تم التحقق من التسجيل الداخلي'),
                content: SelectableText('الشعبة: $cohortId\n'
                    'سجل التسجيل: ${result['enrollmentRecordId']}\n'
                    'مراجعة التسجيل: ${result['enrollmentRevision']}\n'
                    'مراجعة الشعبة: ${result['cohortRevision']}\n\n'
                    'التحقق تم الآن من سجلات القسم المعتمدة ومراجعاتها. '
                    'هذا ليس إثباتًا خارجيًا من SIS/LMS، ولا يُنشئ تسجيلًا جديدًا '
                    'ولا يمنح أهلية الاختبار أو الشهادة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ],
              ));
    } catch (error) {
      if (mounted) {
        setState(() => _message =
            'لم يثبت وجود تسجيل أكاديمي داخلي صالح: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Admission and independent cohort verification are rechecked by the server
  /// on each weekly request. Neither the UI nor a saved cohort ID is proof.
  Future<void> _openCohortWeek({Map<String, dynamic>? applicant}) async {
    final programId = _selected?['id'];
    final role = _role;
    if (_busy ||
        programId is! String ||
        (role != 'student' && role != 'admin')) {
      return;
    }
    final statusRecord = role == 'admin' ? applicant : _application;
    final status = statusRecord?['status']?.toString();
    if (!AcademyProgramAdmissions.canCheckAcademicRegistration(status)) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final cohortId =
          await _chooseAcademicCohort(programId, applicant: applicant);
      if (!mounted || cohortId == null || _selected?['id'] != programId) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (routeContext) => Theme(
          data: AcademyProgramVisualIdentity.theme(Theme.of(routeContext)),
          child: AcademyProgramWeekScreen(
            programId: programId,
            cohortId: cohortId,
            studentUid:
                role == 'admin' ? applicant!['studentUid'] as String : null,
            expectedRevision:
                role == 'admin' ? applicant!['revision'] as int : null,
            onRequest: _call,
          ),
        ),
      ));
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'تعذر فتح جدول الشعبة: ${describeError(error)}';
          _messageError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _studentAction(String action) async {
    final id = _selected?['id'];
    if (_busy || id is! String || _role != 'student') return;
    if (action == 'apply' || action == 'cancel') {
      final proceed = await showSettledDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: Text(action == 'apply'
                    ? 'تأكيد طلب الالتحاق'
                    : 'تأكيد إلغاء الطلب'),
                content: Text(action == 'apply'
                    ? 'سيُرسل طلبك إلى إدارة البرنامج للمراجعة. لا يعني تقديم الطلب '
                        'حجز مقعد أو التسجيل الرسمي في شعبة أو أهلية الاختبار.'
                    : 'هل تريد إلغاء طلبك الحالي؟ سيُحفظ القرار وسجل المراجعة '
                        'في النظام، ويمكنك إعادة التقديم إذا سمحت المواعيد.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(
                          action == 'apply' ? 'إرسال الطلب' : 'إلغاء الطلب')),
                ],
              ));
      if (proceed != true || !mounted || _busy) return;
    }
    setState(() => _busy = true);
    try {
      final revision = _application?['revision'];
      final result = await _call(action, {
        'programId': id,
        if (revision is int) 'expectedRevision': revision,
      });
      if (!mounted) return;
      setState(() {
        _messageError = false;
      });
      setState(() => _message = 'حفظ الخادم الطلب: '
          '${AcademyProgramAdmissions.statusLabel(result['status']?.toString())}');
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'لم يغيّر الخادم الطلب: ${describeError(error)}';
          _messageError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refreshSelection();
  }

  Future<String?> _askReason(String label) async {
    final controller = TextEditingController();
    try {
      return await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                title: Text(label),
                content: TextField(
                    controller: controller,
                    maxLength: 500,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: 'سبب القرار (8 أحرف على الأقل)')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        if (controller.text.trim().length < 8) return;
                        Navigator.pop(ctx, controller.text.trim());
                      },
                      child: const Text('تأكيد القرار')),
                ],
              )));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _adminAction(
      Map<String, dynamic> application, String action) async {
    final id = _selected?['id'];
    if (_busy || id is! String || _role != 'admin') return;
    String? reason;
    if (action == 'reject' || action == 'revoke') {
      reason =
          await _askReason(action == 'reject' ? 'رفض الطلب' : 'سحب القبول');
      if (reason == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await _call(action, {
        'programId': id,
        'studentUid': application['studentUid'],
        'expectedRevision': application['revision'],
        if (reason != null) 'reason': reason,
      });
      if (mounted) {
        setState(() {
          _message = 'حُفظ قرار الإدارة مع سجل المراجعة.';
          _messageError = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = 'رفض الخادم القرار: ${describeError(error)}';
          _messageError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _refreshSelection();
  }

  Color _stateColor(BuildContext context, Object? status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      'open' => scheme.tertiary,
      'waitlist' => AcademyProgramVisualIdentity.amber,
      'closed' => scheme.error,
      _ => scheme.onSurfaceVariant,
    };
  }

  Widget _metricCard(
      String label, int count, IconData icon, Color accent, double width) {
    return SizedBox(
        width: width,
        child: AcademyProgramMetricTile(
          label: label,
          value: '$count',
          icon: icon,
          accent: accent,
        ));
  }

  Widget _directoryIntro() {
    final metrics = AcademyProgramDirectory.loadedMetrics(_programs);
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const HorizonHero(
          title: 'دليل البرامج الأكاديمية',
          subtitle: 'تصفح البرامج المنشورة، وقدّم طلبك أو تابع إجراءات القبول '
              'وفق صلاحياتك وسجلات المؤسسة المعتمدة.',
          icon: Icons.school_outlined),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (context, constraints) {
        final columns = constraints.maxWidth < 570 ? 2 : 4;
        final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
        return HorizonFlow(spacing: 8, runSpacing: 8, children: [
          _metricCard('في الصفحات المحمّلة', metrics['total']!,
              Icons.grid_view_rounded, scheme.primary, width),
          _metricCard('يقبل الطلبات', metrics['open']!,
              Icons.how_to_reg_outlined, scheme.tertiary, width),
          _metricCard(
              'قائمة انتظار',
              metrics['waitlist']!,
              Icons.hourglass_top_outlined,
              AcademyProgramVisualIdentity.amber,
              width),
          _metricCard(
              'انتهى التسجيل',
              metrics['closed']!,
              Icons.event_busy_outlined,
              AcademyProgramVisualIdentity.red,
              width),
        ]);
      }),
      const SizedBox(height: 6),
      Text(
          'المؤشرات أعلاه تخص الصفحات المسترجعة فقط، ولا تمثل إجمالي المؤسسة. '
          'المواعيد والمقاعد المعروضة معلومات إرشادية يعيد الخادم التحقق منها عند كل قرار.',
          style: Theme.of(context).textTheme.bodySmall),
    ]);
  }

  Widget _filters() {
    return HorizonPanel(
      variant: HorizonPanelVariant.outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          key: const Key('v619_program_search'),
          controller: _searchController,
          onChanged: _updateSearch,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'ابحث باسم البرنامج أو وصفه أو نمط الدراسة',
            border: const OutlineInputBorder(),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    tooltip: 'مسح البحث',
                    onPressed: () {
                      _searchTimer?.cancel();
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.close))
                : null,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (_, constraints) {
          final width = constraints.maxWidth < 600
              ? (constraints.maxWidth - 10) / 2
              : (constraints.maxWidth - 20) / 3;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(
                width: width,
                child: AcademyDropdownFormField<String>(
                  key: ValueKey('v619_program_mode_$_mode'),
                  initialValue: _mode,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'نمط الدراسة', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(
                        value: 'all', child: Text('كل الأنماط')),
                    ...AcademyProgram.deliveryModes.entries.map((entry) =>
                        DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value,
                                overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (value) => setState(() => _mode = value ?? 'all'),
                )),
            SizedBox(
                width: width,
                child: AcademyDropdownFormField<String>(
                  key: ValueKey('v619_program_state_$_state'),
                  initialValue: _state,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'حالة التسجيل', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem(
                        value: 'all', child: Text('كل الحالات')),
                    ...AcademyProgramDirectory.states.entries.map((entry) =>
                        DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value,
                                overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (value) => setState(() => _state = value ?? 'all'),
                )),
            SizedBox(
                width: width,
                child: AcademyDropdownFormField<String>(
                  key: ValueKey('v619_program_sort_$_sort'),
                  initialValue: _sort,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'ترتيب العرض', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(
                        value: 'default', child: Text('ترتيب الدليل')),
                    DropdownMenuItem(
                        value: 'start', child: Text('الأقرب بداية')),
                    DropdownMenuItem(
                        value: 'title', child: Text('حسب العنوان')),
                    DropdownMenuItem(
                        value: 'seats', child: Text('الأكثر مقاعد')),
                  ],
                  onChanged: (value) =>
                      setState(() => _sort = value ?? 'default'),
                )),
          ]);
        }),
        const SizedBox(height: 6),
        Text(
            'البحث والتصفية والفرز على البيانات المحمّلة فقط. استخدم «تحميل المزيد» '
            'لإظهار برامج الصفحات التالية.',
            style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }

  Widget _programCard(Map<String, dynamic> program) {
    final id = program['id']?.toString() ?? '';
    final title = program['title']?.toString() ?? id;
    final state = program['enrollmentState'];
    final accent = _stateColor(context, state);
    final selected = _selected?['id'] == id;
    final ext = HorizonThemeExtension.of(context);
    final remaining = program['remainingSeats'];
    final capacity = program['seatCapacity'];
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: RepaintBoundary(
          child: Semantics(
        label: '$title، ${AcademyProgramDirectory.stateLabel(state)}',
        button: true,
        child: HorizonPanel(
          key: ValueKey('v619_program_$id'),
          variant: HorizonPanelVariant.outlined,
          onTap: _busy ? null : () => _select(program),
          padding: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(
              borderRadius: AcademyDesignMetrics.scaled(context, 19),
              side: BorderSide(
                  color: selected
                      ? AcademyProgramVisualIdentity.token(
                          context, AcademyProgramVisualIdentity.royalBlue)
                      : ext.cardBorder,
                  width: selected ? 1.7 : 1)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: AcademyProgramVisualIdentity.token(
                              context, AcademyProgramVisualIdentity.royalBlue)
                          .withValues(alpha: .10),
                      borderRadius: AcademyDesignMetrics.scaled(context, 14)),
                  child: Icon(Icons.school_outlined,
                      color: AcademyProgramVisualIdentity.token(
                          context, AcademyProgramVisualIdentity.royalBlue))),
              const SizedBox(width: 11),
              Expanded(
                  child: Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800))),
              Icon(Icons.chevron_left, color: scheme.onSurfaceVariant),
            ]),
            if ((program['description']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(program['description'].toString(),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 12),
            HorizonFlow(spacing: 7, runSpacing: 6, children: [
              HorizonInfoChip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(Icons.circle, size: 11, color: accent),
                  label: Text(AcademyProgramDirectory.stateLabel(state))),
              HorizonInfoChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.menu_book_outlined, size: 16),
                  label: Text(
                      AcademyProgram.deliveryModes[program['deliveryMode']] ??
                          'النمط غير محدد')),
            ]),
            const SizedBox(height: 6),
            Text(
                'البداية: ${program['startDate'] ?? '—'}'
                '  •  النهاية: ${program['endDate'] ?? '—'}',
                style: Theme.of(context).textTheme.bodySmall),
            Text(
                'التقديم حتى: ${program['enrollmentDeadline']?.toString().isNotEmpty == true ? program['enrollmentDeadline'] : program['startDate'] ?? '—'} (UTC)',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.event_seat_outlined, size: 17, color: scheme.primary),
              const SizedBox(width: 7),
              Expanded(
                  child: Text(
                      capacity is int && remaining is int
                          ? 'المقاعد المتبقية: $remaining من $capacity'
                          : 'السعة لم تُعتمد بعد',
                      style: Theme.of(context).textTheme.labelMedium)),
              Text('التفاصيل',
                  style: TextStyle(
                      color: scheme.primary, fontWeight: FontWeight.w700)),
            ]),
            if (capacity is int && capacity > 0 && remaining is int) ...[
              const SizedBox(height: 7),
              LinearProgressIndicator(
                  value: ((capacity - remaining) / capacity)
                      .clamp(0, 1)
                      .toDouble(),
                  minHeight: 4,
                  borderRadius: AcademyDesignMetrics.scaled(context, 10),
                  backgroundColor: scheme.surfaceContainerHighest),
            ],
          ]),
        ),
      )),
    );
  }

  Widget _directoryPane() {
    final filtered = AcademyProgramDirectory.visible(_programs,
        query: _query,
        deliveryMode: _mode,
        enrollmentState: _state,
        sort: _sort);
    final empty = filtered.isEmpty;
    final footer = _nextProgram != null;
    // A single builder mounts only visible cards, instead of all directory
    // rows and a long details panel during every scroll frame.
    return RefreshIndicator(
      onRefresh: () => _loadPrograms(),
      child: ListView.builder(
        key: const PageStorageKey('v619_program_directory_scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
        itemCount: 2 + filtered.length + (empty ? 1 : 0) + (footer ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _directoryIntro());
          }
          if (index == 1) {
            return Padding(
                padding: const EdgeInsets.only(bottom: 14), child: _filters());
          }
          final row = index - 2;
          if (row < filtered.length) return _programCard(filtered[row]);
          if (empty && row == 0) {
            return HorizonPanel(
                variant: HorizonPanelVariant.outlined,
                child: Column(children: [
                  const Icon(Icons.search_off_outlined, size: 36),
                  const SizedBox(height: 8),
                  Text(_programs.isEmpty
                      ? 'لا تظهر برامج منشورة في الصفحات المحمّلة.'
                      : 'لا توجد نتائج مطابقة للتصفية في الصفحات المحمّلة.'),
                  const SizedBox(height: 8),
                  if (_programs.isNotEmpty)
                    TextButton(
                        onPressed: () => setState(() {
                              _searchTimer?.cancel();
                              _searchController.clear();
                              _query = '';
                              _mode = 'all';
                              _state = 'all';
                              _sort = 'default';
                            }),
                        child: const Text('إعادة ضبط التصفية')),
                ]));
          }
          return Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _loadPrograms(more: true),
                  icon: const Icon(Icons.expand_more),
                  label: const Text('تحميل المزيد من البرامج المنشورة')));
        },
      ),
    );
  }

  Widget _details() {
    final item = _selected;
    if (item == null) return const SizedBox.shrink();
    final status = _application?['status']?.toString();
    final state = item['enrollmentState'];
    final theme = Theme.of(context);
    final ext = HorizonThemeExtension.of(context);
    return HorizonPanel(
      padding: const EdgeInsets.all(20),
      variant: HorizonPanelVariant.outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: AcademyProgramVisualIdentity.token(
                          context, AcademyProgramVisualIdentity.royalBlue)
                      .withValues(alpha: .10),
                  borderRadius: AcademyDesignMetrics.scaled(context, 15)),
              child: Icon(Icons.workspace_premium_outlined, color: ext.accent)),
          const SizedBox(width: 10),
          Expanded(
              child: Text(item['title']?.toString() ?? '',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900))),
        ]),
        const SizedBox(height: 8),
        Text(item['description']?.toString() ?? ''),
        const SizedBox(height: 9),
        Chip(
            label: Text(AcademyProgramDirectory.stateLabel(state)),
            avatar: Icon(Icons.circle,
                size: 10, color: _stateColor(context, state))),
        Text('بداية البرنامج: ${item['startDate'] ?? '—'}'
            '  •  نهايته: ${item['endDate'] ?? '—'}'),
        const SizedBox(height: 10),
        OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AcademyCourseDirectoryScreen(
                    programId: item['id'] as String,
                    programTitle: item['title']?.toString() ?? 'البرنامج'))),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('استعراض دورات البرنامج وخطط وحداتها')),
        const SizedBox(height: 12),
        const Divider(),
        if (_role == 'student') ...[
          Text('حالة طلبي: ${AcademyProgramAdmissions.statusLabel(status)}',
              style: theme.textTheme.titleMedium),
          if ((_application?['lastReason']?.toString() ?? '').isNotEmpty)
            Text('سبب القرار: ${_application!['lastReason']}'),
          const SizedBox(height: 7),
          const Text(
              'الطلب المعلّق لا يحجز مقعدًا، وقائمة الانتظار ليست قبولًا. '
              'قبول البرنامج مستقل عن التسجيل الأكاديمي الرسمي وأهلية الاختبارات.'),
          if (AcademyProgramAdmissions.canCheckAcademicRegistration(
              status)) ...[
            const SizedBox(height: 12),
            Card(
              color: theme.colorScheme.primaryContainer.withValues(alpha: .40),
              child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('طلب الشعبة الأكاديمية',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        if (_cohortRequest == null)
                          const Text('لم تطلب التسجيل في شعبة بعد.')
                        else ...[
                          Text('الشعبة: ${_cohortRequest!['cohortId']}'),
                          Text(
                              'حالة الطلب: ${AcademyProgramAdmissions.cohortRequestLabels[_cohortRequest!['status']] ?? 'حالة غير معروفة'}'),
                          if (_cohortRequest!['departmentStatus'] != null)
                            Text('قرار سير عمل القسم: '
                                '${AcademyProgramAdmissions.departmentWorkflowLabels[_cohortRequest!['departmentStatus']] ?? _cohortRequest!['departmentStatus']}'),
                          if (_cohortRequest!['lastReason'] != null)
                            Text(
                                'ملاحظة القسم: ${_cohortRequest!['lastReason']}'),
                        ],
                        const SizedBox(height: 8),
                        HorizonFlow(spacing: 8, runSpacing: 8, children: [
                          if (AcademyProgramAdmissions.canRequestCohort(
                              status, _cohortRequest?['status']?.toString()))
                            FilledButton.icon(
                                onPressed:
                                    _busy ? null : _requestAcademicCohort,
                                icon: const Icon(Icons.groups_outlined),
                                label: const Text('طلب شعبة من القسم')),
                          if (_cohortRequest?['status'] == 'pending')
                            OutlinedButton.icon(
                                onPressed: _busy ? null : _cancelAcademicCohort,
                                icon: const Icon(Icons.cancel_outlined),
                                label: const Text('إلغاء طلب الشعبة')),
                        ]),
                        const SizedBox(height: 6),
                        const Text('لا يصبح التسجيل فعالًا إلا بعد إنشاء مسودة '
                            'التسجيل في القسم وتقديمها واعتمادها من مراجع آخر.'),
                      ])),
            ),
          ],
          if (AcademyProgramAdmissions.canCheckAcademicRegistration(status))
            OutlinedButton.icon(
                onPressed: _busy ? null : () => _checkAcademicRegistration(),
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('التحقق من تسجيلي الأكاديمي الداخلي')),
          if (AcademyProgramAdmissions.canCheckAcademicRegistration(status))
            FilledButton.icon(
                onPressed: _busy ? null : () => _openCohortWeek(),
                icon: const Icon(Icons.calendar_month_outlined),
                label: const Text('جدول شعبتي وحضوري المعتمد')),
          if (item['seatCapacity'] == null)
            const Text('لم تعتمد الإدارة سعة المقاعد لهذا البرنامج بعد.'),
          const SizedBox(height: 9),
          HorizonFlow(spacing: 8, runSpacing: 8, children: [
            if (AcademyProgramAdmissions.canApply(status))
              FilledButton.icon(
                  onPressed: _busy ||
                          item['seatCapacity'] == null ||
                          !AcademyProgramDirectory.mayRequest(state)
                      ? null
                      : () => _studentAction('apply'),
                  icon: const Icon(Icons.app_registration_outlined),
                  label:
                      Text(status == null ? 'طلب الالتحاق' : 'إعادة التقديم')),
            if (AcademyProgramAdmissions.active(status))
              OutlinedButton.icon(
                  onPressed: _busy ? null : () => _studentAction('cancel'),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('إلغاء طلبي')),
          ]),
          const SizedBox(height: 15),
          Text('سجل التنبيهات',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          if (_messages.isEmpty)
            const HorizonInlineEmpty('لا توجد أحداث محفوظة لهذا البرنامج.'),
          if (_messages.isNotEmpty)
            SizedBox(
              height: (_messages.length * 82.0).clamp(90, 330).toDouble(),
              child: ListView.builder(
                key: const PageStorageKey('v619_program_messages'),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final notice = _messages[index];
                  return ListTile(
                    leading: Icon(notice['read'] == true
                        ? Icons.drafts_outlined
                        : Icons.markunread_outlined),
                    title: Text(AcademyProgramAdmissions.statusLabel(
                        notice['status']?.toString())),
                    subtitle: Text(
                        'مراجعة ${notice['revision']} • '
                        '${notice['reason'] ?? 'بدون سبب إضافي'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    trailing: notice['read'] == true
                        ? null
                        : TextButton(
                            onPressed: _busy
                                ? null
                                : () =>
                                    _markMessageRead(notice['id'].toString()),
                            child: const Text('تمت القراءة')),
                  );
                },
              ),
            ),
          if (_nextMessage != null)
            TextButton.icon(
                onPressed: _busy ? null : _moreMessages,
                icon: const Icon(Icons.more_horiz),
                label: const Text('المزيد من التنبيهات')),
          const Text('هذه تنبيهات داخل التطبيق على الخادم، وليست رسائل '
              'واتساب أو بريدًا إلكترونيًا.'),
        ] else ...[
          if (_statistics == null)
            Text(_busy
                ? 'جارٍ تحميل الإحصاءات...'
                : 'لم تُحمّل إحصاءات هذا البرنامج؛ تحقق من صلاحية القسم أو أعد المحاولة.')
          else
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              HorizonInfoChip(label: Text('النشطة: ${_statistics!['active']}')),
              HorizonInfoChip(
                  label: Text('المقبولون: ${_statistics!['admitted']}')),
              HorizonInfoChip(
                  label: Text('المراجعة: ${_statistics!['pending']}')),
              HorizonInfoChip(
                  label: Text('الانتظار: ${_statistics!['waitlisted']}')),
            ]),
          if (_role == 'teacher')
            const Text('للمعلم إحصاءات القسم المفوض فقط؛ '
                'لا تُعرض البيانات الفردية أو قرارات القبول.'),
          if (_role == 'admin') ...[
            const SizedBox(height: 14),
            const Divider(),
            Text('طلبات التسجيل في الشعب',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const Text('طلبات مستقلة عن قبول البرنامج، ولا تنشئ عضوية '
                'إلا بعد مسودة واعتماد منفصلين داخل إدارة القسم.'),
            const SizedBox(height: 8),
            if (_cohortRequestsUnavailable)
              const Text('قائمة الشعب غير متاحة لهذا الحساب أو تعذر تحميلها؛ '
                  'يمكنك متابعة إدارة قبول البرامج بشكل مستقل.')
            else if (_cohortRequests.isEmpty)
              const HorizonInlineEmpty('لا توجد طلبات شعب في الصفحة المحمّلة.')
            else
              SizedBox(
                  height: (_cohortRequests.length * 112.0)
                      .clamp(120, 380)
                      .toDouble(),
                  child: ListView.builder(
                      key: const PageStorageKey('v621_cohort_requests'),
                      itemCount: _cohortRequests.length,
                      itemBuilder: (ctx, index) {
                        final row = _cohortRequests[index];
                        return Card(
                          child: ListTile(
                            title: Text('الطالب: ${row['studentUid']}'),
                            subtitle: Text(
                                'الشعبة: ${row['cohortId']} • '
                                '${AcademyProgramAdmissions.cohortRequestLabels[row['status']] ?? 'حالة غير معروفة'}\n'
                                '${row['departmentStatus'] != null ? AcademyProgramAdmissions.departmentWorkflowLabels[row['departmentStatus']] ?? row['departmentStatus'] : ''}'
                                '${row['departmentDraftId'] != null ? '\nمسودة: ${row['departmentDraftId']}' : ''}',
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis),
                            trailing: row['status'] == 'pending'
                                ? PopupMenuButton<String>(
                                    tooltip: 'مراجعة طلب الشعبة',
                                    enabled: !_busy,
                                    onSelected: (action) =>
                                        _reviewCohortRequest(row,
                                            stage: action == 'stage'),
                                    itemBuilder: (_) => const [
                                          PopupMenuItem(
                                              value: 'stage',
                                              child: Text(
                                                  'إنشاء مسودة اعتماد القسم')),
                                          PopupMenuItem(
                                              value: 'decline',
                                              child: Text('الاعتذار مع سبب')),
                                        ])
                                : const Icon(Icons.fact_check_outlined),
                          ),
                        );
                      })),
            if (_nextCohortRequests != null)
              TextButton.icon(
                  onPressed: _busy ? null : _moreCohortRequests,
                  icon: const Icon(Icons.expand_more),
                  label: const Text('المزيد من طلبات الشعب')),
            const SizedBox(height: 10),
            const Divider(),
            Text('أولوية قائمة الانتظار',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const Text('الأقدمية حسب يوم التقديم UTC، ثم معرّف الطالب عند '
                'تساوي اليوم؛ لا توجد أولوية دقيقة داخل اليوم.'),
            if (_queueCandidate == null)
              const Padding(
                  padding: EdgeInsets.symmetric(vertical: 9),
                  child: Text('لا يوجد طالب في قائمة الانتظار حاليًا.'))
            else
              ListTile(
                title: Text('الطالب: ${_queueCandidate!['studentUid']}'),
                subtitle:
                    Text('تاريخ الطلب: ${_queueCandidate!['requestedOn']} '
                        '• المقاعد المتاحة: $_queueSeats'),
                trailing: FilledButton.icon(
                    onPressed: _busy || _queueSeats < 1
                        ? null
                        : _promoteFirstWaitlisted,
                    icon: const Icon(Icons.how_to_reg_outlined),
                    label: const Text('اعتماد التالي')),
              ),
            const Divider(),
            Text('إدارة الطلبات',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            if (_roster.isEmpty)
              const HorizonInlineEmpty('لا توجد طلبات في الصفحة المحمّلة.'),
            if (_roster.isNotEmpty) ...[
              TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _rosterSearchController,
                onChanged: _updateRosterSearch,
                decoration: const InputDecoration(
                    labelText: 'البحث ضمن الطلبات المحمّلة',
                    prefixIcon: Icon(Icons.person_search_outlined),
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              AcademyDropdownFormField<String>(
                key: ValueKey('v619_roster_$_rosterStatus'),
                initialValue: _rosterStatus,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'تصفية حالة الطلب',
                    border: OutlineInputBorder()),
                items: [
                  const DropdownMenuItem(
                      value: 'all', child: Text('جميع الحالات المحمّلة')),
                  ...AcademyProgramAdmissions.statusLabels.entries.map((e) =>
                      DropdownMenuItem(value: e.key, child: Text(e.value))),
                ],
                onChanged: (status) =>
                    setState(() => _rosterStatus = status ?? 'all'),
              ),
              const SizedBox(height: 7),
              Builder(builder: (context) {
                final rows = AcademyProgramDirectory.visibleApplications(
                    _roster,
                    query: _rosterQuery,
                    status: _rosterStatus);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'المطابق: ${rows.length} من ${_roster.length} طلبًا محمّلًا',
                        style: theme.textTheme.bodySmall),
                    if (rows.isEmpty)
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                              'لا توجد طلبات مطابقة لهذه التصفية في الصفحات المحمّلة.')),
                    if (rows.isNotEmpty)
                      SizedBox(
                        height: (rows.length * 86.0).clamp(110, 420).toDouble(),
                        child: ListView.builder(
                          key: const PageStorageKey('v619_program_roster'),
                          itemCount: rows.length,
                          itemBuilder: (ctx, index) {
                            final row = rows[index];
                            return ListTile(
                              title: Text(row['studentUid']?.toString() ?? ''),
                              subtitle: Text(
                                  [
                                    '${AcademyProgramAdmissions.statusLabel(row['status']?.toString())} • ${row['requestedOn'] ?? ''}',
                                    if (row['lastReason'] != null)
                                      'السبب: ${row['lastReason']}',
                                  ].join('\n'),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis),
                              trailing: PopupMenuButton<String>(
                                tooltip: 'إجراءات الطلب',
                                enabled: !_busy,
                                onSelected: (action) {
                                  if (action == 'registrationStatus') {
                                    _checkAcademicRegistration(applicant: row);
                                  } else if (action == 'cohortWeek') {
                                    _openCohortWeek(applicant: row);
                                  } else {
                                    _adminAction(row, action);
                                  }
                                },
                                itemBuilder: (ctx) => [
                                  if (AcademyProgramAdmissions.canAdmit(
                                      row['status']?.toString()))
                                    const PopupMenuItem(
                                        value: 'admit',
                                        child: Text(
                                            'اعتماد الطلب أو إدراجه في الانتظار')),
                                  if (AcademyProgramAdmissions.canReject(
                                      row['status']?.toString()))
                                    const PopupMenuItem(
                                        value: 'reject',
                                        child: Text('رفض الطلب')),
                                  if (AcademyProgramAdmissions.canRevoke(
                                      row['status']?.toString()))
                                    const PopupMenuItem(
                                        value: 'revoke',
                                        child: Text('سحب القبول')),
                                  if (AcademyProgramAdmissions
                                      .canCheckAcademicRegistration(
                                          row['status']?.toString()))
                                    const PopupMenuItem(
                                        value: 'registrationStatus',
                                        child: Text(
                                            'فحص التسجيل الأكاديمي الداخلي')),
                                  if (AcademyProgramAdmissions
                                      .canCheckAcademicRegistration(
                                          row['status']?.toString()))
                                    const PopupMenuItem(
                                        value: 'cohortWeek',
                                        child: Text(
                                            'الجدول الأسبوعي وحضور هذا الطالب')),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                );
              }),
            ],
            if (_nextRoster != null)
              TextButton.icon(
                  onPressed: _busy ? null : _moreRoster,
                  icon: const Icon(Icons.more_horiz),
                  label: const Text('تحميل طلبات إضافية')),
          ],
        ],
      ]),
    );
  }

  Widget _detailsPane({required bool compact}) {
    return ListView(padding: const EdgeInsets.all(14), children: [
      Row(children: [
        if (compact)
          TextButton.icon(
              onPressed: () => setState(() {
                    _selected = null;
                    _application = null;
                    _statistics = null;
                    _message = null;
                  }),
              icon: const Icon(Icons.arrow_forward),
              label: const Text('العودة إلى دليل البرامج')),
        const Spacer(),
        TextButton.icon(
            onPressed: _busy ? null : _refreshSelection,
            icon: const Icon(Icons.sync),
            label: const Text('تحديث الملف')),
      ]),
      HorizonHero(
          title: 'ملف البرنامج والمتابعة',
          subtitle: _role == 'student'
              ? 'تفاصيل البرنامج، حالة الطلب وإشعارات قرارات الإدارة.'
              : 'الإحصاءات والقرارات والتدقيق وفق الصلاحيات المؤسسية.',
          icon: Icons.fact_check_outlined),
      const SizedBox(height: 14),
      _details(),
      const SizedBox(height: 24),
    ]);
  }

  Widget _notice() {
    if (_message == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final tint =
        _messageError ? scheme.errorContainer : scheme.primaryContainer;
    final ink =
        _messageError ? scheme.onErrorContainer : scheme.onPrimaryContainer;
    return Material(
        color: tint,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(children: [
            Icon(
                _messageError
                    ? Icons.error_outline
                    : Icons.check_circle_outline,
                color: ink),
            const SizedBox(width: 9),
            Expanded(child: Text(_message!, style: TextStyle(color: ink))),
            IconButton(
                tooltip: 'إغلاق الرسالة',
                onPressed: () => setState(() => _message = null),
                icon: Icon(Icons.close, color: ink)),
          ]),
        ));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AcademyAppBar(
          flexibleSpace: DecoratedBox(
            decoration: BoxDecoration(
              gradient:
                  AcademyProgramVisualIdentity.navigationFor(Theme.of(context)),
            ),
          ),
          title: const Text('الأكاديمية | دليل البرامج والالتحاق'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: Container(
                height: 2,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    AcademyProgramVisualIdentity.token(
                        context, AcademyProgramVisualIdentity.deepNavy),
                    AcademyProgramVisualIdentity.brightCyan,
                    AcademyProgramVisualIdentity.token(
                        context, AcademyProgramVisualIdentity.deepNavy),
                  ]),
                )),
          ),
          actions: [
            IconButton(
                tooltip: 'تحديث البرامج',
                onPressed: _busy || _institution == null
                    ? null
                    : () => _loadPrograms(),
                icon: const Icon(Icons.refresh_outlined)),
          ],
        ),
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient:
                AcademyProgramVisualIdentity.backgroundFor(Theme.of(context)),
          ),
          child: _institution == null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.account_balance_outlined, size: 45),
                        const SizedBox(height: 12),
                        Text(_message ??
                            'جارٍ التحقق من هوية الحساب المؤسسي...'),
                        if (_message != null)
                          TextButton.icon(
                              onPressed: _loadIdentity,
                              icon: const Icon(Icons.refresh),
                              label: const Text('إعادة المحاولة')),
                      ])))
              : Column(children: [
                  if (_message != null) _notice(),
                  if (_busy) const LinearProgressIndicator(minHeight: 2),
                  Expanded(
                      child: LayoutBuilder(builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 1000;
                    if (!wide) {
                      return _selected == null
                          ? _directoryPane()
                          : _detailsPane(compact: true);
                    }
                    return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 5, child: _directoryPane()),
                          VerticalDivider(
                              width: 1, color: Theme.of(context).dividerColor),
                          Expanded(
                              flex: 6,
                              child: _selected == null
                                  ? Center(
                                      child: Padding(
                                          padding: const EdgeInsets.all(30),
                                          child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.touch_app_outlined,
                                                    size: 57,
                                                    color: HorizonThemeExtension
                                                            .of(context)
                                                        .accent),
                                                const SizedBox(height: 16),
                                                Text('اختر برنامجًا لعرض ملفه',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleLarge),
                                                const SizedBox(height: 8),
                                                const Text(
                                                    'ستظهر تفاصيل الالتحاق والمتابعة '
                                                    'والقرارات هنا دون فقد موضع قائمة البرامج.'),
                                              ])))
                                  : _detailsPane(compact: false)),
                        ]);
                  })),
                ]),
        ),
      ),
    );
  }
}
