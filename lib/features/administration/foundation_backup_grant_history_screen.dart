import 'package:flutter/material.dart';
import '../../core/administration/backup_grants/grant_history.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

class FoundationBackupGrantHistoryScreen extends StatefulWidget {
  const FoundationBackupGrantHistoryScreen(
      {super.key, required this.institutionId, required this.targetUid});
  final String institutionId, targetUid;
  @override
  State<FoundationBackupGrantHistoryScreen> createState() => _HistoryState();
}

class _HistoryState extends FoundationInstitutionAdminState<
    FoundationBackupGrantHistoryScreen> {
  final rows = <BackupGrantRevision>[];
  int? cursor, current;
  bool loaded = false;
  @override
  void initState() {
    super.initState();
    institution.text = widget.institutionId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && same) load();
    });
  }

  @override
  void clearData() {
    rows.clear();
    cursor = null;
    current = null;
    loaded = false;
  }

  Future<void> load({bool more = false}) => run(() async {
        if (!more) setState(clearData);
        final page = BackupGrantHistoryPage.parse(
            await call('foundationBackupWriteGrantHistory', {
              'institutionId': widget.institutionId,
              'uid': widget.targetUid,
              'beforeRevision': more ? cursor : null
            }),
            widget.institutionId,
            widget.targetUid,
            before: more ? cursor : null,
            expectedCurrent: more ? current : null);
        if (!mounted || !same) return;
        setState(() {
          rows.addAll(page.rows);
          cursor = page.next;
          current = page.current;
          loaded = true;
        });
      });
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar:
              AppBar(title: const Text('تاريخ تفويض إنشاء النسخ'), actions: [
            IconButton(
                tooltip: 'إعادة القراءة',
                onPressed: busy ? null : () => load(),
                icon: const Icon(Icons.refresh))
          ]),
          body: !same
              ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Card(
                      child: ListTile(
                          title: Text(widget.targetUid),
                          subtitle: Text(
                              'المؤسسة: ${widget.institutionId}\nالسجل للقراءة؛ لا يعيد تفعيل أي صلاحية سابقة.'))),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (loaded && rows.isEmpty)
                    const Text('لا توجد مراجعات محفوظة.'),
                  if (current != null) Text('المراجعة الحالية: $current'),
                  for (final r in rows)
                    Card(
                        child: ListTile(
                            leading: Icon(r.active
                                ? Icons.verified_user_outlined
                                : Icons.block),
                            title: Text(
                                'المراجعة ${r.revision} • ${r.active ? "منح / تجديد" : "إبطال"}'),
                            subtitle: Text(
                                'التاريخ: ${DateTime.fromMillisecondsSinceEpoch(r.issuedAtMs).toLocal()}\nالانتهاء: ${DateTime.fromMillisecondsSinceEpoch(r.expiresAtMs).toLocal()}\nالمسؤول: ${r.actor}\nالسبب: ${r.reason}'))),
                  if (cursor != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => load(more: true),
                        child: const Text('تحميل المراجعات السابقة')),
                ])));
}
