import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';

class FoundationReportDelegationHistoryScreen extends StatelessWidget {
  const FoundationReportDelegationHistoryScreen(
      {super.key, required this.institutionId, required this.targetUid});

  final String institutionId, targetUid;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تاريخ التفويض',
      builder: (_) => _FoundationReportDelegationHistoryScreenBody(
          institutionId: institutionId, targetUid: targetUid));
}

class _FoundationReportDelegationHistoryScreenBody extends StatefulWidget {
  const _FoundationReportDelegationHistoryScreenBody(
      {required this.institutionId, required this.targetUid});

  final String institutionId, targetUid;

  @override
  State<_FoundationReportDelegationHistoryScreenBody> createState() =>
      _HistoryState();
}

class _HistoryState extends FoundationInstitutionAdminState<
    _FoundationReportDelegationHistoryScreenBody> {
  final rows = <Map<String, dynamic>>[];
  int? cursor;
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
  }

  Future<void> load({bool more = false}) => run(() async {
        final data = await call('foundationReportDelegationHistory', {
          'institutionId': widget.institutionId,
          'uid': widget.targetUid,
          'beforeRevision': more ? cursor : null
        });
        if (data['scope'] != 'institution_report_delegation_history' ||
            data['institutionId'] != widget.institutionId ||
            data['uid'] != widget.targetUid ||
            data['items'] is! List) {
          throw const FormatException('history');
        }
        final items = (data['items'] as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
        if (items.length > 20 ||
            items.any((r) =>
                r['revision'] is! int ||
                r['active'] is! bool ||
                r['reason'] is! String ||
                r['issuedAtMs'] is! int ||
                r['uid'] != widget.targetUid ||
                r['institutionId'] != widget.institutionId) ||
            data['nextCursor'] != null && data['nextCursor'] is! int) {
          throw const FormatException('history');
        }
        setState(() {
          if (!more) clearData();
          rows.addAll(items);
          cursor = data['nextCursor'] as int?;
        });
      });
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('تاريخ التفويض'), actions: [
            IconButton(
                tooltip: 'تحديث',
                onPressed: busy ? null : () => load(),
                icon: const Icon(Icons.refresh))
          ]),
          body: !same
              ? const Center(child: Text('أعد تسجيل الدخول.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Card(
                      child: ListTile(
                          leading: Icon(Icons.history),
                          title: Text('مراجعات محفوظة'),
                          subtitle: Text(
                              'المراجعات الجديدة فقط منذ V6.179. لا يعيد العرض تفعيل التفويضات السابقة.'))),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (rows.isEmpty && !busy && message == null)
                    const HorizonInlineEmpty('لا توجد مراجعات محفوظة.'),
                  for (final r in rows)
                    Card(
                        child: ListTile(
                            leading: Icon(r['active'] == true
                                ? Icons.verified_user_outlined
                                : Icons.block),
                            title: Text(
                                'المراجعة ${r["revision"]} • ${r["active"] == true ? "منح أو تجديد" : "إبطال"}'),
                            subtitle: Text(
                                '${DateTime.fromMillisecondsSinceEpoch(r["issuedAtMs"] as int).toLocal()}\n${r["reason"]}\nقراءة الأرشيف: ${r["archiveRead"] == true ? "مسموحة" : "غير مسموحة"}\nالمسؤول: ${r["actor"]}'))),
                  if (cursor != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => load(more: true),
                        child: const Text('المزيد')),
                ])));
}
