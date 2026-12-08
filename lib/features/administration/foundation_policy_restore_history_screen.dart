import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../core/administration/backup_grants/policy_restore_registry.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_metric_grid.dart';

class FoundationPolicyRestoreHistoryScreen extends StatelessWidget {
  const FoundationPolicyRestoreHistoryScreen(
      {super.key,
      required this.institutionId,
      required this.targetUid,
      this.own = false});

  final String institutionId, targetUid;
  final bool own;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تاريخ تفويضات الاستعادة',
      builder: (_) => _FoundationPolicyRestoreHistoryScreenBody(
          institutionId: institutionId, targetUid: targetUid, own: own));
}

class _FoundationPolicyRestoreHistoryScreenBody extends StatefulWidget {
  const _FoundationPolicyRestoreHistoryScreenBody(
      {required this.institutionId,
      required this.targetUid,
      required this.own});

  final String institutionId, targetUid;
  final bool own;

  @override
  State<_FoundationPolicyRestoreHistoryScreenBody> createState() =>
      _HistoryState();
}

class _HistoryState extends FoundationInstitutionAdminState<
    _FoundationPolicyRestoreHistoryScreenBody> {
  List<PolicyRestoreEvent> rows = [];
  String? cursor;
  String filter = 'all', query = '';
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
    rows = [];
    cursor = null;
    loaded = false;
  }

  Future<void> load({bool more = false}) => run(() async {
        final after = more ? cursor : null;
        if (!more) setState(clearData);
        final raw = await call(
            widget.own
                ? 'academyOwnPolicyRestoreHistory'
                : 'foundationPolicyRestoreHistory',
            {
              'institutionId': widget.institutionId,
              'cursor': after,
              if (!widget.own) 'uid': widget.targetUid
            });
        final page = PolicyRestoreHistoryPage.parse(
            raw, widget.institutionId, widget.targetUid, widget.own, after);
        if (!mounted || !same) return;
        setState(() {
          rows = [...rows, ...page.items];
          cursor = page.next;
          loaded = true;
        });
      });
  String date(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms).toLocal().toString();
  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase(),
        visible = rows
            .where((e) =>
                (filter == 'all' || filter == e.event) &&
                (e.id.contains(q) ||
                    e.backupId.contains(q) ||
                    (e.reason ?? '').toLowerCase().contains(q)))
            .toList();
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('تاريخ تفويضات الاستعادة'),
                actions: [
                  IconButton(
                      onPressed: busy ? null : () => load(),
                      icon: const Icon(Icons.refresh),
                      tooltip: 'تحديث')
                ]),
            body: !same
                ? const Center(child: Text('تغير الحساب.'))
                : Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              Card(
                                  child: ListTile(
                                      title: Text(widget.targetUid),
                                      subtitle: Text(widget.own
                                          ? 'سجلك الشخصي فقط، دون محتوى السياسات أو موافقات التنفيذ.'
                                          : 'سجل التدقيق للمسؤول؛ لا يعرض محتوى النسخة أو مفاتيح الموافقة.'))),
                              FoundationMetricGrid(metrics: [
                                FoundationMetric(
                                    title: 'الأحداث المحملة',
                                    value: '${rows.length}',
                                    icon: Icons.history),
                                FoundationMetric(
                                    title: 'المستهلكة',
                                    value:
                                        '${rows.where((r) => r.event == "consumed").length}',
                                    icon: Icons.verified_outlined)
                              ]),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  decoration: const InputDecoration(
                                      labelText:
                                          'بحث بالمعرف أو النسخة أو السبب المتاح'),
                                  onChanged: (v) => setState(() => query = v)),
                              Wrap(spacing: 8, runSpacing: 4, children: [
                                for (final s in const [
                                  ('all', 'الكل'),
                                  ('issued', 'إصدار'),
                                  ('consumed', 'تنفيذ'),
                                  ('revoked', 'إلغاء')
                                ])
                                  ChoiceChip(
                                      label: Text(s.$2),
                                      selected: filter == s.$1,
                                      onSelected: (_) =>
                                          setState(() => filter = s.$1))
                              ]),
                              if (busy) const LinearProgressIndicator(),
                              if (message != null) Text(message!),
                              if (loaded && visible.isEmpty)
                                const HorizonInlineEmpty(
                                    'لا توجد نتائج في الصفحات المحملة.'),
                              for (final e in visible)
                                Card(
                                    child: ExpansionTile(
                                        title: Text(
                                            '${e.label} • مراجعة ${e.revision}'),
                                        subtitle: Text(
                                            date(e.resolvedAt ?? e.issuedAt)),
                                        children: [
                                      ListTile(
                                          title: const Text('معرف النسخة'),
                                          subtitle: SelectableText(e.backupId)),
                                      ListTile(
                                          title: Text(
                                              'الإصدار: ${date(e.issuedAt)}'),
                                          subtitle: Text(
                                              'الانتهاء: ${date(e.expiresAt)}')),
                                      if (e.reason != null)
                                        ListTile(
                                            title: const Text('السبب'),
                                            subtitle:
                                                SelectableText(e.reason!)),
                                      if (e.issuedBy != null)
                                        ListTile(
                                            title:
                                                Text('المصدر: ${e.issuedBy}'),
                                            subtitle: Text(
                                                'المعالج: ${e.resolvedBy ?? "—"}'))
                                    ])),
                              if (cursor != null)
                                OutlinedButton(
                                    onPressed:
                                        busy ? null : () => load(more: true),
                                    child: const Text('تحميل الصفحة التالية'))
                            ])))));
  }
}
