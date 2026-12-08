import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'foundation_recovery_operations_screen.dart';
import 'foundation_design.dart';
import 'widgets/foundation_metric_grid.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'foundation_backup_write_grant_screen.dart';
import 'foundation_institution_readiness_screen.dart';
import 'foundation_backfill_cleanup_screen.dart';
import 'foundation_operations_health_screen.dart';
import 'foundation_report_design.dart';
import '../../core/security/session_bound_callable.dart';
import 'foundation_report_delegation_screen.dart';
import 'foundation_learning_delivery_screen.dart';
import 'foundation_calendar_delivery_monitor_screen.dart';
import 'foundation_calendar_push_policy_screen.dart';
import 'foundation_certificate_key_ring_screen.dart';
import 'foundation_assistant_retention_screen.dart';
import 'foundation_assistant_control_screen.dart';
import 'foundation_recommendation_control_screen.dart';
import 'foundation_enterprise_report_screen.dart';
import 'foundation_wallet_backfill_screen.dart';
import 'foundation_wallet_audit_job_screen.dart';
import 'foundation_certificate_emergency_screen.dart';
import 'foundation_institution_participation_screen.dart';
import 'foundation_institution_policy_backup_screen.dart';
import 'foundation_award_approval_screen.dart';
import 'foundation_recognition_security_screen.dart';
import '../../core/security/academy_firebase.dart';
import '../academy/academy_completion_certificate_screen.dart';
import 'foundation_recognition_catalog_screen.dart';
import 'foundation_incidents_screen.dart';
import 'foundation_wallet_reconciliation_screen.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

/// Platform-root console. Server-side authorization is mandatory on every call.
class FoundationOperationsConsole extends StatelessWidget {
  const FoundationOperationsConsole({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مركز العمليات المؤسسية',
      builder: (_) => _FoundationOperationsConsoleBody());
}

class _FoundationOperationsConsoleBody extends StatefulWidget {
  const _FoundationOperationsConsoleBody();

  @override
  State<_FoundationOperationsConsoleBody> createState() =>
      _FoundationOperationsConsoleState();
}

class _FoundationOperationsConsoleState
    extends State<_FoundationOperationsConsoleBody> {
  final _openedUid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _authChanges;
  bool _invalidSession = false;
  bool get _sameAccount =>
      !_invalidSession &&
      _openedUid != null &&
      FirebaseAuth.instance.currentUser?.uid == _openedUid;
  final _functions = FirebaseFunctions.instanceFor(region: 'us-central1');
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _privacy = [],
      _operations = [],
      _backups = [],
      _integrations = [];
  String? _privacyCursor, _operationsCursor;
  String _releaseChannel = 'stable';
  String _operationStatus = 'all';
  Map<String, dynamic>? _release;
  @override
  void initState() {
    super.initState();
    _authChanges = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted && user?.uid != _openedUid) {
        setState(() {
          _invalidSession = true;
          _summary = {};
          _privacy = [];
          _operations = [];
          _backups = [];
          _integrations = [];
          _release = null;
          _privacyCursor = null;
          _operationsCursor = null;
          _error = 'تغير الحساب؛ أعد فتح لوحة الإدارة.';
        });
      }
    });
    _refresh();
  }

  @override
  void dispose() {
    _authChanges?.cancel();
    _reason.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(String name,
      [Map<String, dynamic> data = const {}]) async {
    if (!_sameAccount) throw StateError('academy_session_changed');
    await ensureAcademyAppCheck();
    if (!_sameAccount) throw StateError('academy_session_changed');
    final response = await _functions.sessionCallable(name).call(data);
    if (!_sameAccount || !mounted) throw StateError('academy_session_changed');
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> _execute(Future<void> Function() action) async {
    if (_busy || !_sameAccount) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) setState(() => _error = '${e.code}: ${e.message ?? ''}');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تنفيذ العملية. راجع الاتصال والصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() => _execute(() async {
        final results = await Future.wait([
          _call('foundationMonitorSummary'),
          _call('foundationListPrivacyRequestsAdmin', {'limit': 20}),
          _call('foundationOperationsPage', {
            'limit': 20,
            if (_operationStatus != 'all') 'status': _operationStatus
          }),
          _call('foundationListSettingsBackups', {'limit': 20}),
          _call('foundationListIntegrations'),
          _call('foundationGetRelease', {'channel': _releaseChannel}),
        ]);
        if (!mounted) return;
        setState(() {
          _summary = results[0];
          _privacy = _rows(results[1]['requests']);
          _privacyCursor = results[1]['nextCursor'] as String?;
          _operations = _rows(results[2]['operations']);
          _operationsCursor = results[2]['nextCursor'] as String?;
          _backups = _rows(results[3]['backups']);
          _integrations = _rows(results[4]['integrations']);
          _release = results[5]['release'] is Map
              ? Map<String, dynamic>.from(results[5]['release'] as Map)
              : null;
        });
      });
  List<Map<String, dynamic>> _rows(Object? value) =>
      (value as List? ?? const [])
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
  Future<void> _next(bool privacy) => _execute(() async {
        final cursor = privacy ? _privacyCursor : _operationsCursor;
        if (cursor == null) return;
        final response = await _call(
            privacy
                ? 'foundationListPrivacyRequestsAdmin'
                : 'foundationOperationsPage',
            {
              'limit': 20,
              'cursor': cursor,
              if (!privacy && _operationStatus != 'all')
                'status': _operationStatus
            });
        if (!mounted) return;
        setState(() {
          if (privacy) {
            _privacy.addAll(_rows(response['requests']));
            _privacyCursor = response['nextCursor'] as String?;
          } else {
            _operations.addAll(_rows(response['operations']));
            _operationsCursor = response['nextCursor'] as String?;
          }
        });
      });
  Future<void> _review(Map<String, dynamic> item, String status) async {
    _reason.clear();
    final reason = await showSettledDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('مراجعة طلب ${item['kind']}'),
              content: TextField(
                  controller: _reason,
                  maxLength: 1000,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'سبب القرار (5 أحرف على الأقل)')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, _reason.text.trim()),
                    child: const Text('اعتماد القرار'))
              ],
            ));
    if (reason == null || reason.length < 5 || !mounted) return;
    await _execute(() async {
      await _call('foundationReviewPrivacyRequest',
          {'id': item['id'], 'status': status, 'reason': reason});
    });
    if (mounted) await _refresh();
  }

  Future<void> _backup() async {
    await _execute(() async {
      await _call('foundationCreateSettingsBackup',
          {'includePolicy': true, 'includeGovernance': true});
    });
    if (mounted) await _refresh();
  }

  String _backupFieldLabel(Object? key) =>
      const <String, String>{
        'registrationEnabled': 'إتاحة التسجيل',
        'maintenanceMode': 'وضع الصيانة',
        'supportEmail': 'بريد الدعم',
        'privacyPolicyVersion': 'إصدار سياسة الخصوصية',
        'governance.riskMatrix': 'مصفوفة درجات المخاطر',
        'governance.approvalStageUids': 'المعتمدون المحددون لكل مرحلة',
        'governance.approvalStages': 'مراحل اعتماد القرارات الجديدة',
        'governance.riskThreshold': 'عتبة المخاطر',
        'governance.autoEscalation': 'التصعيد الآلي',
        'governance.graceMinutes': 'مهلة التصعيد بالدقائق',
        'policy.pointsPerActivity': 'نقاط النشاط',
        'policy.pointsPerLevel': 'نقاط المستوى',
        'policy.firstBadge': 'شارة أول مشاركة',
        'policy.lessonBadge': 'شارة أنشطة الدرس',
        'policy.loadedBadge': 'شارة الأنشطة المحمّلة',
        'policy.staleMinutes': 'دقائق تأخر العمليات',
      }[key] ??
      '$key';
  String _backupValue(Object? value) => value == null
      ? 'غير موجود'
      : value is bool
          ? (value ? 'مفعّل' : 'معطّل')
          : '$value';
  Future<void> _restore(Map<String, dynamic> item) async {
    await _execute(() async {
      final preview = await _call(
          'foundationPreviewSettingsRestore', {'snapshotId': item['id']});
      if (!mounted) return;
      final changes = preview['changes'] as List? ?? [];
      final confirmed = await showSettledDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('تأكيد استعادة الإعدادات'),
                content: SingleChildScrollView(
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          'سيتم تعديل ${changes.length} قيم. ${preview['includesPolicy'] == true ? 'تشمل سياسة الإنجازات والمراقبة.' : 'نسخة إعدادات قديمة.'} ${preview['includesGovernance'] == true ? 'تشمل الحوكمة وقد تعيد تفعيل التصعيد الآلي. ' : ''}لا تشمل حسابات المستخدمين أو البيانات الدراسية.'),
                      for (final change in changes)
                        if (change is Map)
                          ListTile(
                              dense: true,
                              title: Text(_backupFieldLabel(change['key'])),
                              subtitle: Text(
                                  'الحالي: ${_backupValue(change['current'])}\nبعد الاستعادة: ${_backupValue(change['restored'])}')),
                      const Text(
                          'إذا تغيرت الإعدادات بعد المعاينة، أعد المعاينة قبل الاستعادة.'),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('استعادة'))
                ],
              ));
      if (confirmed == true && mounted) {
        if (preview['currentSha256'] is! String) {
          throw StateError('Preview checksum required');
        }
        await _call('foundationRestoreSettingsBackup', {
          'snapshotId': item['id'],
          'expectedSha256': preview['sha256'],
          if (preview['currentSha256'] is String)
            'expectedCurrentSha256': preview['currentSha256'],
          'confirm': 'RESTORE_FOUNDATION_SETTINGS'
        });
      }
    });
    if (mounted && _error == null) await _refresh();
  }

  Future<void> _inspect(Map<String, dynamic> operation) => _execute(() async {
        final data = await _call(
            'foundationInspectOperation', {'operationId': operation['id']});
        if (!mounted) return;
        await showSettledDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
                  title: const Text('فحص سجل العملية — للقراءة فقط'),
                  content: SingleChildScrollView(
                      child: SelectableText(
                          'المتوقع: ${data['expected']}\nالمشاهد: ${data['observed']}\n'
                          'مطابقة: ${data['matches'] == true ? 'نعم' : 'لا'}\n'
                          'تحتاج مراجعة: ${data['requiresReview'] == true ? 'نعم' : 'لا'}')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('إغلاق'))
                  ],
                ));
      });
  Future<void> _editIntegration([Map<String, dynamic>? item]) async {
    final service = TextEditingController(text: '${item?['service'] ?? ''}');
    final endpoint = TextEditingController(text: '${item?['endpoint'] ?? ''}');
    var enabled = item?['enabled'] == true;
    Map<String, dynamic>? plan;
    try {
      plan = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [service, endpoint],
              child: StatefulBuilder(
                  builder: (ctx, setLocal) => AlertDialog(
                          title: const Text('إعداد بيانات التكامل'),
                          content: SingleChildScrollView(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: service,
                                    readOnly: item != null,
                                    decoration: const InputDecoration(
                                        labelText: 'معرف الخدمة بالإنجليزية')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: endpoint,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'عنوان HTTPS العام (دون أسرار)')),
                                SwitchListTile(
                                    value: enabled,
                                    onChanged: (v) =>
                                        setLocal(() => enabled = v),
                                    title: const Text('مفعّل')),
                                const Text(
                                    'تعديل البيانات الوصفية فقط؛ لا يُنشئ اتصالًا بالمزود ولا يغيّر مفاتيح الأسرار.'),
                              ])),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('إلغاء')),
                            FilledButton(
                                onPressed: () =>
                                    Navigator.pop(ctx, <String, dynamic>{
                                      'service': service.text.trim(),
                                      'endpoint': endpoint.text.trim(),
                                      'enabled': enabled,
                                      'expectedRevision': item?['revision'] ?? 0
                                    }),
                                child: const Text('حفظ'))
                          ]))));
    } finally {
      service.dispose();
      endpoint.dispose();
    }
    if (plan == null || !mounted) return;
    await _execute(() async {
      await _call('foundationConfigureIntegration', plan!);
    });
    if (mounted && _error == null) await _refresh();
  }

  Future<void> _editRelease() async {
    final version =
        TextEditingController(text: '${_release?['version'] ?? ''}');
    final minBuild =
        TextEditingController(text: '${_release?['minBuild'] ?? 0}');
    final notes = TextEditingController(text: '${_release?['notes'] ?? ''}');
    var maintenance = _release?['maintenance'] == true;
    Map<String, dynamic>? plan;
    try {
      plan = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [version, minBuild, notes],
              child: StatefulBuilder(
                  builder: (ctx, setLocal) => AlertDialog(
                          title: Text('نشر بيانات الإصدار — $_releaseChannel'),
                          content: SingleChildScrollView(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: version,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: const InputDecoration(
                                        labelText: 'رقم الإصدار')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: minBuild,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText: 'الحد الأدنى للبناء')),
                                TextField(
                                    controller: notes,
                                    maxLength: 1000,
                                    maxLines: 4,
                                    decoration: const InputDecoration(
                                        labelText: 'ملاحظات الإصدار')),
                                SwitchListTile(
                                    value: maintenance,
                                    onChanged: (v) =>
                                        setLocal(() => maintenance = v),
                                    title: const Text('إعلان الصيانة')),
                                const Text(
                                    'ينشر بيانات الإصدار فقط؛ لا يرفع APK ولا ينشر التطبيق إلى المتاجر.'),
                              ])),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('إلغاء')),
                            FilledButton(
                                onPressed: () {
                                  final build =
                                      int.tryParse(minBuild.text.trim());
                                  if (build == null || build < 0) return;
                                  Navigator.pop(ctx, <String, dynamic>{
                                    'channel': _releaseChannel,
                                    'version': version.text.trim(),
                                    'minBuild': build,
                                    'notes':
                                        notes.text.replaceAll('\r\n', '\n'),
                                    'maintenance': maintenance,
                                    'expectedRevision':
                                        _release?['revision'] ?? 0
                                  });
                                },
                                child: const Text('اعتماد النشر'))
                          ]))));
    } finally {
      version.dispose();
      minBuild.dispose();
      notes.dispose();
    }
    if (plan == null || !mounted) return;
    await _execute(() async {
      await _call('foundationPublishRelease', plan!);
    });
    if (mounted && _error == null) await _refresh();
  }

  Future<void> _editPolicy() async {
    final raw = _summary['policy'];
    if (raw is! Map) return;
    final policy = Map<String, dynamic>.from(raw);
    final points =
        TextEditingController(text: '${policy['pointsPerActivity']}');
    final level = TextEditingController(text: '${policy['pointsPerLevel']}');
    final minutes = TextEditingController(text: '${policy['staleMinutes']}');
    var first = policy['firstBadge'] == true,
        lesson = policy['lessonBadge'] == true,
        loaded = policy['loadedBadge'] == true;
    String? problem;
    Map<String, dynamic>? plan;
    try {
      plan = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [points, level, minutes],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                          title: const Text('سياسة الإنجازات والمراقبة'),
                          content: SingleChildScrollView(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                const Text(
                                    'سياسة عامة لجميع المؤسسات. تُعاد حساب المؤشرات التدريبية المحمّلة وفق القواعد الجديدة، ولا تتغير الدرجات الرسمية.'),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: points,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText: 'نقاط النشاط (0–100)')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: level,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText: 'نقاط كل مستوى (1–10000)')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: minutes,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'دقائق تأخر العمليات (5–1440)')),
                                SwitchListTile(
                                    value: first,
                                    onChanged: (v) => update(() => first = v),
                                    title: const Text('شارة أول مشاركة')),
                                SwitchListTile(
                                    value: lesson,
                                    onChanged: (v) => update(() => lesson = v),
                                    title: const Text('شارة أنشطة الدرس')),
                                SwitchListTile(
                                    value: loaded,
                                    onChanged: (v) => update(() => loaded = v),
                                    title:
                                        const Text('شارة كل الأنشطة المحمّلة')),
                                if (problem != null)
                                  Text(problem!,
                                      style: TextStyle(
                                          color:
                                              Theme.of(ctx).colorScheme.error)),
                              ])),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('إلغاء')),
                            FilledButton(
                                onPressed: () {
                                  final p = int.tryParse(points.text.trim()),
                                      l = int.tryParse(level.text.trim()),
                                      m = int.tryParse(minutes.text.trim());
                                  if (p == null ||
                                      p < 0 ||
                                      p > 100 ||
                                      l == null ||
                                      l < 1 ||
                                      l > 10000 ||
                                      m == null ||
                                      m < 5 ||
                                      m > 1440) {
                                    update(() => problem =
                                        'راجع الحدود الرقمية الموضحة');
                                    return;
                                  }
                                  Navigator.pop(ctx, <String, dynamic>{
                                    'revision': policy['revision'],
                                    'pointsPerActivity': p,
                                    'pointsPerLevel': l,
                                    'staleMinutes': m,
                                    'firstBadge': first,
                                    'lessonBadge': lesson,
                                    'loadedBadge': loaded
                                  });
                                },
                                child: const Text('اعتماد السياسة'))
                          ]))));
    } finally {
      points.dispose();
      level.dispose();
      minutes.dispose();
    }
    if (plan == null || !mounted) return;
    await _execute(() async {
      await _call('foundationSaveParticipationPolicy', plan!);
    });
    if (mounted && _error == null) await _refresh();
  }

  @override
  Widget build(BuildContext context) => !_sameAccount
      ? Scaffold(
          appBar: AcademyAppBar(title: const Text('مركز العمليات المؤسسية')),
          body: const Center(child: Text('تغير الحساب؛ أعد فتح لوحة الإدارة.')))
      : Theme(
          data: FoundationReportDesign.theme(context),
          child: DefaultTabController(
              length: 5,
              child: Scaffold(
                appBar: AcademyAppBar(
                    title: const Text('مركز العمليات المؤسسية'),
                    actions: [
                      IconButton(
                          onPressed: _busy ? null : _refresh,
                          icon: const Icon(Icons.refresh),
                          tooltip: 'تحديث'),
                    ],
                    bottom: const TabBar(isScrollable: true, tabs: [
                      Tab(text: 'المراقبة'),
                      Tab(text: 'الخصوصية'),
                      Tab(text: 'النسخ الاحتياطية'),
                      Tab(text: 'التكاملات'),
                      Tab(text: 'الإصدارات')
                    ])),
                body: Column(children: [
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_error!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                  Expanded(
                      child: TabBarView(children: [
                    ListView(padding: const EdgeInsets.all(12), children: [
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.monitor_heart_outlined),
                              title: const Text('المراقبة التشغيلية الموحدة'),
                              subtitle:
                                  const Text('حالات خمسة أنظمة في لوحة واحدة'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationOperationsHealthScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.tune),
                              title: const Text('سياسة نقاط المؤسسة'),
                              subtitle: const Text(
                                  'تخصيص النقاط والمستويات مع وراثة سياسة المنصة'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationInstitutionParticipationScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.fact_check_outlined),
                              title: const Text('جاهزية الترحيل الأكاديمي'),
                              subtitle: const Text(
                                  'فحص علاقات عشرة أقسام دون كتابة البيانات'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationInstitutionReadinessScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.security),
                              title: const Text('تفويض إنشاء النسخ'),
                              subtitle:
                                  const Text('تفويض مؤقت ومحدود لمدير المؤسسة'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationBackupWriteGrantScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.backup_outlined),
                              title: const Text('نسخ سياسات المؤسسة'),
                              subtitle: const Text(
                                  'نسخ ومعاينة واستعادة ست سياسات معًا'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationInstitutionPolicyBackupScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.approval),
                              title: const Text('موافقات إلغاء الجوائز'),
                              subtitle: const Text('فصل مقدم الطلب عن المعتمد'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationAwardApprovalScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.security),
                              title: const Text('حوكمة الإفادات والجوائز'),
                              subtitle: const Text(
                                  'سياسة مشاركة مستقلة وإلغاء الجوائز الموثق'),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationRecognitionSecurityScreen())))),
                      Card(
                          child: ListTile(
                              leading:
                                  const Icon(Icons.workspace_premium_outlined),
                              title: const Text('مصمم الرتب والشارات'),
                              subtitle: const Text(
                                  'سياسات مستقلة للمؤسسات ولوحة الشرف الاختيارية'),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationRecognitionCatalogScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.verified_outlined),
                              title:
                                  const Text('إدارة إفادات الإكمال الداخلية'),
                              subtitle: const Text(
                                  'تصفية السجل وتاريخ الإصدار والإلغاء الموثق'),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const AcademyCompletionCertificateScreen(
                                                  rootAdmin: true))))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.auto_graph),
                              title: const Text('حوكمة التوصيات التعليمية'),
                              subtitle: const Text(
                                  'الحصص والاحتفاظ والتشغيل الخلفي والمراقبة'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationRecommendationControlScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.notifications_outlined),
                              title: const Text('حوكمة تنبيهات التعلم'),
                              subtitle: const Text(
                                  'سياسات الهاتف والبريد والموافقات ومؤشرات الإرسال'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationLearningDeliveryScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.monitor_heart_outlined),
                              title: const Text('مراقبة تنبيهات التقويم'),
                              subtitle: const Text(
                                  'الطابور وحالات الإرسال والتنبيهات الداخلية'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationCalendarDeliveryMonitorScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(
                                  Icons.notifications_active_outlined),
                              title: const Text('حوكمة تنبيهات التقويم'),
                              subtitle:
                                  const Text('سياسة مستقلة لكل مؤسسة ودور'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationCalendarPushPolicyScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.key),
                              title: const Text('إدارة مفاتيح توقيع الإفادات'),
                              subtitle:
                                  const Text('التدوير والإبطال لكل مؤسسة'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationCertificateKeyRingScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.delete_sweep_outlined),
                              title: const Text('احتفاظ عدادات المساعد'),
                              subtitle:
                                  const Text('معاينة وحذف العدادات القديمة'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationAssistantRetentionScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.auto_awesome_outlined),
                              title: const Text('حوكمة المساعد التعليمي'),
                              subtitle: const Text(
                                  'الحصص والبحث المحلي والاستخدام والسياسات'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationAssistantControlScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.analytics_outlined),
                              title: const Text('التقارير التشغيلية المؤسسية'),
                              subtitle: const Text(
                                  'المحافظ والتدقيق والإفادات والموافقات والترحيل'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationEnterpriseReportScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.shield_outlined),
                              title: const Text('تفويض التقارير المؤسسية'),
                              subtitle: const Text(
                                  'منح وإبطال تفويض قراءة مؤقت للمدير'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationReportDelegationScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.delete_sweep_outlined),
                              title: const Text('احتفاظ خطط الترحيل'),
                              subtitle:
                                  const Text('معاينة وتنظيف الخطط المنتهية'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationBackfillCleanupScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.history),
                              title: const Text('الترحيل التاريخي الجماعي'),
                              subtitle: const Text(
                                  'معاينة الأدلة وترحيل نقاط مجموعة طلاب'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationWalletBackfillScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.manage_search),
                              title: const Text('دليل المحافظ والتدقيق الممتد'),
                              subtitle: const Text(
                                  'مهام مستأنفة على دفعات لمحافظ كبيرة'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationWalletAuditJobScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.shield_outlined),
                              title: const Text('طوارئ مشاركة الإفادات'),
                              subtitle:
                                  const Text('إبطال مؤسسي شامل وتجميد الإصدار'),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationCertificateEmergencyScreen())))),
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.fact_check_outlined),
                              title: const Text('تدقيق وتسوية محافظ الإنجازات'),
                              subtitle: const Text(
                                  'معاينة ومطابقة الإيصالات قبل التصحيح'),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationWalletReconciliationScreen())))),
                      Card(
                          child: ListTile(
                              leading:
                                  const Icon(Icons.report_problem_outlined),
                              title: const Text('الحوادث والمخاطر والقرارات'),
                              subtitle:
                                  const Text('سجل إداري مستقل ومراجعات موثقة'),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationIncidentsScreen())))),
                      FoundationMetricGrid(metrics: [
                        FoundationMetric(
                            title: 'عمليات معلقة',
                            value: '${_summary['pendingOperations'] ?? '—'}',
                            icon: Icons.pending_actions),
                        FoundationMetric(
                            title: 'عمليات فاشلة',
                            value: '${_summary['failedOperations'] ?? '—'}',
                            icon: Icons.error_outline,
                            warning: _summary['failedOperations'] is num &&
                                (_summary['failedOperations'] as num) > 0),
                        FoundationMetric(
                            title: 'التكاملات المسجلة',
                            value:
                                '${_summary['configuredIntegrations'] ?? '—'}',
                            icon: Icons.link),
                        FoundationMetric(
                            title: 'عمليات مكتملة',
                            value: '${_summary['completedOperations'] ?? '—'}',
                            icon: Icons.task_alt),
                      ]),
                      ListTile(
                          title: Text(
                              'معلقة منذ ${_summary['staleAfterMinutes'] ?? '—'} دقيقة فأكثر'),
                          subtitle: const Text(
                              'مؤشر للمراجعة اليدوية، لا يعني فشل العملية'),
                          trailing: Text(
                              '${_summary['stalePendingOperations'] ?? '—'}')),
                      if (_summary['policy'] is Map)
                        Card(
                            child: ListTile(
                                title: const Text('سياسة الإنجازات والمراقبة'),
                                subtitle: Text(
                                    'نقاط النشاط: ${_summary['policy']['pointsPerActivity']} • المراجعة: ${_summary['policy']['revision']}'),
                                trailing: IconButton(
                                    onPressed: _busy ? null : _editPolicy,
                                    icon: const Icon(Icons.tune),
                                    tooltip: 'تعديل السياسة'))),
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: AcademyDropdownFormField<String>(
                              isExpanded: true,
                              initialValue: _operationStatus,
                              decoration: const InputDecoration(
                                  labelText: 'تصفية سجل العمليات'),
                              items: const [
                                DropdownMenuItem(
                                    value: 'all', child: Text('الجميع')),
                                DropdownMenuItem(
                                    value: 'pending', child: Text('معلقة')),
                                DropdownMenuItem(
                                    value: 'failed', child: Text('فاشلة')),
                                DropdownMenuItem(
                                    value: 'completed', child: Text('مكتملة'))
                              ],
                              onChanged: _busy
                                  ? null
                                  : (value) {
                                      if (value == null) return;
                                      setState(() {
                                        _operationStatus = value;
                                        _operations = [];
                                        _operationsCursor = null;
                                      });
                                      _refresh();
                                    })),
                      if (!_busy && _operations.isEmpty && _error == null)
                        const ListTile(
                            title: HorizonInlineEmpty('لا توجد عمليات مطابقة')),
                      const Divider(),
                      ..._operations.map((o) => ListTile(
                          title: Text(
                              '${o['kind'] ?? 'عملية'} • ${o['status'] ?? ''}'),
                          subtitle: Text('${o['id'] ?? ''}'),
                          trailing: TextButton(
                              onPressed: _busy ? null : () => _inspect(o),
                              child: const Text('فحص')))),
                      if (_operationsCursor != null)
                        TextButton(
                            onPressed: _busy ? null : () => _next(false),
                            child: const Text('تحميل المزيد')),
                    ]),
                    ListView(children: [
                      ..._privacy.map((p) => Card(
                              child: Column(children: [
                            ListTile(
                                title: Text('${p['kind']} • ${p['status']}'),
                                subtitle: Text(
                                    '${p['uid'] ?? ''}\n${p['note'] ?? ''}')),
                            if (p['status'] == 'submitted' ||
                                p['status'] == 'in_review')
                              HorizonFlow(spacing: 8, children: [
                                if (p['status'] == 'submitted')
                                  TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _review(p, 'in_review'),
                                      child: const Text('بدء المراجعة')),
                                if (p['status'] == 'in_review')
                                  TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _review(p, 'resolved'),
                                      child: const Text('إنهاء المراجعة')),
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _review(p, 'rejected'),
                                    child: const Text('رفض الطلب')),
                              ]),
                          ]))),
                      if (_privacyCursor != null)
                        TextButton(
                            onPressed: _busy ? null : () => _next(true),
                            child: const Text('تحميل المزيد')),
                    ]),
                    ListView(padding: const EdgeInsets.all(12), children: [
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.lock_outline),
                              title: const Text('مركز التعافي المؤسسي'),
                              subtitle: const Text(
                                  'إجراءات مشفرة، تجربة استعادة محلية، وجرد احتفاظ دون حذف'),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const FoundationRecoveryOperationsScreen())))),
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: FilledButton.icon(
                              onPressed: _busy ? null : _backup,
                              icon: const Icon(Icons.backup),
                              label: const Text('نسخ الإعدادات والسياسة'))),
                      const ListTile(
                          title: Text('نسخ إعدادات النظام فقط'),
                          subtitle: Text(
                              'تشمل النسخ الجديدة سياسة الإنجازات والمراقبة؛ لا تشمل قواعد بيانات الطلاب أو ملفاتهم أو حساباتهم.')),
                      ..._backups.map((b) => ListTile(
                          title: Text('${b['id']}'),
                          subtitle: Text(
                              '${b['createdAt'] ?? ''} • ${b['includesGovernance'] == true ? 'إعدادات وإنجازات وحوكمة' : b['includesPolicy'] == true ? 'إعدادات وسياسة' : 'إعدادات فقط'}'),
                          trailing: TextButton(
                              onPressed: _busy ? null : () => _restore(b),
                              child: const Text('معاينة واستعادة')))),
                    ]),
                    ListView(children: [
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: FilledButton.icon(
                              onPressed:
                                  _busy ? null : () => _editIntegration(),
                              icon: const Icon(Icons.add_link),
                              label: const Text('إضافة تكامل'))),
                      ..._integrations.map((i) => Card(
                          child: ListTile(
                              title: Text('${i['service']}'),
                              subtitle: Text(
                                  '${i['enabled'] == true ? 'مفعّل' : 'معطّل'} • ${i['endpoint'] ?? ''}'),
                              trailing: IconButton(
                                  onPressed:
                                      _busy ? null : () => _editIntegration(i),
                                  icon: const Icon(Icons.edit),
                                  tooltip: 'تعديل')))),
                      const ListTile(
                          title: Text('بيانات التكاملات'),
                          subtitle: Text(
                              'مفاتيح الخدمات السرية غير متاحة من هذه الواجهة.')),
                    ]),
                    ListView(padding: const EdgeInsets.all(12), children: [
                      AcademyDropdownFormField<String>(
                          isExpanded: true,
                          initialValue: _releaseChannel,
                          decoration:
                              const InputDecoration(labelText: 'قناة الإصدار'),
                          items: const [
                            DropdownMenuItem(
                                value: 'stable', child: Text('مستقر')),
                            DropdownMenuItem(
                                value: 'beta', child: Text('تجريبي')),
                            DropdownMenuItem(
                                value: 'internal', child: Text('داخلي'))
                          ],
                          onChanged: _busy
                              ? null
                              : (v) {
                                  if (v == null) return;
                                  setState(() {
                                    _releaseChannel = v;
                                    _release = null;
                                  });
                                  _refresh();
                                }),
                      if (_release != null)
                        Card(
                            child: ListTile(
                                title: Text('الإصدار ${_release!['version']}'),
                                subtitle: Text(
                                    'أدنى بناء: ${_release!['minBuild']}\n${_release!['notes'] ?? ''}'))),
                      if (_release == null)
                        const ListTile(
                            title:
                                Text('لا توجد بيانات إصدار محملة لهذه القناة')),
                      FilledButton.icon(
                          onPressed:
                              _busy || _error != null ? null : _editRelease,
                          icon: const Icon(Icons.publish),
                          label: const Text('تعديل ونشر بيانات الإصدار')),
                    ]),
                  ])),
                ]),
              )));
}
