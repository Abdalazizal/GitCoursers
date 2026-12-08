import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../core/administration/backup_grants/grant_registry.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_backup_grant_history_screen.dart';
import 'widgets/foundation_metric_grid.dart';

class FoundationBackupGrantDirectoryScreen extends StatelessWidget {
  const FoundationBackupGrantDirectoryScreen(
      {super.key, required this.institutionId});

  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'سجل تفويضات النسخ',
      builder: (_) => _FoundationBackupGrantDirectoryScreenBody(
          institutionId: institutionId));
}

class _FoundationBackupGrantDirectoryScreenBody extends StatefulWidget {
  const _FoundationBackupGrantDirectoryScreenBody(
      {required this.institutionId});

  final String institutionId;

  @override
  State<_FoundationBackupGrantDirectoryScreenBody> createState() =>
      _DirectoryState();
}

class _DirectoryState extends FoundationInstitutionAdminState<
    _FoundationBackupGrantDirectoryScreenBody> {
  final rows = <BackupGrantRow>[];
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
    rows.clear();
    cursor = null;
    loaded = false;
  }

  Future<void> load({bool more = false}) => run(() async {
        final after = more ? cursor : null;
        if (!more) setState(clearData);
        final data = await call('foundationBackupWriteGrantDirectory',
            {'institutionId': widget.institutionId, 'cursor': after});
        final page = BackupGrantPage.parse(data, widget.institutionId, after);
        if (!mounted || !same) return;
        setState(() {
          rows.addAll(page.rows);
          cursor = page.next;
          loaded = true;
        });
      });
  @override
  Widget build(BuildContext context) {
    final visible = rows
        .where((r) =>
            (filter == 'all' || r.status == filter) &&
            r.uid.toLowerCase().contains(query.toLowerCase()))
        .toList();
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar:
                AcademyAppBar(title: const Text('سجل تفويضات النسخ'), actions: [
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
                            title: Text(widget.institutionId),
                            subtitle: const Text(
                                'تفويض إنشاء النسخة فقط. المؤشرات والتصفية تشمل الصفحات المحملة، والحالة حسب وقت القراءة وليست تحققًا من أهلية حساب المدير.'))),
                    FoundationMetricGrid(metrics: [
                      FoundationMetric(
                          title: 'المحملة',
                          value: '${rows.length}',
                          icon: Icons.people_outline),
                      FoundationMetric(
                          title: 'نشطة وقت القراءة',
                          value:
                              '${rows.where((r) => r.status == "active").length}',
                          icon: Icons.verified_user_outlined),
                      FoundationMetric(
                          title: 'غير سارية وقت القراءة',
                          value:
                              '${rows.where((r) => r.status != "active").length}',
                          icon: Icons.timer_off_outlined)
                    ]),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        decoration: const InputDecoration(
                            labelText: 'بحث بمعرف المدير',
                            prefixIcon: Icon(Icons.search)),
                        onChanged: (v) => setState(() => query = v)),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final s in const [
                        'all',
                        'active',
                        'expired',
                        'revoked',
                        'not_yet_active'
                      ])
                        ChoiceChip(
                            label:
                                Text(s == 'all' ? 'الكل' : backupGrantLabel(s)),
                            selected: filter == s,
                            onSelected: (_) => setState(() => filter = s))
                    ]),
                    if (busy) const LinearProgressIndicator(),
                    if (message != null) Text(message!),
                    if (loaded && visible.isEmpty)
                      const HorizonInlineEmpty(
                          'لا توجد نتائج في الصفحات المحملة.'),
                    for (final r in visible)
                      Card(
                          child: Column(children: [
                        ListTile(
                            title: Text(r.uid),
                            subtitle: Text(
                                '${backupGrantLabel(r.status)} • المراجعة ${r.revision}\nالانتهاء: ${DateTime.fromMillisecondsSinceEpoch(r.expiresAtMs).toLocal()}'),
                            trailing: IconButton(
                                tooltip: 'المراجعات',
                                icon: const Icon(Icons.history),
                                onPressed: busy
                                    ? null
                                    : () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                            builder: (_) =>
                                                FoundationBackupGrantHistoryScreen(
                                                    institutionId:
                                                        widget.institutionId,
                                                    targetUid: r.uid)))),
                            onTap: busy
                                ? null
                                : () => Navigator.pop(context, r.uid)),
                      ])),
                    if (cursor != null)
                      OutlinedButton(
                          onPressed: busy ? null : () => load(more: true),
                          child: const Text('تحميل الصفحة التالية')),
                  ])));
  }
}
