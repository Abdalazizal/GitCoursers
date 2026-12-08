import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

class FoundationCertificateEmergencyScreen extends StatelessWidget {
  const FoundationCertificateEmergencyScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'طوارئ مشاركة الإفادات',
      builder: (_) => _FoundationCertificateEmergencyScreenBody());
}

class _FoundationCertificateEmergencyScreenBody extends StatefulWidget {
  const _FoundationCertificateEmergencyScreenBody();

  @override
  State<_FoundationCertificateEmergencyScreenBody> createState() =>
      _EmergencyState();
}

class _EmergencyState extends FoundationInstitutionAdminState<
    _FoundationCertificateEmergencyScreenBody> {
  Map<String, dynamic>? control;
  @override
  void clearData() {
    control = null;
  }

  Future<void> load() => run(() async {
        final r = await call('foundationCertificateEmergency',
            {'institutionId': institution.text.trim(), 'action': 'get'});
        setState(() => control = r);
      });
  Future<void> change(String action) async {
    final c = control, inst = institution.text.trim();
    if (c == null || busy || !same) return;
    final reason = await reasonDialog(
        'إجراء أمني للمؤسسة',
        action == 'resume'
            ? 'استئناف إصدار الرموز وفق السياسة الحالية. لن تعود الرموز المبطلة صالحة.'
            : 'إبطال جميع رموز المشاركة السابقة للمؤسسة؛ لا تُلغى الإفادات الأصلية ولا تتغير الحصص اليومية.');
    if (reason == null ||
        !mounted ||
        !same ||
        inst != institution.text.trim() ||
        c != control) {
      return;
    }
    await run(() async {
      final r = await call('foundationCertificateEmergency', {
        'institutionId': inst,
        'action': action,
        'expectedEpoch': c['epoch'],
        'expectedFrozen': c['frozen'],
        'reason': reason
      });
      setState(() {
        control = r;
        message = 'حُفظ الإجراء وسجل التدقيق.';
      });
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('طوارئ مشاركة الإفادات'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: busy || !same ? null : load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (!same)
              const Text('تغير الحساب؛ أعد فتح الشاشة.')
            else ...[
              institutionField(),
              const Text(
                  'إجراء شامل للمؤسسة للرموز المؤقتة فقط؛ لا يؤثر في الإفادات الأصلية أو التحقق المباشر منها.'),
              FilledButton(
                  onPressed: busy ? null : load,
                  child: const Text('معاينة الحالة')),
              if (busy) const LinearProgressIndicator(),
              if (message != null) Text(message!),
              if (control != null) ...[
                Card(
                    child: ListTile(
                        leading: const Icon(Icons.shield_outlined),
                        title: Text(control!['frozen'] == true
                            ? 'الإصدار مجمد'
                            : 'الإصدار خاضع للسياسة'),
                        subtitle: Text('جيل الرموز: ${control!['epoch']}'))),
                FilledButton(
                    onPressed: busy
                        ? null
                        : () => change(
                            control!['frozen'] == true ? 'resume' : 'freeze'),
                    child: Text(control!['frozen'] == true
                        ? 'استئناف الإصدار'
                        : 'تجميد الإصدار وإبطال الرموز')),
                OutlinedButton(
                    onPressed: busy ? null : () => change('invalidate'),
                    child: const Text(
                        'إبطال الرموز الحالية دون تغيير حالة التجميد'))
              ]
            ]
          ])));
}
