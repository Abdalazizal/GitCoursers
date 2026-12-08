import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'foundation_policy_restore_directory_screen.dart';
import 'foundation_policy_restore_history_screen.dart';
import 'package:flutter/material.dart';
import '../../core/administration/backup_grants/policy_restore_delegation.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

/// Issuance requires a current root preview from the policy backup studio.
class FoundationPolicyRestoreDelegationScreen extends StatelessWidget {
  const FoundationPolicyRestoreDelegationScreen(
      {super.key,
      required this.institutionId,
      this.backupId,
      this.expectedDigest});

  final String institutionId;
  final String? backupId, expectedDigest;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تفويض استعادة السياسات',
      builder: (_) => _FoundationPolicyRestoreDelegationScreenBody(
          institutionId: institutionId,
          backupId: backupId,
          expectedDigest: expectedDigest));
}

class _FoundationPolicyRestoreDelegationScreenBody extends StatefulWidget {
  const _FoundationPolicyRestoreDelegationScreenBody(
      {required this.institutionId,
      required this.backupId,
      required this.expectedDigest});

  final String institutionId;
  final String? backupId, expectedDigest;

  @override
  State<_FoundationPolicyRestoreDelegationScreenBody> createState() => _State();
}

class _State extends FoundationInstitutionAdminState<
    _FoundationPolicyRestoreDelegationScreenBody> {
  final target = TextEditingController();
  PolicyRestoreDelegation? grant;
  String? loadedTarget;
  int minutes = 15;
  @override
  void initState() {
    super.initState();
    institution.text = widget.institutionId;
  }

  @override
  void dispose() {
    target.dispose();
    super.dispose();
  }

  @override
  void clearData() {
    grant = null;
    loadedTarget = null;
  }

  Map<String, dynamic> request(String action, String uid) =>
      {'action': action, 'institutionId': widget.institutionId, 'uid': uid};
  bool get matching => grant != null && loadedTarget == target.text.trim();
  Future<void> directory() async {
    final selected = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) => FoundationPolicyRestoreDirectoryScreen(
                institutionId: widget.institutionId)));
    if (!mounted || !same || selected == null) return;
    setState(() {
      target.text = selected;
      clearData();
    });
    await load();
  }

  Future<void> load() => run(() async {
        final uid = target.text.trim();
        setState(clearData);
        final result = PolicyRestoreDelegation.parse(await call(
            'foundationPolicyRestoreDelegation', request('get', uid)));
        if (same && mounted && uid == target.text.trim()) {
          setState(() {
            grant = result;
            loadedTarget = uid;
          });
        }
      });
  Future<void> issue() async {
    final previous = grant, uid = loadedTarget, duration = minutes;
    if (!matching ||
        previous == null ||
        uid == null ||
        widget.backupId == null ||
        widget.expectedDigest == null) {
      return;
    }
    final reason = await reasonDialog('تفويض استعادة نسخة محددة',
        'يُسمح لهذا المدير فقط باستعادة النسخة التي عاينتها، مرة واحدة خلال $duration دقيقة. إذا تغيرت أي سياسة أو إعداد منصة مؤثر سيرفض الخادم التنفيذ. لا يمنح حق الاطلاع على محتوى النسخة.');
    if (reason == null ||
        !same ||
        !mounted ||
        !matching ||
        grant != previous ||
        minutes != duration) {
      return;
    }
    await run(() async {
      setState(clearData);
      final result = PolicyRestoreDelegation.parse(
          await call('foundationPolicyRestoreDelegation', {
        ...request('issue', uid),
        'expectedRevision': previous.revision,
        'backupId': widget.backupId,
        'expectedDigest': widget.expectedDigest,
        'minutes': duration,
        'reason': reason
      }));
      if (same && mounted) {
        setState(() {
          grant = result;
          loadedTarget = uid;
          message = 'تم إصدار التفويض المحدد.';
        });
      }
    });
  }

  Future<void> revoke() async {
    final previous = grant, uid = loadedTarget;
    if (!matching || previous == null || uid == null) return;
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إلغاء التفويض؟'),
                content: const Text(
                    'لن يوقف ذلك معاملة مكتملة قبل وصول الإلغاء. لا تُستعاد السياسات السابقة عند الإلغاء.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('رجوع')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إلغاء التفويض'))
                ]));
    if (yes != true || !mounted || !same || !matching || grant != previous) {
      return;
    }
    await run(() async {
      setState(clearData);
      final r = PolicyRestoreDelegation.parse(await call(
          'foundationPolicyRestoreDelegation',
          {...request('revoke', uid), 'expectedRevision': previous.revision}));
      if (mounted && same) {
        setState(() {
          grant = r;
          loadedTarget = uid;
          message = 'تم إلغاء التفويض.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('تفويض استعادة السياسات'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: busy || !same ? null : load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: !same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Text(widget.institutionId),
                  const Text(
                      'تفويض مستقل عن إنشاء النسخ الاحتياطية. مدير واحد، نسخة محددة، استخدام واحد.'),
                  if (widget.backupId != null)
                    Card(
                        child: ListTile(
                            title: const Text('النسخة التي تمت معاينتها'),
                            subtitle: SelectableText(widget.backupId!))),
                  OutlinedButton.icon(
                      onPressed: busy ? null : directory,
                      icon: const Icon(Icons.people_outline),
                      label: const Text('دليل تفويضات الاستعادة')),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: target,
                      enabled: !busy,
                      decoration:
                          const InputDecoration(labelText: 'معرف المدير UID'),
                      onChanged: (_) => setState(clearData)),
                  OutlinedButton.icon(
                      onPressed: busy ? null : load,
                      icon: const Icon(Icons.search),
                      label: const Text('فحص التفويض الحالي')),
                  if (grant != null)
                    Card(
                        child: ListTile(
                            title: Text(grant!.label),
                            subtitle: Text(
                                'المراجعة ${grant!.revision}\n${grant!.backupId ?? ""}\n${grant!.expiresAtMs == null ? "" : DateTime.fromMillisecondsSinceEpoch(grant!.expiresAtMs!).toLocal()}'))),
                  if (matching)
                    OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        FoundationPolicyRestoreHistoryScreen(
                                            institutionId: widget.institutionId,
                                            targetUid: loadedTarget!))),
                        icon: const Icon(Icons.history),
                        label: const Text('تاريخ التفويضات')),
                  if (widget.backupId != null) ...[
                    AcademyDropdownFormField<int>(
                        isExpanded: true,
                        initialValue: minutes,
                        decoration: const InputDecoration(
                            labelText: 'الصلاحية بالدقائق'),
                        items: [
                          for (final n in [5, 15, 30, 60])
                            DropdownMenuItem(value: n, child: Text('$n'))
                        ],
                        onChanged: busy
                            ? null
                            : (v) => setState(() => minutes = v ?? 15)),
                    FilledButton.icon(
                        onPressed: busy ||
                                !matching ||
                                const ['active', 'not_yet_active']
                                    .contains(grant?.status)
                            ? null
                            : issue,
                        icon: const Icon(Icons.verified_user_outlined),
                        label: const Text('إصدار تفويض محدد'))
                  ],
                  OutlinedButton.icon(
                      onPressed: busy ||
                              !matching ||
                              !const ['active', 'expired', 'not_yet_active']
                                  .contains(grant?.status)
                          ? null
                          : revoke,
                      icon: const Icon(Icons.block),
                      label: const Text('إلغاء تفويض قائم')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!)
                ])));
}
