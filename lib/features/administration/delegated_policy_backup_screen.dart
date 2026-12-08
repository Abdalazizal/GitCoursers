import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'delegated_policy_restore_screen.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import '../../core/administration/backup_grants/grant_registry.dart';
import 'foundation_institution_admin_session.dart';

class DelegatedPolicyBackupScreen extends StatelessWidget {
  const DelegatedPolicyBackupScreen({super.key, required this.institutionId});

  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'إنشاء نسخة بتفويض',
      builder: (_) =>
          _DelegatedPolicyBackupScreenBody(institutionId: institutionId));
}

class _DelegatedPolicyBackupScreenBody extends StatefulWidget {
  const _DelegatedPolicyBackupScreenBody({required this.institutionId});

  final String institutionId;

  @override
  State<_DelegatedPolicyBackupScreenBody> createState() =>
      _DelegatedBackupState();
}

class _DelegatedBackupState
    extends FoundationInstitutionAdminState<_DelegatedPolicyBackupScreenBody> {
  String? receipt;
  OwnBackupGrant? status;
  @override
  void initState() {
    super.initState();
    institution.text = widget.institutionId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && same) refresh();
    });
  }

  @override
  void clearData() {
    receipt = null;
    status = null;
  }

  Future<void> refresh() => run(() async {
        setState(clearData);
        final data = await call('academyOwnBackupWriteGrant',
            {'institutionId': widget.institutionId});
        final result = OwnBackupGrant.parse(data, widget.institutionId, uid!);
        if (mounted && same) setState(() => status = result);
      });
  Future<void> create() => run(() async {
        setState(() => receipt = null);
        final previous = status;
        setState(() => status = null);
        final response = await call('academyDelegatedPolicyBackup',
            {'institutionId': widget.institutionId});
        final id = response['id'];
        if (id is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(id) ||
            response['schema'] != 2) {
          throw const FormatException('Invalid backup receipt');
        }
        setState(() {
          status = previous;
          receipt = id;
          message = response['existing'] == true
              ? 'نسخة مطابقة موجودة بالفعل.'
              : 'تم إنشاء النسخة.';
        });
      });
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('إنشاء نسخة بتفويض')),
          body: !same
              ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Card(
                      child: ListTile(
                          leading: const Icon(Icons.business),
                          title: Text(widget.institutionId),
                          subtitle: const Text(
                              'إنشاء نسخة سياسات داخل المؤسسة فقط؛ يتطلب تفويضًا ساريًا من إدارة المنصة. لا تُعرض محتويات النسخة ولا تتغير السياسات الحالية.'))),
                  if (status != null)
                    Card(
                        child: ListTile(
                            title: Text(backupGrantLabel(status!.status)),
                            subtitle: Text(
                                'المراجعة: ${status!.revision}\nوقت الفحص: ${DateTime.fromMillisecondsSinceEpoch(status!.observedAtMs).toLocal()}\n${status!.expiresAtMs == null ? "" : "الانتهاء: ${DateTime.fromMillisecondsSinceEpoch(status!.expiresAtMs!).toLocal()}"}'))),
                  OutlinedButton.icon(
                      onPressed: busy ? null : refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('تحديث حالة التفويض')),
                  FilledButton.icon(
                      onPressed:
                          busy || status?.status != 'active' ? null : create,
                      icon: const Icon(Icons.backup_outlined),
                      label: const Text('إنشاء نسخة السياسات الست')),
                  OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                  builder: (_) => DelegatedPolicyRestoreScreen(
                                      institutionId: widget.institutionId))),
                      icon: const Icon(Icons.restore),
                      label: const Text('تفويض استعادة السياسات المحددة')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (receipt != null)
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: SelectableText('معرف النسخة: $receipt'))),
                ])));
}
