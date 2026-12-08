import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'foundation_report_delegation_directory_screen.dart';
import '../../core/academy/academy_operations_health.dart';
import 'foundation_report_delegation_history_screen.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_enterprise_report.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';

/// Explicit, temporary report-only delegation. No role elevation.
class FoundationReportDelegationScreen extends StatelessWidget {
  const FoundationReportDelegationScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تفويض التقارير المؤسسية',
      builder: (_) => _FoundationReportDelegationScreenBody());
}

class _FoundationReportDelegationScreenBody extends StatefulWidget {
  const _FoundationReportDelegationScreenBody();

  @override
  State<_FoundationReportDelegationScreenBody> createState() =>
      _DelegationState();
}

class _DelegationState extends FoundationInstitutionAdminState<
    _FoundationReportDelegationScreenBody> {
  final target = TextEditingController();
  Map<String, dynamic>? grant;
  bool loaded = false, active = false, archiveRead = false;
  int days = 7, maxReportDays = 7;
  final Set<String> groups = {'wallets'}, healthGroups = {};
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

  Future<void> load() => run(() async {
        setState(clearData);
        final data = await call('foundationReportDelegation', {
          'action': 'get',
          'institutionId': institution.text.trim(),
          'uid': target.text.trim()
        });
        if (data['scope'] != 'institution_report_delegation') {
          throw StateError('scope');
        }
        setState(() {
          grant = data['grant'] == null
              ? null
              : Map<String, dynamic>.from(data['grant'] as Map);
          active = data['active'] == true;
          loaded = true;
          archiveRead = grant?['archiveRead'] == true;
          healthGroups
            ..clear()
            ..addAll((grant?['healthGroups'] as List? ?? const [])
                .whereType<String>());
        });
      });
  Future<void> change(bool enable) async {
    if (!loaded || busy || !same) return;
    final id = institution.text.trim(),
        who = target.text.trim(),
        revision = grant?['revision'] ?? 0,
        period = days;
    final allowed = groups.toList()..sort();
    final maxDays = maxReportDays, allowArchive = archiveRead;
    final health = healthGroups.toList()..sort();
    if (enable && allowed.isEmpty) {
      setState(() => message = 'اختر قسمًا واحدًا على الأقل.');
      return;
    }
    final reason = await reasonDialog(
        enable ? 'منح تفويض قراءة مؤقت' : 'إبطال التفويض',
        enable
            ? 'يسمح لمدير المؤسسة المحدد بقراءة العدادات التجميعية فقط لمدة $period يومًا.'
            : 'يمنع طلب التقارير الجديدة، ولا يحذف نسخًا سبق عرضها.');
    if (reason == null ||
        !mounted ||
        !same ||
        id != institution.text.trim() ||
        who != target.text.trim() ||
        revision != (grant?['revision'] ?? 0) ||
        period != days ||
        maxDays != maxReportDays ||
        allowArchive != archiveRead ||
        health.length != healthGroups.length ||
        !health.every(healthGroups.contains) ||
        allowed.length != groups.length ||
        !allowed.every(groups.contains)) {
      return;
    }
    await run(() async {
      setState(clearData);
      final data = await call('foundationReportDelegation', {
        'action': enable ? 'grant' : 'revoke',
        'institutionId': id,
        'uid': who,
        'expectedRevision': revision,
        'reason': reason,
        if (enable) 'days': period,
        if (enable) 'groups': allowed,
        if (enable) 'maxReportDays': maxDays,
        if (enable) 'archiveRead': allowArchive,
        if (enable) 'healthGroups': health
      });
      if (data['scope'] != 'institution_report_delegation') {
        throw StateError('scope');
      }
      setState(() {
        grant = Map<String, dynamic>.from(data['grant'] as Map);
        active = data['active'] == true;
        loaded = true;
        archiveRead = grant?['archiveRead'] == true;
        healthGroups
          ..clear()
          ..addAll((grant?['healthGroups'] as List? ?? const [])
              .whereType<String>());
      });
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('تفويض التقارير المؤسسية'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: busy || !same ? null : load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: !same
              ? const Center(child: Text('أعد تسجيل الدخول.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Card(
                      child: ListTile(
                          leading: Icon(Icons.shield_outlined),
                          title: Text('تفويض قراءة فقط'),
                          subtitle: Text(
                              'للمدير الموثق في المؤسسة نفسها. لا يمنح صلاحيات تعديل السياسات أو إدارة الطلاب أو استعادة النسخ.'))),
                  institutionField(),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: target,
                      enabled: !busy,
                      decoration:
                          const InputDecoration(labelText: 'معرف حساب المدير'),
                      onChanged: (_) => setState(clearData)),
                  OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              final id = institution.text.trim();
                              if (id.isEmpty) return;
                              final selected = await Navigator.push<String>(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          FoundationReportDelegationDirectoryScreen(
                                              institutionId: id)));
                              if (selected != null &&
                                  mounted &&
                                  same &&
                                  institution.text.trim() == id) {
                                setState(() {
                                  target.text = selected;
                                  clearData();
                                });
                                await load();
                              }
                            },
                      icon: const Icon(Icons.people_outline),
                      label: const Text('دليل التفويضات المسجلة')),
                  FilledButton.icon(
                      onPressed: busy ? null : load,
                      icon: const Icon(Icons.search),
                      label: const Text('فحص التفويض الحالي')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (loaded) ...[
                    OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        FoundationReportDelegationHistoryScreen(
                                            institutionId:
                                                institution.text.trim(),
                                            targetUid: target.text.trim()))),
                        icon: const Icon(Icons.history),
                        label: const Text('تاريخ التفويض')),
                    Card(
                        child: ListTile(
                            title: Text(active
                                ? 'تفويض نشط وقت الفحص'
                                : 'لا يوجد تفويض سارٍ'),
                            subtitle: Text(
                                'المراجعة: ${grant?["revision"] ?? 0}${grant == null ? "" : "\nالانتهاء: ${DateTime.fromMillisecondsSinceEpoch(grant!["expiresAtMs"] as int).toLocal()}"}'))),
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
                    if (grant != null)
                      Text(
                          'الأقسام الحالية: ${(grant!["groups"] as List).map((x) => AcademyEnterpriseReport.groupLabels[x] ?? x).join("، ")} • أقصى فترة ${grant!["maxReportDays"]} يومًا'),
                    const Text('الأقسام المسموحة في التفويض الجديد'),
                    for (final entry
                        in AcademyEnterpriseReport.groupLabels.entries)
                      CheckboxListTile(
                          value: groups.contains(entry.key),
                          title: Text(entry.value),
                          onChanged: busy
                              ? null
                              : (v) => setState(() {
                                    if (v == true) {
                                      groups.add(entry.key);
                                    } else {
                                      groups.remove(entry.key);
                                    }
                                  })),
                    AcademyDropdownFormField<int>(
                        isExpanded: true,
                        initialValue: maxReportDays,
                        decoration: const InputDecoration(
                            labelText: 'أقصى فترة للتقرير'),
                        items: [
                          for (final n in [7, 30, 90])
                            DropdownMenuItem(value: n, child: Text('$n يومًا'))
                        ],
                        onChanged: busy
                            ? null
                            : (v) => setState(() => maxReportDays = v!)),
                    const Text('صلاحيات المراقبة التشغيلية المستقلة'),
                    for (final e in AcademyOperationsHealth.domains.entries)
                      CheckboxListTile(
                          value: healthGroups.contains(e.key),
                          title: Text(e.value),
                          onChanged: busy
                              ? null
                              : (v) => setState(() {
                                    if (v == true) {
                                      healthGroups.add(e.key);
                                    } else {
                                      healthGroups.remove(e.key);
                                    }
                                  })),
                    SwitchListTile(
                        value: archiveRead,
                        title:
                            const Text('السماح بقراءة الأرشيف ومقارنة اللقطات'),
                        subtitle: const Text(
                            'لا يتضمن التعديل أو الاستعادة أو حذف التقارير.'),
                        onChanged: busy
                            ? null
                            : (v) => setState(() => archiveRead = v)),
                    FilledButton(
                        onPressed:
                            busy || groups.isEmpty ? null : () => change(true),
                        child: const Text('منح / تجديد التفويض')),
                    OutlinedButton(
                        onPressed: busy || grant?['active'] != true
                            ? null
                            : () => change(false),
                        child: const Text('إبطال التفويض'))
                  ]
                ])));
}
