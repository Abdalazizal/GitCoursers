import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/knowledge/knowledge_collaboration_client.dart';
import '../../core/knowledge/sync_session_lease.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../administration/foundation_report_design.dart';
import 'knowledge_shared_editor_screen.dart';
import 'widgets/knowledge_account_fence.dart';

/// Account-local metadata, not proof that a server write succeeded or failed.
class KnowledgePendingOperationsScreen extends StatefulWidget {
  const KnowledgePendingOperationsScreen(
      {super.key, required this.client, required this.guard});
  final KnowledgeCollaborationClient client;
  final bool Function() guard;
  @override
  State<KnowledgePendingOperationsScreen> createState() => _PendingState();
}

class _PendingState extends State<KnowledgePendingOperationsScreen> {
  late final SyncSessionLease session;
  Map<String, String> rows = {};
  String query = '', message = '';
  bool busy = false;
  int page = 0;
  bool get active =>
      mounted && widget.guard() && widget.client.sameAccount && session.active;
  @override
  void initState() {
    super.initState();
    session = SyncSessionLease(
        uid: widget.client.uid,
        current: () => FirebaseAuth.instance.currentUser?.uid,
        changes: FirebaseAuth.instance.authStateChanges().map((u) => u?.uid));
    _reload();
  }

  @override
  void dispose() {
    unawaited(session.close());
    super.dispose();
  }

  void _reload() {
    if (!active) return;
    try {
      final list = widget.client.pending.list();
      setState(() {
        rows = list;
        page = 0;
        message = '';
      });
    } catch (_) {
      setState(() {
        rows = {};
        message =
            'تعذر قراءة سجل الطلبات؛ لا تحذف ملفات التخزين دون نسخها احتياطيًا.';
      });
    }
  }

  Future<void> _open(String id) async {
    if (!active || busy) return;
    setState(() => busy = true);
    try {
      final current = await widget.client.read(id);
      if (!active) return;
      if (!current.canEdit) {
        setState(() =>
            message = 'لا توجد صلاحية تحرير حالية. لا يمكن تأكيد الإيصال.');
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push<String>(MaterialPageRoute(
          builder: (_) => KnowledgeSharedEditorScreen(
              client: widget.client,
              id: id,
              initial: current,
              showManagementActions: false)));
      if (active) _reload();
    } catch (_) {
      if (active) {
        setState(() =>
            message = 'تعذر فتح المشاركة أو قراءة صلاحيتها. لم يتغير السجل.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _verify(String id, String operation) async {
    if (!active || busy) return;
    setState(() => busy = true);
    try {
      final result = await widget.client.lookupEditReceipt(id, operation);
      if (!active) return;
      if (result.operationId == operation) {
        await widget.client.pending.clear(id, operation, () => active);
        if (active) {
          _reload();
          setState(() => message =
              'تأكد الطلب في المراجعة ${result.resultRevision}؛ أزيلت علامة الانتظار.');
        }
      } else {
        setState(() => message =
            'لا يوجد إيصال مطابق في السجل المحتفظ به؛ لم تُحذف العلامة.');
      }
    } catch (_) {
      if (active) {
        setState(() => message = 'تعذر التحقق؛ بقيت علامة الانتظار دون تغيير.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _acknowledge(String id, String operation) async {
    if (!active || busy) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => KnowledgeAccountFence(
            account: widget.client.uid,
            child: AlertDialog(
                title: const Text('إزالة علامة انتظار محلية؟'),
                content: const Text(
                    'هذا لا يلغي طلبًا سبق إرساله ولا يثبت أنه فشل. قد تكون الكتابة وصلت إلى الخادم. استخدمه فقط بعد المراجعة اليدوية أو عند فقدان الوصول إلى المشاركة. لن يُحذف أي مستند.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إبقاء العلامة')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إزالة العلامة'))
                ])));
    if (!active || busy || ok != true) return;
    setState(() => busy = true);
    try {
      await widget.client.pending.clear(id, operation, () => active);
      if (active) {
        _reload();
        setState(
            () => message = 'أزيلت العلامة محليًا فقط؛ لم تُؤكد نتيجة الخادم.');
      }
    } catch (_) {
      if (active) {
        setState(() => message = 'تغير السجل أو تعذر حفظه؛ حدّث القائمة.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: KnowledgeAccountFence(
          account: widget.client.uid,
          child: Builder(builder: (context) {
            final scheme = Theme.of(context).colorScheme,
                filtered = rows.entries
                    .where((e) =>
                        e.key.contains(query.trim()) ||
                        e.value.contains(query.trim()))
                    .toList()
                  ..sort((a, b) => a.key.compareTo(b.key));
            final pages = filtered.isEmpty ? 1 : (filtered.length + 19) ~/ 20,
                index = page.clamp(0, pages - 1).toInt();
            return Scaffold(
                appBar: AcademyAppBar(
                    title: const Text('مركز مراجعة طلبات الحفظ'),
                    actions: [
                      IconButton(
                          tooltip: 'تحديث السجل',
                          onPressed: busy ? null : _reload,
                          icon: const Icon(Icons.refresh))
                    ]),
                body: SafeArea(
                    child: Column(children: [
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                                decoration: BoxDecoration(
                                    color: scheme.secondaryContainer,
                                    borderRadius:
                                        AcademyDesignMetrics.borderRadius(
                                            context)),
                                padding: const EdgeInsets.all(16),
                                child: Row(children: [
                                  Icon(Icons.receipt_long,
                                      color: scheme.onSecondaryContainer,
                                      size: 32),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text('${rows.length} طلبًا غير محسوم',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge
                                                ?.copyWith(
                                                    color: scheme
                                                        .onSecondaryContainer)),
                                        Text(
                                            'بيانات الجهاز فقط؛ لا تحمل محتوى المستند.',
                                            style: TextStyle(
                                                color: scheme
                                                    .onSecondaryContainer))
                                      ]))
                                ])),
                            const SizedBox(height: 12),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                decoration: const InputDecoration(
                                    labelText: 'بحث بالمعرف',
                                    prefixIcon: Icon(Icons.search)),
                                onChanged: (v) => setState(() {
                                      query = v;
                                      page = 0;
                                    })),
                            if (message.isNotEmpty) Text(message),
                            if (busy) const LinearProgressIndicator(),
                          ])),
                  Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: HorizonInlineEmpty(
                                  'لا توجد علامات انتظار مطابقة.'))
                          : ListView.builder(
                              itemCount:
                                  filtered.skip(index * 20).take(20).length,
                              itemBuilder: (context, i) {
                                final e = filtered[index * 20 + i];
                                return Card(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 4),
                                    child: ListTile(
                                        leading:
                                            const Icon(Icons.pending_actions),
                                        title: Text(e.key),
                                        subtitle: Text(e.value),
                                        onTap: busy ? null : () => _open(e.key),
                                        trailing: PopupMenuButton<String>(
                                            enabled: !busy,
                                            onSelected: (action) {
                                              if (action == 'verify') {
                                                unawaited(
                                                    _verify(e.key, e.value));
                                              } else {
                                                unawaited(_acknowledge(
                                                    e.key, e.value));
                                              }
                                            },
                                            itemBuilder: (_) => const [
                                                  PopupMenuItem(
                                                      value: 'verify',
                                                      child: Text(
                                                          'التحقق من الإيصال')),
                                                  PopupMenuItem(
                                                      value: 'clear',
                                                      child: Text(
                                                          'مراجعة وإزالة العلامة'))
                                                ])));
                              })),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(
                        tooltip: 'السابق',
                        onPressed: index == 0 || busy
                            ? null
                            : () => setState(() => page = index - 1),
                        icon: const Icon(Icons.chevron_right)),
                    Text('${index + 1} / $pages'),
                    IconButton(
                        tooltip: 'التالي',
                        onPressed: index + 1 >= pages || busy
                            ? null
                            : () => setState(() => page = index + 1),
                        icon: const Icon(Icons.chevron_left))
                  ])
                ])));
          })));
}
