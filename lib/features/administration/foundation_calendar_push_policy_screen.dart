import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';

class FoundationCalendarPushPolicyScreen extends StatelessWidget {
  const FoundationCalendarPushPolicyScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'حوكمة تنبيهات التقويم',
      builder: (_) => _FoundationCalendarPushPolicyScreenBody());
}

class _FoundationCalendarPushPolicyScreenBody extends StatefulWidget {
  const _FoundationCalendarPushPolicyScreenBody();

  @override
  State<_FoundationCalendarPushPolicyScreenBody> createState() =>
      _PolicyState();
}

class _PolicyState extends FoundationInstitutionAdminState<
    _FoundationCalendarPushPolicyScreenBody> {
  Map<String, dynamic>? policy;
  @override
  void clearData() => policy = null;
  Future<void> load() => run(() async {
        final r = await call('foundationCalendarPushPolicy',
            {'institutionId': institution.text.trim(), 'action': 'get'});
        setState(() => policy = Map<String, dynamic>.from(r['policy'] as Map));
      });
  Future<void> save() async {
    final p = policy;
    if (p == null) return;
    final id = institution.text.trim(),
        why = await reasonDialog('حفظ سياسة التنبيهات',
            'عند الإيقاف لن تُرسل التنبيهات المستحقة، ولا يُعاد إرسالها تلقائيًا عند التفعيل. لا يُلغى اشتراك المستخدم أو يُحذف جهازه.');
    if (why == null ||
        !mounted ||
        !same ||
        id != institution.text.trim() ||
        !identical(p, policy)) {
      return;
    }
    await run(() async {
      final r = await call('foundationCalendarPushPolicy',
          {'institutionId': id, 'action': 'save', 'policy': p, 'reason': why});
      setState(() {
        policy = Map<String, dynamic>.from(r['policy'] as Map);
        message = 'حُفظت السياسة.';
      });
    });
  }

  Widget toggle(String key, String label) => SwitchListTile(
      title: Text(label),
      value: policy![key] == true,
      onChanged: busy ? null : (v) => setState(() => policy![key] = v));
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('حوكمة تنبيهات التقويم'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: busy || !same ? null : load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: !same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  institutionField(),
                  FilledButton(
                      onPressed: busy ? null : load,
                      child: const Text('تحميل السياسة')),
                  if (policy != null) ...[
                    Card(
                        child: Column(children: [
                      ListTile(
                          title: const Text('التشغيل المؤسسي'),
                          subtitle: Text('المراجعة ${policy!['revision']}')),
                      toggle('enabled', 'تفعيل التنبيهات'),
                      toggle('allowStudent', 'الطلاب'),
                      toggle('allowTeacher', 'المعلمون'),
                      toggle('allowAdmin', 'الإدارة'),
                      ListTile(
                          title: const Text('سقف تسجيل الأجهزة الجديدة'),
                          trailing: AcademyDropdown<int>(
                              value: policy!['maxDevices'] as int,
                              items: [
                                for (var i = 1; i <= 5; i++)
                                  DropdownMenuItem(value: i, child: Text('$i'))
                              ],
                              onChanged: busy
                                  ? null
                                  : (v) => setState(
                                      () => policy!['maxDevices'] = v!))),
                      const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                              'خفض السقف لا يلغي الأجهزة المسجلة سابقًا. يمكن لصاحب الحساب حذف أجهزته من شاشة التقويم.'))
                    ])),
                    FilledButton.icon(
                        onPressed: busy ? null : save,
                        icon: const Icon(Icons.save),
                        label: const Text('حفظ السياسة'))
                  ],
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!)
                ])));
}
