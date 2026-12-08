import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_recommendation_automation.dart';
import '../../core/academy/academy_recommendation_automation_cloud.dart';
import 'academy_recommendation_session.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'widgets/academy_recommendation_automation_panel.dart';

class AcademyRecommendationAutomationScreen extends StatelessWidget {
  const AcademyRecommendationAutomationScreen(
      {super.key, required this.institutionId});
  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'التشغيل الخلفي للتوصيات',
      builder: (_) => _AcademyRecommendationAutomationScreenBody(
          institutionId: institutionId));
}

class _AcademyRecommendationAutomationScreenBody extends StatefulWidget {
  const _AcademyRecommendationAutomationScreenBody(
      {required this.institutionId});
  final String institutionId;

  @override
  State<_AcademyRecommendationAutomationScreenBody> createState() =>
      _AutomationState();
}

class _AutomationState extends AcademyRecommendationSession<
    _AcademyRecommendationAutomationScreenBody> {
  AcademyRecommendationAutomationResponse? _data;
  @override
  String get institutionId => widget.institutionId;
  @override
  void clearData() => _data = null;
  Future<void> _request(String action) => run(() async {
        final r = await AcademyRecommendationAutomationCloud(cloud)
            .request(action, _data);
        if (mounted && same) setState(() => _data = r);
      });
  Future<void> _enable() async {
    if (await confirm(
        'السماح للخادم بتحليل صفحات تسجيلات الجولة الحالية في الخلفية وحفظ النتائج حتى انتهاء الجولة أو إيقافها؟ لا يغير ذلك درجاتك.')) {
      await _request('enable');
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('التشغيل الخلفي للتوصيات')),
          body: !same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      'يتطلب تفعيل المؤسسة وموافقتك لهذه الجولة. يتم فحص الطابور كل خمس دقائق، ولا يوجد ضمان لاكتمال الجولة قبل انتهاء مهلتها. يمكنك إيقافه في أي وقت.'),
                  FilledButton(
                      onPressed: busy ? null : () => _request('get'),
                      child: const Text('تحميل حالة التشغيل')),
                  if (busy) const LinearProgressIndicator(),
                  if (error != null) Text(error!),
                  if (_data != null)
                    AcademyRecommendationAutomationPanel(
                        data: _data!,
                        busy: busy,
                        onEnable: _enable,
                        onPause: () => _request('pause'))
                ])));
}
