import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/knowledge/local_share_draft/vault.dart';
import '../../core/knowledge/sync_session_lease.dart';
import '../administration/foundation_report_design.dart';
import 'widgets/knowledge_account_fence.dart';

class KnowledgeLocalDraftDirectoryScreen extends StatefulWidget {
  const KnowledgeLocalDraftDirectoryScreen(
      {super.key, required this.vault, required this.guard});
  final LocalShareDraftVault vault;
  final bool Function() guard;
  @override
  State<KnowledgeLocalDraftDirectoryScreen> createState() => _DirectoryState();
}

class _DirectoryState extends State<KnowledgeLocalDraftDirectoryScreen> {
  late final SyncSessionLease lease;
  Map<String, int> rows = {};
  String query = '', message = '';
  bool busy = false;
  bool get active => mounted && widget.guard() && lease.active;
  @override
  void initState() {
    super.initState();
    lease = SyncSessionLease(
        uid: widget.vault.uid,
        current: () => FirebaseAuth.instance.currentUser?.uid,
        changes: FirebaseAuth.instance.authStateChanges().map((u) => u?.uid));
    load();
  }

  @override
  void dispose() {
    unawaited(lease.close());
    super.dispose();
  }

  void load() {
    if (!active || busy) return;
    try {
      final next = widget.vault.list(activeGuard);
      setState(() {
        rows = next;
        message = '';
      });
    } catch (_) {
      setState(() => message = 'تعذر قراءة الخزنة المحلية.');
    }
  }

  bool activeGuard() => active;
  Future<void> remove(String id) async {
    if (!active || busy) return;
    setState(() => busy = true);
    try {
      final raw = widget.vault.read(id, activeGuard);
      if (raw == null) return;
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => KnowledgeAccountFence(
              account: widget.vault.uid,
              child: AlertDialog(
                  title: const Text('حذف النسخة المحلية المشفرة؟'),
                  content: Text(
                      'المشاركة: $id\nلا يحذف المستند أو المسودة السحابية. لا يمكن استرجاع النسخة المحلية من هذا السجل بعد الحذف.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حذف'))
                  ])));
      if (!active || yes != true) return;
      await widget.vault.replace(id, raw, null, activeGuard);
      if (active) {
        setState(() {
          rows = widget.vault.list(activeGuard);
          message = 'أزيل السجل المحلي.';
        });
      }
    } catch (_) {
      if (active) {
        setState(
            () => message = 'تعذر تأكيد الحذف أو تغيرت النسخة؛ حدّث الدليل.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = rows.entries
        .where((e) => e.key.contains(query.trim()))
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return Theme(
        data: FoundationReportDesign.theme(context),
        child: KnowledgeAccountFence(
            account: widget.vault.uid,
            child: Scaffold(
                appBar: AcademyAppBar(
                    title: const Text('المسودات المحلية المشفرة'),
                    actions: [
                      IconButton(
                          onPressed: busy ? null : load,
                          icon: const Icon(Icons.refresh),
                          tooltip: 'تحديث')
                    ]),
                body: !active
                    ? const Center(
                        child: Text('أعد فتح الشاشة بالحساب الصحيح.'))
                    : ListView(padding: const EdgeInsets.all(16), children: [
                        const Card(
                            child: ListTile(
                                leading: Icon(Icons.lock_outline),
                                title: Text('خزنة هذا الجهاز فقط'),
                                subtitle: Text(
                                    'لا يعرض الدليل محتوى المسودة. يمكن حذفها حتى بعد انتهاء المشاركة. الاسترجاع من المحرر يتطلب كلمة المرور وصلاحية تحرير سارية.'))),
                        TextField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            onChanged: (v) => setState(() => query = v),
                            decoration: const InputDecoration(
                                labelText: 'بحث بمعرف المشاركة',
                                prefixIcon: Icon(Icons.search))),
                        Text(
                            'المسودات ${rows.length}/20 • المطابقة ${filtered.length}'),
                        if (busy) const LinearProgressIndicator(),
                        if (message.isNotEmpty) Text(message),
                        for (final e in filtered)
                          Card(
                              child: ListTile(
                                  leading: const Icon(Icons.lock_outline),
                                  title: Text(e.key),
                                  subtitle: Text(
                                      '${(e.value / 1024).toStringAsFixed(1)} KiB مشفرة'),
                                  trailing: IconButton(
                                      onPressed:
                                          busy ? null : () => remove(e.key),
                                      tooltip: 'حذف النسخة المحلية',
                                      icon: const Icon(Icons.delete_outline))))
                      ]))));
  }
}
