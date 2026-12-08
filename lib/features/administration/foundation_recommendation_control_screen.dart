import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'foundation_recommendation_history_screen.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_recommendation_policy.dart';
import '../../core/academy/academy_recommendation_admin_status.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';
import 'widgets/foundation_recommendation_policy_editor.dart';
import 'widgets/foundation_recommendation_status_panel.dart';

class FoundationRecommendationControlScreen extends StatelessWidget {
  const FoundationRecommendationControlScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'حوكمة التوصيات التعليمية',
      builder: (_) => _FoundationRecommendationControlScreenBody());
}

class _FoundationRecommendationControlScreenBody extends StatefulWidget {
  const _FoundationRecommendationControlScreenBody();

  @override
  State<_FoundationRecommendationControlScreenBody> createState() =>
      _ControlState();
}

class _ControlState extends FoundationInstitutionAdminState<
    _FoundationRecommendationControlScreenBody> {
  AcademyRecommendationPolicy? _policy;
  AcademyRecommendationAdminStatus? _status;
  @override
  void clearData() {
    _policy = null;
    _status = null;
  }

  AcademyRecommendationPolicy _parse(Map r, String inst) {
    if (r['scope'] != 'institution_recommendation_policy' ||
        r['institutionId'] != inst) {
      throw const FormatException('scope');
    }
    return AcademyRecommendationPolicy.parse(r['policy'] as Map);
  }

  Future<void> _load() => run(() async {
        final inst = institution.text.trim(),
            policy = _parse(
                await call('foundationRecommendationPolicy', {
                  'institutionId': institution.text.trim(),
                  'action': 'get'
                }),
                institution.text.trim());
        if (mounted && same && institution.text.trim() == inst) {
          setState(() => _policy = policy);
        }
      });
  Future<void> _save(bool enabled, int daily, int days, bool automatic) async {
    final before = _policy,
        inst = institution.text.trim(),
        reason = await reasonDialog('تعديل سياسة المسح',
            'القيم الجديدة تطبق على الجولات الجديدة؛ إيقاف المسح يمنع الخطوات القادمة.');
    if (reason == null ||
        before == null ||
        _policy != before ||
        institution.text.trim() != inst) {
      return;
    }
    await run(() async {
      final r = _parse(
          await call('foundationRecommendationPolicy', {
            'institutionId': inst,
            'action': 'save',
            'expectedRevision': before.revision,
            'enabled': enabled,
            'dailyStarts': daily,
            'retentionDays': days,
            'automaticAllowed': automatic,
            'reason': reason
          }),
          inst);
      if (r.revision != before.revision + 1) {
        throw const FormatException('revision');
      }
      if (mounted && same) {
        setState(() {
          _policy = r;
          message = 'تم حفظ السياسة.';
        });
      }
    });
  }

  Future<void> _monitor() => run(() async {
        final inst = institution.text.trim(),
            s = AcademyRecommendationAdminStatus.parse(
                await call('foundationRecommendationStatus',
                    {'institutionId': institution.text.trim()}),
                inst);
        if (mounted && same) setState(() => _status = s);
      });
  Future<void> _cleanup() async {
    final inst = institution.text.trim();
    final reason = await reasonDialog('تنظيف اللقطات المنتهية',
        'يحذف الخادم نتائج المسح المنتهية فقط؛ لا يحذف التسجيلات أو الدرجات.');
    if (reason == null || institution.text.trim() != inst) return;
    await run(() async {
      final r = await call('foundationCleanupRecommendations',
          {'institutionId': inst, 'reason': reason});
      if (r['scope'] != 'institution_expired_recommendation_cleanup' ||
          r['institutionId'] != inst) {
        throw const FormatException('cleanup');
      }
      if (mounted && same) {
        setState(() {
          _status = null;
          message =
              'حذف ${r['deleted']} لقطة؛ تعذر ${r['failed']}؛ قد توجد دفعة أخرى: ${r['mayHaveMore']}';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('حوكمة التوصيات التعليمية'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: busy || !same ? null : _load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: !same
              ? const Center(child: Text('أعد تسجيل الدخول.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  institutionField(),
                  OutlinedButton(
                      onPressed: busy
                          ? null
                          : () async {
                              await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                      builder: (_) =>
                                          FoundationRecommendationHistoryScreen(
                                              initialInstitution:
                                                  institution.text.trim())));
                              if (mounted && same) setState(clearData);
                            },
                      child: const Text('تاريخ السياسات وأرشيف الجولات')),
                  FilledButton(
                      onPressed: busy ? null : _load,
                      child: const Text('تحميل السياسة')),
                  if (_policy != null)
                    FoundationRecommendationPolicyEditor(
                        policy: _policy!, busy: busy, onSave: _save),
                  OutlinedButton(
                      onPressed: busy ? null : _monitor,
                      child: const Text('تحميل مؤشرات التشغيل')),
                  OutlinedButton(
                      onPressed: busy ? null : _cleanup,
                      child: const Text('تنظيف اللقطات المنتهية')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (_status != null)
                    FoundationRecommendationStatusPanel(status: _status!)
                ])));
}
