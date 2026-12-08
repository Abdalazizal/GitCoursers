import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_backup_grant_directory_screen.dart';
import 'foundation_backup_grant_history_screen.dart';
import 'foundation_institution_admin_session.dart';

/// Root-only grant administration. Delegates never receive root claims.
class FoundationBackupWriteGrantScreen extends StatelessWidget {
  const FoundationBackupWriteGrantScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تفويض عمليات النسخ',
      builder: (_) => _FoundationBackupWriteGrantScreenBody());
}

class _FoundationBackupWriteGrantScreenBody extends StatefulWidget {
  const _FoundationBackupWriteGrantScreenBody();

  @override
  State<_FoundationBackupWriteGrantScreenBody> createState() => _GrantState();
}

class _GrantState extends FoundationInstitutionAdminState<
    _FoundationBackupWriteGrantScreenBody> {
  final target = TextEditingController();
  Map<String, dynamic>? grant;
  bool loaded = false, active = false;
  int days = 7;
  @override
  void clearData() {
    grant = null;
    loaded = false;
    active = false;
  }

  @override
  void dispose() {
    target.dispose();
    super.dispose();
  }

  void apply(Map<String, dynamic> response) {
    setState(() {
      grant = response['grant'] is Map
          ? Map<String, dynamic>.from(response['grant'] as Map)
          : null;
      active = response['active'] == true;
      loaded = true;
    });
  }

  Future<void> directory() async {
    final inst = institution.text.trim();
    if (!same || busy || inst.isEmpty) return;
    final selected = await Navigator.push<String>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                FoundationBackupGrantDirectoryScreen(institutionId: inst)));
    if (!mounted ||
        !same ||
        inst != institution.text.trim() ||
        selected == null) {
      return;
    }
    setState(() {
      target.text = selected;
      clearData();
    });
    await load();
  }

  Future<void> load() => run(() async {
        setState(clearData);
        apply(await call('foundationBackupWriteGrant', {
          'action': 'get',
          'institutionId': institution.text.trim(),
          'uid': target.text.trim()
        }));
      });
  Future<void> change(bool enable) async {
    if (!same || busy || !loaded) return;
    final id = institution.text.trim(),
        who = target.text.trim(),
        revision = grant?['revision'] ?? 0,
        period = days;
    final reason = await reasonDialog(
        enable ? 'منح تفويض إنشاء نسخة' : 'إبطال التفويض',
        enable
            ? 'يسمح بإنشاء نسخة سياسات فقط لمدة $period يومًا؛ لا يسمح بالاستعادة أو القراءة.'
            : 'إيقاف الإنشاء المفوض فورًا، دون حذف النسخ السابقة.');
    if (reason == null ||
        !mounted ||
        !same ||
        !loaded ||
        id != institution.text.trim() ||
        who != target.text.trim() ||
        revision != (grant?['revision'] ?? 0) ||
        period != days) {
      return;
    }
    await run(() async {
      setState(clearData);
      apply(await call('foundationBackupWriteGrant', {
        'action': enable ? 'grant' : 'revoke',
        'institutionId': id,
        'uid': who,
        'expectedRevision': revision,
        'reason': reason,
        if (enable) 'days': period
      }));
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar:
              AcademyAppBar(title: const Text('تفويض عمليات النسخ'), actions: [
            IconButton(
                tooltip: 'تحديث البيانات',
                onPressed: busy || !same ? null : load,
                icon: const Icon(Icons.refresh_rounded))
          ]),
          body: !same
              ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Card(
                      child: ListTile(
                          leading: Icon(Icons.admin_panel_settings_outlined),
                          title: Text('تفويض محدود للكتابة'),
                          subtitle: Text(
                              'إنشاء نسخة للسياسات الست فقط. لا تعديل للسياسات ولا تصدير ولا استعادة ولا رفع صلاحيات.'))),
                  institutionField(),
                  OutlinedButton.icon(
                      onPressed: busy ? null : directory,
                      icon: const Icon(Icons.list_alt),
                      label: const Text('دليل تفويضات المؤسسة')),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: target,
                      enabled: !busy,
                      onChanged: (_) => setState(clearData),
                      decoration:
                          const InputDecoration(labelText: 'معرف حساب المدير')),
                  FilledButton.icon(
                      onPressed: busy ? null : load,
                      icon: const Icon(Icons.search),
                      label: const Text('فحص التفويض')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (loaded) ...[
                    FoundationMetric(
                        title: 'الحالة وقت الفحص',
                        value: active ? 'نشط' : 'غير نشط',
                        icon: Icons.shield_outlined),
                    if (grant != null)
                      Card(
                          child: ListTile(
                              title: Text('المراجعة ${grant!['revision']}'),
                              subtitle: Text(
                                  'الانتهاء: ${DateTime.fromMillisecondsSinceEpoch(grant!['expiresAtMs'] as int).toLocal()}'))),
                    if (grant != null)
                      OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          FoundationBackupGrantHistoryScreen(
                                              institutionId:
                                                  institution.text.trim(),
                                              targetUid: target.text.trim()))),
                          icon: const Icon(Icons.history),
                          label: const Text('تاريخ المراجعات')),
                    AcademyDropdownFormField<int>(
                        isExpanded: true,
                        initialValue: days,
                        decoration:
                            const InputDecoration(labelText: 'مدة التفويض'),
                        items: [
                          for (final n in [1, 3, 7, 14, 30])
                            DropdownMenuItem(value: n, child: Text('$n يومًا'))
                        ],
                        onChanged:
                            busy ? null : (v) => setState(() => days = v!)),
                    FilledButton(
                        onPressed: busy ? null : () => change(true),
                        child: const Text('منح / تجديد')),
                    OutlinedButton(
                        onPressed: busy || grant?['active'] != true
                            ? null
                            : () => change(false),
                        child: const Text('إبطال التفويض')),
                  ],
                ])));
}
