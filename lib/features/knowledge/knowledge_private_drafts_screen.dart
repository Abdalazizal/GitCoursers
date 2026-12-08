import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/knowledge/knowledge_collaboration_client.dart';
import '../../core/knowledge/knowledge_private_draft_page.dart';
import '../administration/foundation_report_design.dart';
import 'knowledge_shared_editor_screen.dart';
import 'widgets/knowledge_account_fence.dart';

/// Metadata directory is intentionally available even after share revocation.
/// Opening draft content requires fresh shared-edit authorization.
class KnowledgePrivateDraftsScreen extends StatefulWidget {
  const KnowledgePrivateDraftsScreen(
      {super.key, required this.client, required this.guard});
  final KnowledgeCollaborationClient client;
  final bool Function() guard;
  @override
  State<KnowledgePrivateDraftsScreen> createState() => _PrivateDraftsState();
}

class _PrivateDraftsState extends State<KnowledgePrivateDraftsScreen> {
  final rows = <KnowledgePrivateDraftItem>[];
  String? cursor;
  String query = '', status = '';
  bool busy = false;
  bool get active => mounted && widget.guard() && widget.client.sameAccount;
  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (!active || busy) return;
    setState(() => busy = true);
    try {
      final next = await widget.client.pagePrivateDrafts(reset ? null : cursor);
      if (!active) return;
      setState(() {
        if (reset) rows.clear();
        final ids = rows.map((r) => r.id).toSet();
        rows.addAll(next.items.where((r) => ids.add(r.id)));
        cursor = next.nextCursor;
        status = '';
      });
    } catch (_) {
      if (active) setState(() => status = 'تعذر تحميل الدليل؛ أعد القراءة.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _delete(KnowledgePrivateDraftItem row) async {
    if (!active || busy) return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حذف المسودة الخاصة؟'),
                content: Text(
                    'معرف المشاركة: ${row.id}\nلا يحذف المستند المنشور. إذا تغيرت المسودة من جهاز آخر سيُرفض الحذف.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (!active || yes != true || busy) return;
    setState(() => busy = true);
    try {
      final result =
          await widget.client.deletePrivateDraft(row.id, row.version);
      if (!active) return;
      if (result.draft != null) {
        throw const FormatException('Delete not confirmed');
      }
      setState(() {
        rows.removeWhere((r) => r.id == row.id);
        status = 'أزيل محتوى المسودة من السجل الحالي.';
      });
    } catch (_) {
      if (active) {
        setState(
            () => status = 'تعذر تأكيد الحذف أو تغيرت المراجعة؛ حدّث الدليل.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _open(KnowledgePrivateDraftItem row) async {
    if (!active || busy) return;
    setState(() => busy = true);
    try {
      final current = await widget.client.read(row.id);
      if (!active) return;
      if (!current.canEdit) {
        setState(() =>
            status = 'لا توجد صلاحية تحرير حالية. يمكنك حذف المسودة الخاصة.');
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).push<String>(MaterialPageRoute(
          builder: (_) => KnowledgeSharedEditorScreen(
              client: widget.client,
              id: row.id,
              initial: current,
              showManagementActions: false)));
      if (active) {
        setState(() => status = 'يمكن تحديث الدليل لمراجعة آخر التغييرات.');
      }
    } catch (_) {
      if (active) {
        setState(() =>
            status = 'لا يمكن فتح المشاركة الآن؛ قد تكون الصلاحية ملغاة.');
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
            final filtered =
                rows.where((r) => r.id.contains(query.trim())).toList();
            return Scaffold(
                appBar: AcademyAppBar(
                    title: const Text('إدارة المسودات الخاصة'),
                    actions: [
                      IconButton(
                          tooltip: 'تحديث الدليل',
                          onPressed: busy ? null : () => _load(reset: true),
                          icon: const Icon(Icons.refresh))
                    ]),
                body: SafeArea(
                    child: Column(children: [
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                                'يعرض الدليل معرفات مسودات حسابك فقط، حتى عند انتهاء المشاركة. النص لا يظهر هنا. افتح المشاركة ثم اختر المسودة الخاصة لاسترجاعها.'),
                            const SizedBox(height: 8),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                decoration: const InputDecoration(
                                    labelText: 'بحث في المعرفات المحملة',
                                    prefixIcon: Icon(Icons.search)),
                                onChanged: (v) => setState(() => query = v)),
                            const SizedBox(height: 8),
                            Text(
                                'المحملة ${rows.length} • المطابقة ${filtered.length}'),
                            if (status.isNotEmpty) Text(status),
                            if (busy) const LinearProgressIndicator()
                          ])),
                  Expanded(
                      child: ListView.builder(
                          itemCount: filtered.length + (cursor == null ? 0 : 1),
                          itemBuilder: (context, i) {
                            if (i == filtered.length) {
                              return Center(
                                  child: OutlinedButton(
                                      onPressed: busy ? null : () => _load(),
                                      child: const Text('تحميل المزيد')));
                            }
                            final row = filtered[i];
                            return Card(
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 4),
                                child: ListTile(
                                    leading:
                                        const Icon(Icons.description_outlined),
                                    title: Text(row.id),
                                    subtitle: Text(
                                        'مسودة ${row.version} • أساس ${row.baseRevision}\n${DateTime.fromMillisecondsSinceEpoch(row.updatedAtMs, isUtc: true).toLocal()}'),
                                    onTap: busy ? null : () => _open(row),
                                    trailing: Wrap(spacing: 2, children: [
                                      IconButton(
                                          tooltip: 'نسخ المعرف',
                                          onPressed: () => Clipboard.setData(
                                              ClipboardData(text: row.id)),
                                          icon: const Icon(Icons.copy)),
                                      IconButton(
                                          tooltip: 'حذف المسودة',
                                          onPressed:
                                              busy ? null : () => _delete(row),
                                          icon:
                                              const Icon(Icons.delete_outline))
                                    ])));
                          }))
                ])));
          })));
}
