import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_enterprise_report.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';

class FoundationReportDelegationDirectoryScreen extends StatelessWidget {
  const FoundationReportDelegationDirectoryScreen(
      {super.key, required this.institutionId});

  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'دليل التفويضات',
      builder: (_) => _FoundationReportDelegationDirectoryScreenBody(
          institutionId: institutionId));
}

class _FoundationReportDelegationDirectoryScreenBody extends StatefulWidget {
  const _FoundationReportDelegationDirectoryScreenBody(
      {required this.institutionId});

  final String institutionId;

  @override
  State<_FoundationReportDelegationDirectoryScreenBody> createState() =>
      _DirectoryState();
}

class _DirectoryState extends FoundationInstitutionAdminState<
    _FoundationReportDelegationDirectoryScreenBody> {
  final rows = <Map<String, dynamic>>[];
  String? cursor;
  String filter = 'all';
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
        final data = await call('foundationReportDelegationDirectory', {
          'institutionId': widget.institutionId,
          'cursor': more ? cursor : null
        });
        if (data['scope'] != 'institution_report_delegation_directory' ||
            data['institutionId'] != widget.institutionId ||
            data['items'] is! List) {
          throw const FormatException('directory');
        }
        final items = (data['items'] as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
        if (items.length > 20 ||
            items.any((r) =>
                r['uid'] is! String ||
                r['revision'] is! int ||
                !['active', 'revoked', 'inactive_at_read']
                    .contains(r['status']) ||
                r['groups'] is! List ||
                r['expiresAtMs'] is! int) ||
            data['nextCursor'] != null && data['nextCursor'] is! String) {
          throw const FormatException('directory');
        }
        setState(() {
          if (!more) clearData();
          rows.addAll(items);
          cursor = data['nextCursor'] as String?;
        });
      });
  String status(String value) => value == 'active'
      ? 'نشط وقت القراءة'
      : value == 'revoked'
          ? 'مبطل'
          : 'غير سارٍ وقت القراءة';
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('دليل التفويضات'), actions: [
            IconButton(
                tooltip: 'تحديث',
                onPressed: busy ? null : () => load(),
                icon: const Icon(Icons.refresh))
          ]),
          body: !same
              ? const Center(child: Text('أعد تسجيل الدخول.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Text('المؤسسة: ${widget.institutionId}'),
                  const Text(
                      'اختر حسابًا لفحص صلاحياته الحالية. الحالة هنا مخزنة، وليست تحققًا مباشرًا من حساب المدير. التصفية على الصفحات المحملة فقط.'),
                  AcademyDropdownFormField<String>(
                      isExpanded: true,
                      initialValue: filter,
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('الكل')),
                        DropdownMenuItem(value: 'active', child: Text('نشط')),
                        DropdownMenuItem(value: 'revoked', child: Text('مبطل')),
                        DropdownMenuItem(
                            value: 'inactive_at_read', child: Text('غير سارٍ'))
                      ],
                      onChanged:
                          busy ? null : (v) => setState(() => filter = v!)),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  for (final r in rows
                      .where((r) => filter == 'all' || r['status'] == filter))
                    Card(
                        child: ListTile(
                            title: Text(r['uid'] as String),
                            subtitle: Text(
                                '${status(r["status"] as String)} • المراجعة ${r["revision"]}\n${(r["groups"] as List).map((x) => AcademyEnterpriseReport.groupLabels[x] ?? x).join("، ")}'),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: busy
                                ? null
                                : () => Navigator.pop(
                                    context, r['uid'] as String))),
                  if (cursor != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => load(more: true),
                        child: const Text('المزيد')),
                ])));
}
