import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/knowledge/local_share_draft/flush_policy.dart';
import '../../core/knowledge/revision_poll_policy.dart';
import 'dart:async';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/knowledge/knowledge_collaboration_client.dart';
import '../../core/knowledge/knowledge_shared_revision.dart';
import '../../core/knowledge/markdown_edit.dart';
import '../../core/knowledge/knowledge_share_resolution_request.dart';
import '../../core/knowledge/sync_session_lease.dart';
import 'widgets/share_resolution_dialog.dart';
import 'widgets/private_share_draft_dialog.dart';
import '../../core/knowledge/knowledge_private_share_draft.dart';
import '../../core/knowledge/knowledge_share_edit_receipt.dart';
import '../../core/knowledge/private_draft_checkpoint.dart';
import 'widgets/knowledge_account_fence.dart';
import 'widgets/document_tools_action.dart';
import 'widgets/document_preview_panel.dart';
import 'widgets/share_editor_status_panel.dart';
import '../../core/knowledge/knowledge_share_presence.dart';
import 'widgets/share_presence_panel.dart';
import 'widgets/share_receipt_history_dialog.dart';
import '../../core/knowledge/local_share_draft/vault.dart';
import '../../core/knowledge/local_share_draft/snapshot.dart';
import 'widgets/local_share_draft_dialog.dart';
import '../administration/foundation_report_design.dart';

/// Foreground collaboration with explicit private cloud draft checkpoints.
class KnowledgeSharedEditorScreen extends StatefulWidget {
  const KnowledgeSharedEditorScreen(
      {super.key,
      required this.client,
      required this.id,
      required this.initial,
      this.showManagementActions = true});
  final KnowledgeCollaborationClient client;
  final String id;
  final KnowledgeSharedRevision initial;
  final bool showManagementActions;
  @override
  State<KnowledgeSharedEditorScreen> createState() => _SharedEditorState();
}

class _SharedEditorState extends State<KnowledgeSharedEditorScreen>
    with WidgetsBindingObserver {
  late KnowledgeSharedRevision base = widget.initial;
  KnowledgeSharedRevision? remote;
  late final title = TextEditingController(text: base.title);
  late final body = TextEditingController(text: base.markdown);
  Timer? saveTimer, pollTimer, fastTimer;
  bool fastPolling = false;
  int fastFailures = 0, fastEpoch = 0;
  void _scheduleFastPoll() {
    fastTimer?.cancel();
    if (!active || !foreground || !fastPolling) return;
    final epoch = fastEpoch;
    fastTimer = Timer(RevisionPollPolicy.delay(fastFailures), () async {
      if (!active || !foreground || !fastPolling || epoch != fastEpoch) return;
      if (visible && !busy && !resolving && !confirming) {
        await _refresh(accelerated: true);
      }
      if (mounted && epoch == fastEpoch) _scheduleFastPoll();
    });
  }

  void _toggleFastPoll(bool enabled) {
    fastEpoch++;
    fastTimer?.cancel();
    setState(() {
      fastPolling = enabled;
      fastFailures = 0;
    });
    if (enabled) _scheduleFastPoll();
  }

  StreamSubscription<User?>? accountSubscription;
  bool busy = false, auto = false, blocked = false, conflict = false;
  bool showPreview = false;
  KnowledgeSharedRevision? mergePreview;
  String? mergeApproval;
  int? mergeObservedRevision;
  late final SyncSessionLease session;
  final FocusNode bodyFocus = FocusNode();
  bool resolving = false;
  String? pendingOperation;
  bool pendingStorageError = false;
  bool get uncertain => pendingOperation != null || pendingStorageError;
  PrivateDraftCheckpoint? checkpoint;
  String checkpointStatus = 'الحفظ الخاص التلقائي متوقف';
  Timer? checkpointTimer;
  bool presenceEnabled = false, presenceBusy = false, presenceError = false;
  int presenceEpoch = 0;
  String? presenceSession;
  Future<void> _leavePresence(String? id) async {
    if (id == null || !active) return;
    try {
      await widget.client.pulseDevicePresence(widget.id, id, 'leave');
    } catch (_) {/* TTL is the fallback. */}
  }

  KnowledgeSharePresence? peer;
  Timer? presenceExpiry;
  void _clearPresence() {
    presenceEpoch++;
    presenceExpiry?.cancel();
    peer = null;
    presenceError = false;
  }

  Future<void> _pulsePresence() async {
    if (!visible ||
        !presenceEnabled ||
        presenceBusy ||
        presenceSession == null) {
      return;
    }
    final epoch = presenceEpoch,
        id = presenceSession!,
        watch = Stopwatch()..start();
    presenceBusy = true;
    try {
      final result = await widget.client.pulseDevicePresence(
          widget.id, id, base.canEdit && dirty ? 'editing' : 'viewing');
      if (!visible || !presenceEnabled || epoch != presenceEpoch) return;
      final remaining = result.remainingMs - watch.elapsedMilliseconds;
      presenceExpiry?.cancel();
      setState(() {
        presenceError = false;
        peer = result.active && remaining > 0 ? result : null;
      });
      if (remaining > 0) {
        presenceExpiry = Timer(Duration(milliseconds: remaining), () {
          if (mounted && epoch == presenceEpoch) setState(() => peer = null);
        });
      }
    } catch (_) {
      if (active && epoch == presenceEpoch) {
        setState(() {
          peer = null;
          presenceError = true;
        });
      }
    } finally {
      presenceBusy = false;
      if (active && (!presenceEnabled || presenceSession != id)) {
        unawaited(_leavePresence(id));
      }
    }
  }

  Future<void> _togglePresence(bool enabled) async {
    if (!visible) return;
    final previous = presenceSession;
    setState(() {
      _clearPresence();
      presenceEnabled = enabled;
      presenceSession =
          enabled ? KnowledgeShareEditReceipt.newOperationId() : null;
    });
    if (enabled) {
      await _pulsePresence();
    } else if (!presenceBusy) {
      await _leavePresence(previous);
    }
  }

  Future<void> _receiptHistory() async {
    if (!visible || busy || !base.canEdit) return;
    await showDialog<void>(
        context: context,
        builder: (_) => ShareReceiptHistoryDialog(
            client: widget.client,
            id: widget.id,
            guard: () => active && foreground));
  }

  void _loadPending() {
    if (!active) return;
    try {
      pendingOperation = widget.client.pending.read(widget.id);
      pendingStorageError = false;
    } catch (_) {
      pendingStorageError = true;
    }
  }

  void _stopCheckpoint([String message = 'الحفظ الخاص التلقائي متوقف']) {
    checkpointTimer?.cancel();
    checkpoint = null;
    checkpointStatus = message;
  }

  Future<void> _enableCheckpoint(bool enabled) async {
    if (!visible || busy || resolving || !base.canEdit) return;
    if (!enabled) {
      setState(_stopCheckpoint);
      return;
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حفظ مسودة خاصة تلقائيًا؟'),
                content: const Text(
                    'تُرسل التعديلات إلى حسابك بعد 5 ثوانٍ من التوقف عن الكتابة أثناء عرض المحرر. لا تُنشر للمشاركين. ليست مشفرة من طرف إلى طرف. يتوقف الحفظ عند تعارض نسخة أخرى أو انقطاع الاتصال. لا يعمل بعد إغلاق الشاشة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تفعيل'))
                ]));
    if (!visible || busy || ok != true) return;
    final sentBase = base, sentTitle = title.text, sentBody = body.text;
    saveTimer?.cancel();
    setState(() {
      busy = true;
      auto = false;
    });
    try {
      final state = await widget.client.readPrivateDraft(widget.id);
      if (!active ||
          !foreground ||
          base != sentBase ||
          title.text != sentTitle ||
          body.text != sentBody) {
        return;
      }
      final draft = PrivateDraftCheckpoint.start(
          state, base.revision, sentTitle, sentBody);
      // An empty remote slot has no saved content; force the first dirty checkpoint.
      final initial = state.draft == null
          ? PrivateDraftCheckpoint(
              draft.version, base.revision, base.title, base.markdown)
          : draft;
      setState(() {
        checkpoint = initial;
        checkpointStatus = state.draft == null
            ? 'تم التفعيل؛ لم تُحفظ مسودة بعد.'
            : 'تم التفعيل؛ المسودة المطابقة محفوظة.';
      });
    } catch (_) {
      if (active) {
        setState(() => _stopCheckpoint(
            'راجع المسودة الخاصة الموجودة أو الاتصال قبل التفعيل.'));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        _schedule();
      }
    }
  }

  void _scheduleCheckpoint() {
    checkpointTimer?.cancel();
    final saved = checkpoint;
    if (saved != null &&
        visible &&
        !busy &&
        !resolving &&
        !confirming &&
        base.canEdit &&
        dirty &&
        saved.differs(base.revision, title.text, body.text)) {
      checkpointTimer =
          Timer(const Duration(seconds: 5), () => unawaited(_saveCheckpoint()));
    }
  }

  Future<void> _saveCheckpoint() async {
    final saved = checkpoint;
    if (saved == null ||
        !visible ||
        busy ||
        resolving ||
        confirming ||
        !base.canEdit ||
        !dirty ||
        !saved.differs(base.revision, title.text, body.text)) {
      return;
    }
    final revision = base.revision,
        sentTitle = title.text,
        sentBody = body.text;
    if (!PrivateDraftCheckpoint.validContent(sentTitle, sentBody)) {
      setState(() => _stopCheckpoint('تجاوزت المسودة حد الحجم.'));
      return;
    }
    setState(() => busy = true);
    try {
      final result = await widget.client.savePrivateDraft(
          widget.id, saved.version, revision, sentTitle, sentBody);
      if (!active || checkpoint != saved) return;
      final next = saved.confirmed(result, revision, sentTitle, sentBody);
      setState(() {
        checkpoint = next;
        checkpointStatus = 'حُفظت المسودة الخاصة ${next.version} دون نشر.';
      });
    } catch (_) {
      if (active) {
        setState(() => _stopCheckpoint(
            'لم تُؤكد المسودة؛ راجع النسخة الخاصة قبل إعادة التفعيل.'));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        _scheduleCheckpoint();
      }
    }
  }

  LocalShareDraftSession? localDraft;
  Timer? localTimer;
  bool localWriting = false;
  String localStatus = 'الحفظ المشفر المحلي متوقف';
  void _stopLocal([String message = 'الحفظ المشفر المحلي متوقف']) {
    localTimer?.cancel();
    localDraft = null;
    localStatus = message;
  }

  void _scheduleLocal() {
    localTimer?.cancel();
    final saved = localDraft;
    if (saved != null &&
        visible &&
        base.canEdit &&
        dirty &&
        !localWriting &&
        saved.snapshot?.sameContent(base, title.text, body.text) != true) {
      localTimer =
          Timer(const Duration(seconds: 3), () => unawaited(_saveLocal()));
    }
  }

  Future<bool> _saveLocal({bool transitionFlush = false}) async {
    final saved = localDraft;
    if (saved == null ||
        !LocalDraftFlushPolicy.canStart(
            active: active,
            foreground: foreground,
            transitionFlush: transitionFlush,
            editable: base.canEdit,
            dirty: dirty,
            writing: localWriting,
            unlocked: true)) {
      return false;
    }
    if (saved.snapshot?.sameContent(base, title.text, body.text) == true) {
      return true;
    }
    localWriting = true;
    try {
      final value =
          LocalShareDraftSnapshot.capture(base, title.text, body.text);
      await saved.save(
          value,
          () => LocalDraftFlushPolicy.canFinish(
              active: active,
              editable: base.canEdit,
              sameVault: localDraft == saved));
      if (active && localDraft == saved) {
        setState(() => localStatus = 'حُفظت نسخة محلية مشفرة دون نشر.');
      }
      return true;
    } catch (_) {
      if (active && localDraft == saved) {
        setState(() => _stopLocal(
            'لم يُؤكد الحفظ المحلي؛ راجع النسخة المشفرة أو مساحة التخزين.'));
      }
      return false;
    } finally {
      localWriting = false;
      if (mounted) _scheduleLocal();
    }
  }

  Future<void> _openLocalDraft() async {
    if (!visible || busy || resolving || localWriting || !base.canEdit) return;
    final store = widget.client.store;
    if (store == null) {
      setState(() => localStatus = 'التخزين المحلي غير متاح.');
      return;
    }
    final vault = LocalShareDraftVault(store, widget.client.uid);
    saveTimer?.cancel();
    checkpointTimer?.cancel();
    localTimer?.cancel();
    setState(() {
      busy = true;
      auto = false;
      _stopCheckpoint();
      _stopLocal();
    });
    try {
      final before = await widget.client.poll(widget.id, base);
      if (!active || !foreground) return;
      if (!before.canEdit) {
        setState(() => _apply(before));
        return;
      }
      final existing = vault.read(widget.id, () => active && foreground);
      if (dirty && existing != null) {
        if (!mounted) return;
        final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('مراجعة المسودة المحلية'),
                    content: const Text(
                        'استعادة نسخة محفوظة قد تستبدل التعديلات الحالية في المحرر. تابع فقط بعد حفظ التعديلات التي تريد الاحتفاظ بها.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('متابعة'))
                    ]));
        if (ok != true || !active || !foreground) return;
      }
      if (!mounted) return;
      final opened = await showDialog<LocalShareDraftSession>(
          context: context,
          barrierDismissible: false,
          builder: (_) => KnowledgeAccountFence(
              account: widget.client.uid,
              child: LocalShareDraftDialog(
                  vault: vault,
                  share: widget.id,
                  guard: () => active && foreground,
                  existing: existing)));
      if (!active || !foreground || opened == null) return;
      final latest = await widget.client.poll(widget.id, before);
      if (!active || !foreground) return;
      if (!latest.canEdit) {
        setState(() => _apply(latest));
        return;
      }
      final snapshot = opened.snapshot;
      if (snapshot != null) {
        final original = snapshot.restoreBase(latest);
        setState(() {
          _apply(original);
          applying = true;
          title.text = snapshot.title;
          body.text = snapshot.markdown;
          applying = false;
          _observedTitle = title.text;
          _observedBody = body.text;
          remote = latest.revision == original.revision ? null : latest;
          conflict = remote != null;
          status = conflict
              ? 'استُعيدت مسودة محلية قديمة؛ حل التعارض قبل النشر.'
              : 'استُعيدت المسودة المحلية؛ لم تنشر.';
        });
      } else if (latest.revision != base.revision) {
        if (dirty) {
          setState(() {
            remote = latest;
            conflict = true;
          });
        } else {
          setState(() => _apply(latest));
        }
      }
      setState(() {
        localDraft = opened;
        localStatus =
            'الحفظ المشفر المحلي مفعّل أثناء التحرير وعند الانتقال للخلفية قدر ما تسمح به المنصة.';
      });
    } catch (e) {
      if (active) {
        _error(e);
        if (active) {
          setState(() => localStatus =
              'تعذر فتح النسخة المحلية أو التحقق من صلاحية المشاركة.');
        }
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        _scheduleLocal();
      }
    }
  }

  String? _observedTitle, _observedBody;
  bool foreground = true, applying = false, closing = false, confirming = false;
  String status = 'النسخة السحابية محملة';
  bool get dirty => base.differs(title.text, body.text);
  bool get active =>
      mounted &&
      !blocked &&
      !closing &&
      session.active &&
      widget.client.sameAccount;
  bool get visible =>
      active && foreground && (ModalRoute.of(context)?.isCurrent ?? false);
  @override
  void initState() {
    super.initState();
    session = SyncSessionLease(
        uid: widget.client.uid,
        current: () => FirebaseAuth.instance.currentUser?.uid,
        changes: FirebaseAuth.instance.authStateChanges().map((u) => u?.uid));
    _loadPending();
    if (uncertain) status = 'توجد عملية حفظ تحتاج مراجعة قبل الكتابة.';
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    foreground = state == null || state == AppLifecycleState.resumed;
    _observedTitle = title.text;
    _observedBody = body.text;
    title.addListener(_changed);
    body.addListener(_changed);
    accountSubscription = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != widget.client.uid) _lock();
    }, onError: (Object _) {
      if (mounted) _lock();
    });
    pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (visible && !busy && !resolving) {
        if (!fastPolling) unawaited(_refresh());
        unawaited(_pulsePresence());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      fastEpoch++;
      fastTimer?.cancel();
      saveTimer?.cancel();
      checkpointTimer?.cancel();
      localTimer?.cancel();
      if (state != AppLifecycleState.detached && mounted) {
        unawaited(_saveLocal(transitionFlush: true));
      }
      if (mounted) setState(_clearPresence);
    } else if (mounted) {
      _scheduleFastPoll();
      if (visible && !busy) {
        unawaited(_refresh());
        unawaited(_pulsePresence());
        _scheduleLocal();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    saveTimer?.cancel();
    checkpointTimer?.cancel();
    localTimer?.cancel();
    localDraft = null;
    fastTimer?.cancel();
    pollTimer?.cancel();
    presenceExpiry?.cancel();
    accountSubscription?.cancel();
    unawaited(session.close());
    bodyFocus.dispose();
    title.dispose();
    body.dispose();
    super.dispose();
  }

  void _lock() {
    if (!mounted || blocked) return;
    saveTimer?.cancel();
    _stopCheckpoint();
    _stopLocal();
    fastEpoch++;
    fastTimer?.cancel();
    pollTimer?.cancel();
    applying = true;
    title.clear();
    body.clear();
    applying = false;
    setState(() {
      _clearPresence();
      presenceEnabled = false;
      blocked = true;
      auto = false;
      remote = null;
      conflict = false;
      mergePreview = null;
      mergeApproval = null;
      mergeObservedRevision = null;
      showPreview = false;
      status = 'انتهت صلاحية الوصول. أعد فتح المشاركة.';
    });
  }

  void _changed() {
    if (!mounted || applying || blocked) return;
    if (_observedTitle == title.text && _observedBody == body.text) return;
    _observedTitle = title.text;
    _observedBody = body.text;
    setState(() {
      mergePreview = null;
      mergeApproval = null;
      mergeObservedRevision = null;
      status = 'تعديلات غير محفوظة';
    });
    _schedule();
  }

  void _schedule() {
    _scheduleCheckpoint();
    _scheduleLocal();
    saveTimer?.cancel();
    if (auto &&
        dirty &&
        !busy &&
        !resolving &&
        !confirming &&
        !conflict &&
        !uncertain &&
        base.canEdit &&
        visible) {
      saveTimer = Timer(const Duration(seconds: 3), () {
        if (visible) unawaited(_save());
      });
    }
  }

  void _apply(KnowledgeSharedRevision next) {
    if (!next.canEdit) _stopLocal();
    applying = true;
    title.text = next.title;
    body.text = next.markdown;
    applying = false;
    _observedTitle = title.text;
    _observedBody = body.text;
    base = next;
    remote = null;
    conflict = false;
    mergePreview = null;
    mergeApproval = null;
    mergeObservedRevision = null;
  }

  void _error(Object error) {
    if (!mounted || blocked) return;
    if (!widget.client.sameAccount ||
        !session.active ||
        (error is FirebaseFunctionsException &&
            const ['permission-denied', 'unauthenticated', 'not-found']
                .contains(error.code))) {
      _lock();
      return;
    }
    _loadPending();
    setState(() {
      auto = false;
      conflict = conflict ||
          (error is FirebaseFunctionsException && error.code == 'aborted');
      status = conflict
          ? 'تعارض في التعديل. النص المحلي محفوظ في المحرر. حدّث للمقارنة.'
          : 'تعذر التأكد من العملية. راجع الاتصال ثم حدّث أو أعد المحاولة.';
    });
  }

  Future<void> _refresh({bool accelerated = false}) async {
    if (!visible || busy || resolving || confirming) return;
    final epoch = fastEpoch;
    setState(() => busy = true);
    try {
      final next = await widget.client.poll(widget.id, base);
      if (!active) return;
      if (next.revision < base.revision) {
        throw const FormatException('Stale revision');
      }
      if (accelerated && epoch == fastEpoch) fastFailures = 0;
      if (!next.canEdit && base.canEdit) {
        // Do not expose a formerly editable draft after downgrade.
        setState(() {
          _stopCheckpoint();
          _apply(next);
          auto = false;
          status = 'تغيرت الصلاحية؛ القراءة فقط.';
        });
      } else if (!dirty) {
        setState(() {
          _apply(next);
          status = 'تم تحديث المراجعة ${next.revision}';
        });
      } else if (next.revision != base.revision) {
        setState(() {
          remote = next;
          if (mergeObservedRevision != next.revision) {
            mergePreview = null;
            mergeApproval = null;
            mergeObservedRevision = null;
          }
          status = mergePreview != null
              ? 'المراجعة المرتبطة بالمعاينة لم تتغير.'
              : 'وصلت مراجعة سحابية أحدث؛ احفظ للدمج الآمن أو قارن النسختين.';
        });
      } else {
        setState(() {
          conflict = false;
          remote = null;
          status = 'المراجعة السحابية لم تتغير؛ توجد تعديلات محلية.';
        });
      }
    } catch (e) {
      if (accelerated && epoch == fastEpoch) {
        fastFailures = (fastFailures + 1).clamp(0, 4).toInt();
      }
      _error(e);
    } finally {
      if (mounted) {
        setState(() => busy = false);
        _schedule();
      }
    }
  }

  Future<void> _save() async {
    if (!visible ||
        busy ||
        resolving ||
        confirming ||
        !dirty ||
        !base.canEdit ||
        conflict ||
        uncertain ||
        mergePreview != null) {
      return;
    }
    if (title.text.trim().isEmpty ||
        title.text.length > 180 ||
        utf8.encode(body.text).length > 300000) {
      setState(() {
        auto = false;
        status = 'العنوان مطلوب (حتى 180 حرفًا) والمحتوى حتى 300000 بايت.';
      });
      return;
    }
    final sentTitle = title.text, sentBody = body.text;
    saveTimer?.cancel();
    setState(() => busy = true);
    try {
      final receipt = await widget.client.readEditReceipt(widget.id);
      if (!active ||
          !foreground ||
          title.text != sentTitle ||
          body.text != sentBody) {
        return;
      }
      final operation = KnowledgeShareEditReceipt.newOperationId();
      final next = await widget.client.saveWithReceipt(
          widget.id, base, sentTitle, sentBody,
          sequence: receipt.sequence,
          operationId: operation,
          guard: () => active && foreground);
      _loadPending();
      if (!active) return;
      if (title.text != sentTitle || body.text != sentBody) {
        // A last input event may arrive before the read-only frame is rendered.
        // Do not discard it or rebase it silently over the server's merge.
        setState(() {
          remote = next;
          auto = false;
          conflict = true;
          status =
              'تم حفظ الطلب السابق؛ وصلت كتابة إضافية. راجع المسودة والمراجعة السحابية.';
        });
      } else {
        setState(() {
          _apply(next);
          status = 'تم حفظ المراجعة ${next.revision} مع اعتماد نتيجة الخادم.';
        });
      }
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) {
        setState(() => busy = false);
        _scheduleCheckpoint();
      }
    }
  }

  void _format(MarkdownAction action) {
    if (!active || busy || !base.canEdit) return;
    try {
      final result =
          action.apply(body.text, body.selection.start, body.selection.end);
      body.value = TextEditingValue(
          text: result.text,
          selection: TextSelection(
              baseOffset: result.start, extentOffset: result.end));
    } catch (_) {
      setState(() => status = 'تعذر تطبيق التنسيق؛ تجاوز حد محرر Markdown.');
    }
  }

  Future<void> _previewMerge() async {
    if (!visible || busy || uncertain || !base.canEdit || !dirty) return;
    saveTimer?.cancel();
    setState(() {
      busy = true;
      auto = false;
      mergePreview = null;
      mergeApproval = null;
      mergeObservedRevision = null;
    });
    final localTitle = title.text, localBody = body.text;
    try {
      final r =
          await widget.client.preview(widget.id, base, localTitle, localBody);
      if (!active || title.text != localTitle || body.text != localBody) return;
      if (r['status'] == 'ready') {
        final result = KnowledgeSharedRevision.parse(r['proposed']);
        setState(() {
          mergePreview = result;
          mergeApproval = r['approval'] as String;
          mergeObservedRevision = r['currentRevision'] as int;
          status =
              'معاينة فقط؛ الاعتماد مرتبط بهذه النتيجة والمراجعة السحابية.';
        });
      } else {
        setState(() {
          conflict = true;
          status = 'تعذر الدمج الآمن؛ حدّث للمقارنة.';
        });
      }
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _commitPreview() async {
    final preview = mergePreview,
        approval = mergeApproval,
        sentBase = base,
        sentTitle = title.text,
        sentBody = body.text;
    if (!visible ||
        busy ||
        uncertain ||
        preview == null ||
        approval == null ||
        !base.canEdit) {
      return;
    }
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('اعتماد نتيجة الدمج؟'),
                content: const Text(
                    'لن تُحفظ النتيجة إذا تغيرت المراجعة السحابية أو المحتوى الذي عاينته.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('اعتماد'))
                ]));
    if (!visible ||
        busy ||
        confirmed != true ||
        mergePreview != preview ||
        mergeApproval != approval ||
        base != sentBase ||
        title.text != sentTitle ||
        body.text != sentBody) {
      return;
    }
    saveTimer?.cancel();
    setState(() => busy = true);
    try {
      final next = await widget.client.commitPreview(
          widget.id, sentBase, sentTitle, sentBody, approval,
          guard: () => active && foreground);
      _loadPending();
      if (!active) return;
      if (next.revision != preview.revision ||
          next.title != preview.title ||
          next.markdown != preview.markdown) {
        throw const FormatException('Unexpected preview result');
      }
      if (title.text != sentTitle || body.text != sentBody) {
        setState(() {
          remote = next;
          auto = false;
          conflict = true;
          mergePreview = null;
          mergeApproval = null;
          mergeObservedRevision = null;
          status = 'تم حفظ النتيجة المعتمدة؛ توجد كتابة إضافية. راجع المسودة.';
        });
      } else {
        setState(() {
          _apply(next);
          status = 'تم اعتماد المعاينة وحفظ المراجعة ${next.revision}.';
        });
      }
    } catch (e) {
      if (active) {
        setState(() {
          mergePreview = null;
          mergeApproval = null;
          mergeObservedRevision = null;
        });
      }
      _error(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _resolve(bool keepLocal) async {
    final candidate = remote;
    if (candidate == null ||
        !visible ||
        busy ||
        uncertain ||
        !candidate.canEdit) {
      return;
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(
                    keepLocal ? 'اعتماد النص المحلي؟' : 'اعتماد النص السحابي؟'),
                content: Text(keepLocal
                    ? 'سيتم اعتماد المراجعة السحابية أساسًا جديدًا. الحفظ التالي قد يستبدل تعديلات الطرف الآخر؛ راجع النص يدويًا أولًا.'
                    : 'سيتم استبدال المسودة الحالية بالنص السحابي.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (!visible || busy || ok != true || remote != candidate) return;
    setState(() {
      auto = false;
      if (keepLocal) {
        base = candidate;
        remote = null;
        conflict = false;
        mergePreview = null;
        mergeApproval = null;
        mergeObservedRevision = null;
        status = 'راجع المسودة ثم احفظ يدويًا.';
      } else {
        _apply(candidate);
        status = 'تم اعتماد المراجعة السحابية.';
      }
    });
  }

  Future<void> _resolveRegions() async {
    if (!visible || busy || resolving || uncertain || !base.canEdit || !dirty) {
      return;
    }
    saveTimer?.cancel();
    setState(() {
      busy = true;
      auto = false;
      resolving = true;
    });
    final sentBase = base, sentTitle = title.text, sentBody = body.text;
    try {
      final current = await widget.client.read(widget.id);
      if (!active || !foreground) return;
      if (title.text != sentTitle ||
          body.text != sentBody ||
          base != sentBase) {
        setState(() =>
            status = 'تغيرت المسودة أثناء القراءة؛ أعد فتح حل التعارضات.');
        return;
      }
      if (!current.canEdit) {
        setState(() {
          _apply(current);
          status = 'تغيرت الصلاحية؛ القراءة فقط.';
        });
        return;
      }
      setState(() {
        busy = false;
        remote = current;
        mergePreview = null;
        mergeApproval = null;
        mergeObservedRevision = null;
      });
      final request = KnowledgeShareResolutionRequest(
          id: widget.id,
          base: sentBase,
          current: current,
          title: sentTitle,
          markdown: sentBody);
      if (!mounted) return;
      final saved = await showDialog<KnowledgeSharedRevision>(
          context: context,
          barrierDismissible: false,
          builder: (_) => KnowledgeAccountFence(
              account: widget.client.uid,
              child: ShareResolutionDialog(
                  client: widget.client,
                  request: request,
                  guard: () => active && foreground && resolving)));
      if (!active) return;
      _loadPending();
      if (saved == null) {
        setState(() {
          conflict = true;
          status = 'لم يصل تأكيد الحفظ. حدّث المستند قبل محاولة أخرى.';
        });
        return;
      }
      if (title.text != sentTitle || body.text != sentBody) {
        setState(() {
          remote = saved;
          conflict = true;
          status = 'وصلت كتابة إضافية؛ راجع المراجعة المعتمدة.';
        });
      } else {
        setState(() {
          _apply(saved);
          status = 'تم اعتماد حل التعارضات — المراجعة ${saved.revision}.';
        });
      }
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          resolving = false;
        });
      }
    }
  }

  Future<void> _checkReceipt() async {
    if (!visible || busy || !base.canEdit) return;
    setState(() => busy = true);
    try {
      _loadPending();
      if (pendingStorageError) {
        setState(() =>
            status = 'تعذر قراءة سجل العمليات المحلي؛ لا يُسمح بكتابة جديدة.');
        return;
      }
      final expected = pendingOperation;
      final r = expected == null
          ? await widget.client.readEditReceipt(widget.id)
          : await widget.client.lookupEditReceipt(widget.id, expected);
      if (!active) return;
      final latest = await widget.client.read(widget.id);
      if (!active) return;
      if (!latest.canEdit) {
        _stopCheckpoint();
        setState(() {
          pendingOperation = null;
          _apply(latest);
          auto = false;
          status = 'تغيرت الصلاحية؛ القراءة فقط.';
        });
        return;
      }
      if (expected != null && r.operationId == expected) {
        await widget.client.pending
            .clear(widget.id, expected, () => active && foreground);
        if (!active) return;
      }
      setState(() {
        auto = false;
        if (expected != null && r.operationId == expected) {
          pendingOperation = null;
          remote = latest;
          conflict = true;
          status =
              'تم تأكيد الطلب في المراجعة ${r.resultRevision}. راجع النص السحابي قبل متابعة التحرير.';
        } else if (expected != null) {
          // A nonmatching receipt is not evidence that an in-flight request failed.
          remote = latest;
          conflict = true;
          status =
              'لم يوجد إيصال مطابق ضمن السجل المحتفظ به. راجع السحابة؛ لا يُعاد الطلب تلقائيًا.';
        } else {
          status = r.sequence == 0
              ? 'لا يوجد إيصال حفظ سابق.'
              : 'آخر إيصال: ${r.sequence} • مراجعة ${r.resultRevision} • الحالية ${latest.revision}';
        }
      });
      if (expected != null && r.operationId != expected && active) {
        if (!mounted) return;
        final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('متابعة المراجعة اليدوية؟'),
                    content: const Text(
                        'لا يمكن تأكيد نتيجة الطلب المعلق. يمكنك إنهاء الانتظار ومراجعة النسخة الحالية يدويًا؛ قد تكون الكتابة وصلت إلى الخادم لاحقًا.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('انتظار')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('مراجعة يدوية'))
                    ]));
        if (active && ok == true) {
          await widget.client.pending
              .clear(widget.id, expected, () => active && foreground);
          if (active) setState(() => pendingOperation = null);
        }
      }
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _privateDraft() async {
    if (!visible || busy || resolving || !base.canEdit) return;
    saveTimer?.cancel();
    setState(() {
      _stopCheckpoint();
      auto = false;
      resolving = true;
    });
    try {
      final result = await showDialog<KnowledgePrivateDraftState>(
          context: context,
          barrierDismissible: false,
          builder: (_) => KnowledgeAccountFence(
              account: widget.client.uid,
              child: PrivateShareDraftDialog(
                  client: widget.client,
                  id: widget.id,
                  base: base,
                  title: title.text,
                  markdown: body.text,
                  guard: () => active && foreground && resolving)));
      if (!active ||
          result == null ||
          result.draft == null ||
          result.base == null ||
          result.current == null) {
        return;
      }
      final draft = result.draft!,
          original = result.base!,
          latest = result.current!;
      setState(() {
        _apply(original);
        applying = true;
        title.text = draft.title;
        body.text = draft.markdown;
        applying = false;
        _observedTitle = title.text;
        _observedBody = body.text;
        remote = latest.revision == original.revision ? null : latest;
        conflict = remote != null;
        status = conflict
            ? 'استرجعت المسودة؛ حل التعارض قبل النشر.'
            : 'استرجعت المسودة الخاصة؛ لم تنشر.';
      });
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => resolving = false);
    }
  }

  Future<void> _leave([String? action]) async {
    if ((busy && !blocked) || localWriting || closing || confirming) return;
    if (!blocked && dirty && localDraft != null) {
      await _saveLocal();
      if (!mounted) return;
    }
    if (!blocked && dirty) {
      confirming = true;
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تعديلات غير محفوظة'),
                  content: const Text(
                      'قد تضيع التعديلات التي لم تُحفظ في المستند أو في المسودة الخاصة. هل تريد المغادرة؟'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('البقاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('مغادرة'))
                  ]));
      confirming = false;
      if (!mounted || ok != true) return;
    }
    if (!mounted) return;
    closing = true;
    saveTimer?.cancel();
    checkpointTimer?.cancel();
    _stopLocal();
    Navigator.of(context).pop(action);
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: PopScope<String>(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) unawaited(_leave());
          },
          child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('محرر المشاركة التعاوني'),
                  leading: IconButton(
                      tooltip: 'رجوع',
                      onPressed: busy && !blocked ? null : () => _leave(),
                      icon: const Icon(Icons.arrow_back))),
              body: !active
                  ? Center(child: Text(status))
                  : ListView(padding: const EdgeInsets.all(16), children: [
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ShareEditorStatusPanel(
                                        revision: base.revision,
                                        canEdit: base.canEdit,
                                        dirty: dirty,
                                        uncertain: uncertain,
                                        conflict: conflict,
                                        checkpointActive: checkpoint != null,
                                        message: status),
                                    if (pendingStorageError)
                                      const Text(
                                          'سجل العمليات المحلي غير متاح؛ الكتابة موقوفة حتى إصلاحه.'),
                                    if (uncertain)
                                      const Text(
                                          'نتيجة كتابة غير مؤكدة؛ افحص الإيصال المطابق قبل حفظ جديد.'),
                                    if (busy) const LinearProgressIndicator(),
                                    SwitchListTile(
                                        contentPadding: EdgeInsets.zero,
                                        value: fastPolling,
                                        title:
                                            const Text('تحديث المراجعات بسرعة'),
                                        subtitle: const Text(
                                            'اختياري: كل 5 ثوانٍ أثناء عرض المحرر؛ يتباطأ عند أخطاء الاتصال. قد يزيد استهلاك الشبكة.'),
                                        onChanged:
                                            busy ? null : _toggleFastPoll),
                                    SharePresencePanel(
                                        enabled: presenceEnabled,
                                        onChanged:
                                            busy ? null : _togglePresence,
                                        peer: peer,
                                        error: presenceError),
                                    SwitchListTile(
                                        contentPadding: EdgeInsets.zero,
                                        value: auto,
                                        title: const Text(
                                            'حفظ تلقائي أثناء فتح المحرر'),
                                        subtitle: const Text(
                                            'بعد 3 ثوانٍ من التوقف عن الكتابة؛ يتوقف عند الخطأ أو التعارض.'),
                                        onChanged: busy ||
                                                checkpoint != null ||
                                                !base.canEdit ||
                                                conflict ||
                                                uncertain ||
                                                mergePreview != null
                                            ? null
                                            : (v) {
                                                setState(() => auto = v);
                                                _schedule();
                                              }),
                                    SwitchListTile(
                                        contentPadding: EdgeInsets.zero,
                                        value: checkpoint != null,
                                        title: const Text(
                                            'حفظ خاص تلقائي دون نشر'),
                                        subtitle: Text(checkpointStatus),
                                        onChanged:
                                            busy || resolving || !base.canEdit
                                                ? null
                                                : _enableCheckpoint),
                                    ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(Icons.lock_outline),
                                        title: const Text('مسودة محلية مشفرة'),
                                        subtitle: Text(localStatus),
                                        trailing: localDraft == null
                                            ? TextButton(
                                                onPressed: busy ||
                                                        localWriting ||
                                                        !base.canEdit
                                                    ? null
                                                    : _openLocalDraft,
                                                child: const Text('إدارة'))
                                            : TextButton(
                                                onPressed: localWriting
                                                    ? null
                                                    : () =>
                                                        setState(_stopLocal),
                                                child: const Text('إيقاف'))),
                                    HorizonFlow(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          OutlinedButton.icon(
                                              onPressed: busy || !base.canEdit
                                                  ? null
                                                  : _checkReceipt,
                                              icon: const Icon(
                                                  Icons.receipt_long),
                                              label: const Text(
                                                  'فحص إيصال الحفظ')),
                                          OutlinedButton.icon(
                                              onPressed: busy || !base.canEdit
                                                  ? null
                                                  : _receiptHistory,
                                              icon: const Icon(Icons.history),
                                              label:
                                                  const Text('سجل الإيصالات')),
                                          OutlinedButton.icon(
                                              onPressed: busy ||
                                                      resolving ||
                                                      !base.canEdit
                                                  ? null
                                                  : _privateDraft,
                                              icon: const Icon(
                                                  Icons.cloud_outlined),
                                              label:
                                                  const Text('المسودة الخاصة')),
                                          OutlinedButton.icon(
                                              onPressed: busy
                                                  ? null
                                                  : () => _refresh(),
                                              icon: const Icon(Icons.refresh),
                                              label:
                                                  const Text('تحديث ومقارنة')),
                                          FilledButton.icon(
                                              onPressed: busy ||
                                                      !dirty ||
                                                      !base.canEdit ||
                                                      conflict ||
                                                      uncertain ||
                                                      mergePreview != null
                                                  ? null
                                                  : _save,
                                              icon: const Icon(
                                                  Icons.save_outlined),
                                              label: const Text('حفظ')),
                                          OutlinedButton.icon(
                                              onPressed: busy ||
                                                      uncertain ||
                                                      !dirty ||
                                                      !base.canEdit
                                                  ? null
                                                  : _previewMerge,
                                              icon: const Icon(Icons.compare),
                                              label:
                                                  const Text('معاينة الدمج')),
                                          OutlinedButton.icon(
                                              onPressed: busy ||
                                                      resolving ||
                                                      uncertain ||
                                                      !dirty ||
                                                      !base.canEdit
                                                  ? null
                                                  : _resolveRegions,
                                              icon:
                                                  const Icon(Icons.call_split),
                                              label: const Text(
                                                  'حل التعارضات بالتفصيل')),
                                          if (widget.showManagementActions)
                                            OutlinedButton(
                                                onPressed: busy
                                                    ? null
                                                    : () => _leave('comments'),
                                                child: const Text('التعليقات')),
                                          if (widget.showManagementActions)
                                            OutlinedButton(
                                                onPressed: busy
                                                    ? null
                                                    : () => _leave('history'),
                                                child: const Text('السجل')),
                                          if (widget.showManagementActions &&
                                              base.isOwner)
                                            OutlinedButton(
                                                onPressed: busy
                                                    ? null
                                                    : () => _leave('role'),
                                                child: const Text(
                                                    'تبديل الصلاحية')),
                                          if (widget.showManagementActions &&
                                              base.isOwner)
                                            OutlinedButton(
                                                onPressed: busy
                                                    ? null
                                                    : () => _leave('revoke'),
                                                child: const Text(
                                                    'إلغاء المشاركة')),
                                        ]),
                                  ]))),
                      TextField(
                          controller: title,
                          readOnly: busy || !base.canEdit,
                          maxLength: 180,
                          decoration:
                              const InputDecoration(labelText: 'العنوان')),
                      const SizedBox(height: 8),
                      if (base.canEdit)
                        HorizonFlow(spacing: 6, runSpacing: 4, children: [
                          for (final action in MarkdownEdit.actions.values)
                            OutlinedButton(
                                onPressed: busy ? null : () => _format(action),
                                child: Text(action.label))
                        ]),
                      SwitchListTile(
                          title: const Text('معاينة تنسيق النص'),
                          value: showPreview,
                          onChanged: (v) => setState(() => showPreview = v)),
                      OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () => openDocumentTools(context, body,
                                  canRead: () => active,
                                  canEdit: () =>
                                      active &&
                                      foreground &&
                                      !busy &&
                                      base.canEdit,
                                  limit: MarkdownEdit.maxLength,
                                  focus: bodyFocus),
                          icon: const Icon(Icons.manage_search),
                          label: const Text('أدوات المستند')),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.bulk)
                          ],
                          controller: body,
                          focusNode: bodyFocus,
                          readOnly: busy || !base.canEdit,
                          minLines: 10,
                          maxLines: 22,
                          decoration: const InputDecoration(
                              labelText: 'المحتوى Markdown',
                              alignLabelWithHint: true)),
                      if (showPreview) DocumentPreviewPanel(source: body.text),
                      if (mergePreview != null)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                          'نتيجة الدمج المقترحة — غير محفوظة'),
                                      SelectableText(mergePreview!.title),
                                      SelectableText(mergePreview!.markdown),
                                      HorizonFlow(spacing: 8, children: [
                                        FilledButton.icon(
                                            onPressed: busy || uncertain
                                                ? null
                                                : _commitPreview,
                                            icon: const Icon(
                                                Icons.verified_outlined),
                                            label: const Text(
                                                'اعتماد هذه النتيجة')),
                                        OutlinedButton(
                                            onPressed: busy
                                                ? null
                                                : () => setState(() {
                                                      mergePreview = null;
                                                      mergeApproval = null;
                                                      mergeObservedRevision =
                                                          null;
                                                    }),
                                            child: const Text('إلغاء المعاينة'))
                                      ])
                                    ]))),
                      if (remote != null)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          'السحابة — المراجعة ${remote!.revision}'),
                                      SelectableText(remote!.title),
                                      SelectableText(remote!.markdown),
                                      HorizonFlow(spacing: 8, children: [
                                        OutlinedButton(
                                            onPressed: busy
                                                ? null
                                                : () => _resolve(false),
                                            child:
                                                const Text('اعتماد السحابة')),
                                        if (conflict)
                                          OutlinedButton(
                                              onPressed: busy
                                                  ? null
                                                  : () => _resolve(true),
                                              child: const Text(
                                                  'اعتماد المحلي بعد المراجعة')),
                                      ])
                                    ]))),
                      const Text(
                          'المراجعة الافتراضية كل 20 ثانية، أو تحديث أسرع اختياريًا. لا مزامنة بعد إغلاق الصفحة. يمكنك حفظ مسودة خاصة يدويًا أو تلقائيًا أثناء العرض فقط دون نشرها.'),
                    ]))));
}
