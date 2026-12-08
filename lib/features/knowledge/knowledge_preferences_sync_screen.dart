import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'dart:async';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/session_bound_callable.dart';
import '../../core/storage/local_store.dart';
import '../../core/knowledge/knowledge_preferences_sync.dart';
import '../../core/knowledge/knowledge_preferences_coordinator.dart';
import '../../core/knowledge/knowledge_preferences_resolution.dart';
import '../../core/knowledge/knowledge_templates.dart';
import '../administration/foundation_report_design.dart';
import '../../core/knowledge/sync_session_lease.dart';
import 'widgets/sync_run_monitor_card.dart';

/// Opt-in foreground synchronization of the private template catalog. Never
/// deletes templates or silently selects a winner for a same-ID conflict.
class KnowledgePreferencesSyncScreen extends StatelessWidget {
  const KnowledgePreferencesSyncScreen(
      {super.key, required this.store, required this.uid});

  final LocalStore store;
  final String uid;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مركز مزامنة القوالب',
      builder: (_) =>
          _KnowledgePreferencesSyncScreenBody(store: store, uid: uid));
}

class _KnowledgePreferencesSyncScreenBody extends StatefulWidget {
  const _KnowledgePreferencesSyncScreenBody(
      {required this.store, required this.uid});

  final LocalStore store;
  final String uid;

  @override
  State<_KnowledgePreferencesSyncScreenBody> createState() => _SyncState();
}

class _SyncState extends State<_KnowledgePreferencesSyncScreenBody>
    with WidgetsBindingObserver {
  late final coordinator = KnowledgePreferencesCoordinator.of(widget.store);
  bool appAuto = false;
  late final SyncSessionLease session;
  final api = FirebaseFunctions.instanceFor(region: 'us-central1');
  Timer? timer;
  StreamSubscription<User?>? accountSubscription;
  bool enabled = false, busy = false, locked = false, foreground = true;
  int? revision;
  String viewChoice = 'remote';
  KnowledgePreferencesResolution? preview;
  Map<String, dynamic>? previewInput;
  String? expectedCatalog, expectedView;
  List<Map<String, dynamic>> conflictRows = [];
  void clearPreview() {
    preview = null;
    previewInput = null;
    expectedCatalog = null;
    expectedView = null;
    conflictRows = [];
  }

  bool get previewCurrent =>
      same &&
      widget.store.read(KnowledgeTemplates.key) == expectedCatalog &&
      widget.store.read(KnowledgeTemplates.viewKey) == expectedView;
  DateTime? lastSuccess;
  String status =
      'لم تبدأ المزامنة. لن تُرسل بيانات دون تفعيلها أو الضغط على زر المزامنة.';
  bool get same =>
      mounted &&
      !locked &&
      session.active &&
      widget.store.activeAccount == widget.uid &&
      FirebaseAuth.instance.currentUser?.uid == widget.uid;
  bool get visible =>
      same && foreground && (ModalRoute.of(context)?.isCurrent ?? false);
  @override
  void initState() {
    super.initState();
    session = SyncSessionLease(
        uid: widget.uid,
        current: () => FirebaseAuth.instance.currentUser?.uid,
        changes: FirebaseAuth.instance.authStateChanges().map((u) => u?.uid));
    WidgetsBinding.instance.addObserver(this);
    coordinator.enterManual();
    appAuto = coordinator.enabled(widget.uid);
    final state = WidgetsBinding.instance.lifecycleState;
    foreground = state == null || state == AppLifecycleState.resumed;
    accountSubscription = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != widget.uid) _lock();
    }, onError: (Object _) {
      if (mounted) _lock();
    });
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (enabled && visible && !busy) unawaited(sync());
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    accountSubscription?.cancel();
    unawaited(session.close());
    coordinator.leaveManual();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground && enabled && visible && !busy) unawaited(sync());
  }

  void _lock() {
    if (!mounted) return;
    timer?.cancel();
    setState(() {
      locked = true;
      enabled = false;
      revision = null;
      lastSuccess = null;
      status = 'انتهت الجلسة.';
      clearPreview();
    });
  }

  Future<void> sync() async {
    if (!visible || busy || preview != null || coordinator.busy) return;
    setState(() {
      busy = true;
      status = 'قراءة النسختين والتحقق من التعارضات...';
    });
    bool localUnchanged(String? raw, String? view) =>
        same &&
        widget.store.read(KnowledgeTemplates.key) == raw &&
        widget.store.read(KnowledgeTemplates.viewKey) == view;
    try {
      final raw = widget.store.read(KnowledgeTemplates.key),
          view = widget.store.read(KnowledgeTemplates.viewKey);
      final local = widget.store.readRecords(KnowledgeTemplates.key);
      final payload = KnowledgePreferencesSnapshot.encode(local, view);
      final response =
          await api.sessionCallable('knowledgeReadPreferences').call();
      if (!same) return;
      final remote = KnowledgePreferencesSnapshot.parse(response.data);
      // Validate the union on-device before any cloud write. This detects
      // incompatible legacy payloads, duplicate/conflicting IDs and limits.
      remote.addTo(local);
      if (!visible || !localUnchanged(raw, view)) {
        throw const FormatException('Local state changed');
      }
      final result = await api
          .sessionCallable('knowledgeMergePreferences')
          .call({
        'payload': payload,
        'expectedRevision': remote.revision,
        'viewChoice': 'remote'
      });
      if (!same) return;
      final merged = KnowledgePreferencesSnapshot.parse(result.data);
      if (!localUnchanged(raw, view)) {
        throw const FormatException('Local state changed after cloud commit');
      }
      final next = merged.addTo(local);
      if (next.length != local.length) {
        // The store captures account-scoped keys synchronously. Its write queue
        // checks both raw values before changing only the template catalog.
        await widget.store.writeKnowledgePreferences(
            uid: widget.uid,
            catalog: jsonEncode(next),
            view: view,
            expectedCatalog: raw,
            expectedView: view,
            stillValid: () => same && foreground);
      }
      if (!same) return;
      setState(() {
        revision = merged.revision;
        lastSuccess = DateTime.now();
        status =
            'تم دمج القوالب دون حذف؛ أضيف ${next.length - local.length} إلى الجهاز. إعداد العرض المحلي لم يتغير.';
      });
    } catch (e) {
      if (!same) return;
      if (e is FirebaseFunctionsException &&
          const ['permission-denied', 'unauthenticated'].contains(e.code)) {
        _lock();
        return;
      }
      setState(() {
        enabled = false;
        status =
            'توقفت المزامنة. قد يكون السبب تعارضًا أو تغيرًا محليًا أو خللًا بالاتصال. لم تُحذف القوالب؛ قد يكون الدمج السحابي قد تم قبل الخطأ. راجع النسختين ثم أعد المحاولة.';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> prepareResolution() async {
    if (!visible || busy || coordinator.busy) return;
    setState(() {
      enabled = false;
      busy = true;
      clearPreview();
      status = 'جاري إعداد معاينة دون كتابة...';
    });
    try {
      final raw = widget.store.read(KnowledgeTemplates.key),
          view = widget.store.read(KnowledgeTemplates.viewKey);
      final local = widget.store.readRecords(KnowledgeTemplates.key);
      final payload = KnowledgePreferencesSnapshot.encode(local, view);
      final response =
          await api.sessionCallable('knowledgeReadPreferences').call();
      if (!same) return;
      final remote = KnowledgePreferencesSnapshot.parse(response.data);
      if (!visible ||
          widget.store.read(KnowledgeTemplates.key) != raw ||
          widget.store.read(KnowledgeTemplates.viewKey) != view) {
        throw const FormatException('Local state changed');
      }
      final input = <String, dynamic>{
        'payload': payload,
        'expectedRevision': remote.revision,
        'viewChoice': viewChoice
      };
      final proposed = await api
          .sessionCallable('knowledgePreviewPreferencesResolution')
          .call(input);
      if (!same) return;
      final plan = KnowledgePreferencesResolution.parse(proposed.data,
          remote: remote,
          local: local,
          localView: view,
          viewChoice: viewChoice);
      if (!visible ||
          widget.store.read(KnowledgeTemplates.key) != raw ||
          widget.store.read(KnowledgeTemplates.viewKey) != view) {
        throw const FormatException('Local state changed');
      }
      setState(() {
        preview = plan;
        previewInput = input;
        expectedCatalog = raw;
        expectedView = view;
        conflictRows =
            local.where((row) => plan.copies.containsKey(row['id'])).toList();
        status = 'المعاينة جاهزة. لم تُكتب أي بيانات بعد.';
      });
    } catch (e) {
      if (same) {
        if (e is FirebaseFunctionsException &&
            const ['permission-denied', 'unauthenticated'].contains(e.code)) {
          _lock();
          return;
        }
        setState(() => status =
            'تعذرت المعاينة؛ افحص الاتصال وحدود القوالب أو أعد المحاولة. لم يبدأ الدمج.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> applyResolution() async {
    final plan = preview, input = previewInput;
    if (!visible || busy || coordinator.busy || plan == null || input == null) {
      return;
    }
    if (!previewCurrent) {
      setState(() {
        clearPreview();
        status = 'تغيرت البيانات المحلية؛ أنشئ معاينة جديدة.';
      });
      return;
    }
    setState(() {
      busy = true;
      status = 'جاري التحقق واعتماد المعاينة...';
    });
    try {
      final response = await api
          .sessionCallable('knowledgeResolvePreferences')
          .call({...input, 'token': plan.token});
      if (!same) return;
      final committed = plan.verifyCommit(response.data);
      if (!previewCurrent) {
        throw const FormatException('Local state changed after cloud commit');
      }
      await widget.store.writeKnowledgePreferences(
          uid: widget.uid,
          catalog: jsonEncode(committed.templates),
          view: committed.view,
          expectedCatalog: expectedCatalog,
          expectedView: expectedView,
          stillValid: () => same && foreground);
      if (!same) return;
      setState(() {
        revision = committed.revision;
        lastSuccess = DateTime.now();
        clearPreview();
        status =
            'اكتملت المزامنة اليدوية؛ حُفظت النسختان عند التعارض وطُبق إعداد العرض المختار.';
      });
    } catch (e) {
      if (same) {
        if (e is FirebaseFunctionsException &&
            const ['permission-denied', 'unauthenticated'].contains(e.code)) {
          _lock();
          return;
        }
        setState(() {
          clearPreview();
          status =
              'توقف الاعتماد. ربما تم الحفظ السحابي قبل الخطأ؛ لم نستبدل بيانات محلية متغيرة. أنشئ معاينة جديدة لاستكمال المزامنة.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String describeView(String? raw) {
    final v = KnowledgeTemplates.readView(raw);
    return '${v['layout'] == 'cards' ? 'بطاقات' : 'قائمة'} · ${v['density'] == 'compact' ? 'مضغوط' : 'مريح'} · ${(v['fields'] as List).length} حقول';
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('مركز مزامنة القوالب')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                              'مزامنة خاصة بالحساب دون حذف أو استبدال تلقائي'),
                          Text(status),
                          if (revision != null)
                            Text('المراجعة السحابية: $revision'),
                          if (lastSuccess != null)
                            Text('آخر نجاح: $lastSuccess'),
                          if (busy) const LinearProgressIndicator(),
                          SwitchListTile(
                              value: enabled,
                              title: const Text('مزامنة تلقائية في هذه الصفحة'),
                              subtitle: const Text(
                                  'كل 30 ثانية أثناء عرض الصفحة؛ تتوقف عند الإغلاق أو التعارض.'),
                              onChanged: !same || busy || preview != null
                                  ? null
                                  : (v) {
                                      setState(() => enabled = v);
                                      if (v) unawaited(sync());
                                    }),
                          SwitchListTile(
                              value: appAuto,
                              title: const Text(
                                  'مزامنة أثناء استخدام بقية التطبيق'),
                              subtitle: const Text(
                                  'كل دقيقتين في الواجهة النشطة فقط. تتوقف عند التعارض أو الخطأ؛ لا تعمل عند إغلاق التطبيق.'),
                              onChanged: !same || busy || preview != null
                                  ? null
                                  : (v) async {
                                      try {
                                        await coordinator.setEnabled(
                                            widget.uid, v);
                                        if (same) setState(() => appAuto = v);
                                      } catch (_) {
                                        if (same) {
                                          setState(() => status =
                                              'تعذر تغيير إعداد المزامنة.');
                                        }
                                      }
                                    }),
                          FilledButton.icon(
                              onPressed: !same || busy || preview != null
                                  ? null
                                  : sync,
                              icon: const Icon(Icons.sync),
                              label: const Text('مزامنة الآن')),
                        ]))),
            if (same)
              SyncRunMonitorCard(
                  monitor: coordinator.monitor,
                  uid: widget.uid,
                  allowed: () => same,
                  title: 'سجل محاولات مزامنة القوالب'),
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('حل التعارضات وإعداد العرض',
                              style: Theme.of(context).textTheme.titleLarge),
                          const Text(
                              'معاينة يدوية تحفظ القالب السحابي بمعرفه الأصلي، وتحتفظ بالمحلي المختلف بمعرف جديد. قد يظهر قالبان بالعنوان نفسه. لن تُحذف أي نسخة.'),
                          const SizedBox(height: 12),
                          AcademyDropdown<String>(
                              value: viewChoice,
                              isExpanded: true,
                              onChanged: !same || busy
                                  ? null
                                  : (value) {
                                      if (value != null) {
                                        setState(() {
                                          viewChoice = value;
                                          clearPreview();
                                          status =
                                              'اختر المعاينة للتحقق من الإعداد الجديد.';
                                        });
                                      }
                                    },
                              items: const [
                                DropdownMenuItem(
                                    value: 'remote',
                                    child: Text('اعتماد إعداد العرض السحابي')),
                                DropdownMenuItem(
                                    value: 'local',
                                    child: Text('اعتماد إعداد العرض المحلي'))
                              ]),
                          OutlinedButton.icon(
                              onPressed:
                                  !same || busy ? null : prepareResolution,
                              icon: const Icon(Icons.preview),
                              label: const Text('معاينة حفظ النسختين')),
                          if (preview != null) ...[
                            const Divider(),
                            Text(
                                'المراجعة الأساسية: ${preview!.baseRevision} — القوالب بعد الدمج: ${preview!.snapshot.templates.length}'),
                            Text('نسخ التعارض: ${preview!.copies.length}'),
                            Text(
                                'العرض المختار: ${describeView(preview!.snapshot.view)}'),
                            for (final row in conflictRows)
                              ExpansionTile(
                                  leading: const Icon(Icons.copy),
                                  title: Text(row['title'].toString()),
                                  subtitle: const Text(
                                      'ستُحفظ النسختان؛ اضغط للمقارنة'),
                                  children: [
                                    ListTile(
                                        title: Text('المحلي: ${row['title']}'),
                                        subtitle: SelectableText(
                                            row['markdown'].toString())),
                                    ListTile(
                                        title: Text(
                                            'السحابي: ${preview!.snapshot.templates.firstWhere((t) => t['id'] == row['id'])['title']}'),
                                        subtitle: SelectableText(preview!
                                            .snapshot.templates
                                            .firstWhere((t) =>
                                                t['id'] ==
                                                row['id'])['markdown']
                                            .toString())),
                                  ]),
                            HorizonFlow(spacing: 8, runSpacing: 8, children: [
                              FilledButton.icon(
                                  onPressed:
                                      !same || busy ? null : applyResolution,
                                  icon: const Icon(Icons.check),
                                  label:
                                      const Text('اعتماد المعاينة وتطبيقها')),
                              TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => setState(() {
                                            clearPreview();
                                            status =
                                                'أُلغيت المعاينة دون كتابة.';
                                          }),
                                  child: const Text('إلغاء المعاينة'))
                            ]),
                          ],
                        ]))),
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        'تُنقل القوالب إلى نسخة Firebase الخاصة بحسابك وتُضاف القوالب المفقودة إلى الجهاز. لا يُزامَن إعداد العرض تلقائيًا؛ يمكن مزامنته صراحة باستخدام المعاينة اليدوية أعلاه. لا تشمل العملية المستندات أو ملفات الطلاب أو قوالب حساب آخر.'))),
          ])));
}
