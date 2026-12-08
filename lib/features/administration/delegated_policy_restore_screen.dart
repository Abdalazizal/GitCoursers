import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'foundation_policy_restore_history_screen.dart';
import 'package:flutter/material.dart';
import '../../core/administration/backup_grants/policy_restore_delegation.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

class DelegatedPolicyRestoreScreen extends StatelessWidget {
  const DelegatedPolicyRestoreScreen({super.key, required this.institutionId});

  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'استعادة السياسات بتفويض',
      builder: (_) =>
          _DelegatedPolicyRestoreScreenBody(institutionId: institutionId));
}

class _DelegatedPolicyRestoreScreenBody extends StatefulWidget {
  const _DelegatedPolicyRestoreScreenBody({required this.institutionId});

  final String institutionId;

  @override
  State<_DelegatedPolicyRestoreScreenBody> createState() => _State();
}

class _State
    extends FoundationInstitutionAdminState<_DelegatedPolicyRestoreScreenBody> {
  PolicyRestoreDelegation? grant;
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
    grant = null;
  }

  Future<void> load() => run(() async {
        setState(clearData);
        final result = PolicyRestoreDelegation.parse(await call(
            'academyOwnPolicyRestoreDelegation',
            {'institutionId': widget.institutionId}));
        if (mounted && same) setState(() => grant = result);
      });
  Future<void> execute() async {
    final previous = grant;
    if (previous == null || previous.status != 'active') return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تنفيذ الاستعادة المفوضة؟'),
                content: const Text(
                    'سيستعيد الخادم السياسات المعتمدة كمراجعات جديدة. قد يعيد تفعيل المساعد والتنبيهات. لا يُسمح بتغيير النسخة أو تجاوز الصلاحية. تحقق من حالة التفويض بعد أي انقطاع.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تنفيذ'))
                ]));
    if (yes != true || !mounted || !same || grant != previous) return;
    await run(() async {
      setState(clearData);
      final result = PolicyRestoreDelegation.parse(await call(
          'academyExecutePolicyRestoreDelegation',
          previous.execution(widget.institutionId)));
      if (result.status != 'consumed' ||
          result.revision != previous.revision ||
          result.backupId != previous.backupId) {
        throw const FormatException('Unexpected execution receipt');
      }
      if (mounted && same) {
        setState(() {
          grant = result;
          message = 'تم تأكيد الاستعادة؛ استُهلك التفويض.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('استعادة السياسات بتفويض')),
          body: !same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Text(widget.institutionId),
                  const Text(
                      'تنفيذ النسخة التي وافقت عليها إدارة المنصة مسبقًا فقط. لا تُعرض تفاصيل السياسات.'),
                  if (grant != null)
                    Card(
                        child: ListTile(
                            leading: Icon(grant!.status == 'consumed'
                                ? Icons.verified
                                : Icons.admin_panel_settings_outlined),
                            title: Text(grant!.label),
                            subtitle:
                                Text('مراجعة التفويض ${grant!.revision}'))),
                  if (grant?.backupId != null)
                    SelectableText('معرف النسخة: ${grant!.backupId}'),
                  if (grant?.expiresAtMs != null)
                    Text(
                        'الانتهاء: ${DateTime.fromMillisecondsSinceEpoch(grant!.expiresAtMs!).toLocal()}'),
                  OutlinedButton.icon(
                      onPressed: busy ? null : load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('تحديث حالة التفويض والإيصال')),
                  FilledButton.icon(
                      onPressed:
                          busy || grant?.status != 'active' ? null : execute,
                      icon: const Icon(Icons.restore),
                      label: const Text('تنفيذ الاستعادة المعتمدة')),
                  OutlinedButton.icon(
                      onPressed: busy || uid == null
                          ? null
                          : () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      FoundationPolicyRestoreHistoryScreen(
                                          institutionId: widget.institutionId,
                                          targetUid: uid!,
                                          own: true))),
                      icon: const Icon(Icons.history),
                      label: const Text('سجل تفويضاتي السابقة')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!)
                ])));
}
