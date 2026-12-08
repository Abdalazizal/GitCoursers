import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import '../../core/academy/academy_recommendation_archive_cloud.dart';
import 'academy_recommendation_archive_screen.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_saved_recommendation_cloud.dart';
import '../../core/academy/academy_saved_recommendation_response.dart';
import '../../core/academy/academy_saved_recommendation_item.dart';
import 'academy_recommendation_session.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'widgets/academy_recommendation_quota_panel.dart';
import 'widgets/academy_saved_recommendation_card.dart';
import 'widgets/academy_saved_recommendation_filter.dart';

class AcademySavedRecommendationsScreen extends StatelessWidget {
  const AcademySavedRecommendationsScreen(
      {super.key, required this.institutionId});
  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'خطة متابعتي المحفوظة',
      builder: (_) =>
          _AcademySavedRecommendationsScreenBody(institutionId: institutionId));
}

class _AcademySavedRecommendationsScreenBody extends StatefulWidget {
  const _AcademySavedRecommendationsScreenBody({required this.institutionId});
  final String institutionId;

  @override
  State<_AcademySavedRecommendationsScreenBody> createState() => _SavedState();
}

class _SavedState extends AcademyRecommendationSession<
    _AcademySavedRecommendationsScreenBody> {
  AcademySavedRecommendationResponse? _data;
  String _filter = 'open';
  String? _notice;
  @override
  String get institutionId => widget.institutionId;
  @override
  void clearData() {
    _data = null;
    _filter = 'open';
    _notice = null;
  }

  Future<void> _request(String action,
          {AcademySavedRecommendationItem? item, String? state}) =>
      run(() async {
        final next = await AcademySavedRecommendationCloud(cloud).request(
            action,
            snapshot: _data?.snapshot,
            item: item,
            state: state);
        if (mounted && same) setState(() => _data = next);
      });
  Future<void> _clear() async {
    if (await confirm(
        'حذف نتائج الجولة المحفوظة نهائيًا؟ يجب أن تكون الجولة منتهية أو ملغاة. لن تتغير التسجيلات أو الدرجات.')) {
      await _request('clear');
    }
  }

  Future<void> _archive() async {
    final snapshot = _data?.snapshot;
    if (snapshot == null ||
        !await confirm(
            'حفظ نسخة من الجولة المنتهية؟ ستنتهي صلاحيتها في تاريخ النتائج الأصلي.') ||
        _data?.snapshot != snapshot) {
      return;
    }
    await run(() async {
      await AcademyRecommendationArchiveCloud(cloud).save(snapshot);
      if (mounted && same) {
        setState(() => _notice = 'تم حفظ الجولة في الأرشيف.');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data, s = data?.snapshot;
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(title: const Text('خطة متابعتي المحفوظة')),
            body: !same
                ? const Center(child: Text('تغير الحساب.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    const Text(
                        'هذه ملاحظات شخصية على لقطة سابقة، وليست حالة إنجاز رسمي. قد تتغير الأنشطة أو صلاحية الوصول بعد الرصد. الجولة الجديدة تستبدل النتائج السابقة ما لم تحفظ نسخة مستقلة.'),
                    FilledButton.icon(
                        onPressed: busy ? null : () => _request('get'),
                        icon: const Icon(Icons.refresh),
                        label: const Text('تحميل النتائج من الخادم')),
                    OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        AcademyRecommendationArchiveScreen(
                                            institutionId: institutionId))),
                        child: const Text('أرشيف الجولات')),
                    if (_notice != null) Text(_notice!),
                    if (busy) const LinearProgressIndicator(),
                    if (error != null) Text(error!),
                    if (data != null)
                      AcademyRecommendationQuotaPanel(data: data),
                    if (data != null && s == null)
                      const Text('لا توجد نتائج محفوظة سارية.'),
                    if (s != null) ...[
                      Text(
                          'تنتهي صلاحية العرض: ${DateTime.fromMillisecondsSinceEpoch(s.expiresAtMs).toLocal()}'),
                      Text('نتائج إضافية لم تحفظ بسبب السعة: ${s.omitted}'),
                      AcademySavedRecommendationFilter(
                          snapshot: s,
                          value: _filter,
                          onChanged:
                              busy ? null : (v) => setState(() => _filter = v)),
                      OutlinedButton(
                          onPressed: busy ? null : _archive,
                          child: const Text('حفظ الجولة المنتهية في الأرشيف')),
                      OutlinedButton(
                          onPressed: busy ? null : _clear,
                          child: const Text('حذف النتائج المحفوظة')),
                      for (final item in s.items
                          .where((i) => _filter == 'all' || i.state == _filter))
                        AcademySavedRecommendationCard(
                            item: item,
                            busy: busy,
                            onState: (v) =>
                                _request('state', item: item, state: v))
                    ]
                  ])));
  }
}
