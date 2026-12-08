import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../core/administration/backup_grants/policy_restore_registry.dart';
import 'foundation_policy_restore_history_screen.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_metric_grid.dart';

class FoundationPolicyRestoreDirectoryScreen extends StatelessWidget {
  const FoundationPolicyRestoreDirectoryScreen(
      {super.key, required this.institutionId});

  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'دليل تفويضات الاستعادة',
      builder: (_) => _FoundationPolicyRestoreDirectoryScreenBody(
          institutionId: institutionId));
}

class _FoundationPolicyRestoreDirectoryScreenBody extends StatefulWidget {
  const _FoundationPolicyRestoreDirectoryScreenBody(
      {required this.institutionId});

  final String institutionId;

  @override
  State<_FoundationPolicyRestoreDirectoryScreenBody> createState() =>
      _DirectoryState();
}

class _DirectoryState extends FoundationInstitutionAdminState<
    _FoundationPolicyRestoreDirectoryScreenBody> {
  List<PolicyRestoreDirectoryRow> rows = [];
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
        final page = PolicyRestoreDirectoryPage.parse(
            await call('foundationPolicyRestoreDirectory',
                {'institutionId': widget.institutionId, 'cursor': after}),
            widget.institutionId,
            after);
        if (mounted && same) {
          setState(() {
            rows = [...rows, ...page.items];
            cursor = page.next;
            loaded = true;
          });
        }
      });
  @override
  Widget build(BuildContext context) {
    final visible = rows
        .where((r) =>
            (filter == 'all' || r.status == filter) &&
            r.uid.toLowerCase().contains(query.trim().toLowerCase()))
        .toList();
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('دليل تفويضات الاستعادة'),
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
                                      title: Text(widget.institutionId),
                                      subtitle: const Text(
                                          'اضغط المدير لإدارته. الحالة حسب وقت قراءة الصفحة؛ لا تثبت أهلية المدير الحالية.'))),
                              FoundationMetricGrid(metrics: [
                                FoundationMetric(
                                    title: 'التفويضات المحملة',
                                    value: '${rows.length}',
                                    icon: Icons.people_outline),
                                FoundationMetric(
                                    title: 'نشطة وقت القراءة',
                                    value:
                                        '${rows.where((r) => r.status == "active").length}',
                                    icon: Icons.verified_user_outlined)
                              ]),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  decoration: const InputDecoration(
                                      labelText: 'بحث بمعرف المدير'),
                                  onChanged: (v) => setState(() => query = v)),
                              Wrap(spacing: 8, runSpacing: 4, children: [
                                for (final s in const [
                                  ('all', 'الكل'),
                                  ('active', 'نشطة'),
                                  ('consumed', 'مستهلكة'),
                                  ('expired', 'منتهية'),
                                  ('revoked', 'ملغاة'),
                                  ('not_yet_active', 'لم تبدأ')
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
                              for (final r in visible)
                                Card(
                                    child: ListTile(
                                        title: Text(r.uid),
                                        subtitle: Text(
                                            '${r.label} • مراجعة ${r.revision}\n${DateTime.fromMillisecondsSinceEpoch(r.expiresAt).toLocal()}'),
                                        onTap: busy
                                            ? null
                                            : () =>
                                                Navigator.pop(context, r.uid),
                                        trailing: IconButton(
                                            tooltip: 'التاريخ',
                                            onPressed: busy
                                                ? null
                                                : () => Navigator.push(
                                                    context,
                                                    MaterialPageRoute<void>(
                                                        builder: (_) =>
                                                            FoundationPolicyRestoreHistoryScreen(
                                                                institutionId:
                                                                    widget
                                                                        .institutionId,
                                                                targetUid:
                                                                    r.uid))),
                                            icon: const Icon(Icons.history)))),
                              if (cursor != null)
                                OutlinedButton(
                                    onPressed:
                                        busy ? null : () => load(more: true),
                                    child: const Text('تحميل الصفحة التالية'))
                            ])))));
  }
}
