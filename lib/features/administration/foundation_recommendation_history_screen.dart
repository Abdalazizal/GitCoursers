import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_recommendation_policy.dart';
import '../../core/academy/academy_recommendation_policy_revision.dart';
import '../../core/academy/academy_recommendation_policy_history.dart';
import '../../core/academy/academy_recommendation_archive_status.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';
import 'widgets/foundation_recommendation_policy_revision_card.dart';
import 'widgets/foundation_recommendation_archive_status_panel.dart';

class FoundationRecommendationHistoryScreen extends StatelessWidget {
  const FoundationRecommendationHistoryScreen(
      {super.key, this.initialInstitution = ''});
  final String initialInstitution;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تاريخ سياسات التوصيات والأرشيف',
      builder: (_) => _FoundationRecommendationHistoryScreenBody(
          initialInstitution: initialInstitution));
}

class _FoundationRecommendationHistoryScreenBody extends StatefulWidget {
  const _FoundationRecommendationHistoryScreenBody(
      {required this.initialInstitution});
  final String initialInstitution;

  @override
  State<_FoundationRecommendationHistoryScreenBody> createState() =>
      _HistoryState();
}

class _HistoryState extends FoundationInstitutionAdminState<
    _FoundationRecommendationHistoryScreenBody> {
  AcademyRecommendationPolicy? _current;
  List<AcademyRecommendationPolicyRevision> _rows = [];
  int? _cursor;
  AcademyRecommendationArchiveStatus? _stats;
  @override
  void initState() {
    super.initState();
    institution.text = widget.initialInstitution;
  }

  @override
  void clearData() {
    _current = null;
    _rows = [];
    _cursor = null;
    _stats = null;
  }

  AcademyRecommendationPolicy _parse(Map r, String inst) {
    if (r['scope'] != 'institution_recommendation_policy' ||
        r['institutionId'] != inst) {
      throw const FormatException('policy scope');
    }
    return AcademyRecommendationPolicy.parse(r['policy'] as Map);
  }

  Future<void> _load({bool more = false}) => run(() async {
        final inst = institution.text.trim(), cursor = more ? _cursor : null;
        final p = _parse(
                await call('foundationRecommendationPolicy',
                    {'institutionId': inst, 'action': 'get'}),
                inst),
            page = AcademyRecommendationPolicyHistory.parse(
                await call('foundationRecommendationPolicyHistory',
                    {'institutionId': inst, 'cursor': cursor}),
                inst,
                cursor: cursor);
        if (mounted && same && institution.text.trim() == inst) {
          setState(() {
            _current = p;
            _rows = [if (more) ..._rows, ...page.items];
            _cursor = page.nextCursor;
          });
        }
      });
  Future<void> _restore(AcademyRecommendationPolicyRevision row) async {
    final inst = institution.text.trim(), before = _current;
    if (before == null) return;
    final reason = await reasonDialog('استعادة مراجعة ${row.policy.revision}',
        'تُحفظ القيم كمراجعة جديدة. قد يتوقف التشغيل الخلفي عند إعادة فحص الموافقة؛ لا يتغير احتفاظ اللقطات الحالية.');
    if (reason == null ||
        _current != before ||
        institution.text.trim() != inst) {
      return;
    }
    await run(() async {
      final p = _parse(
          await call('foundationRecommendationPolicy', {
            'institutionId': inst,
            'action': 'restore',
            'expectedRevision': before.revision,
            'sourceRevision': row.policy.revision,
            'reason': reason
          }),
          inst);
      if (p.revision != before.revision + 1) {
        throw const FormatException('policy restore');
      }
      if (mounted && same) {
        setState(() {
          _current = p;
          _rows = [];
          _cursor = null;
          message = 'تمت الاستعادة. أعد تحميل التاريخ.';
        });
      }
    });
  }

  Future<void> _monitor() => run(() async {
        final inst = institution.text.trim(),
            s = AcademyRecommendationArchiveStatus.parse(
                await call('foundationRecommendationArchiveStatus',
                    {'institutionId': inst}),
                inst);
        if (mounted && same) setState(() => _stats = s);
      });
  Future<void> _cleanup() async {
    final inst = institution.text.trim(),
        reason = await reasonDialog('تنظيف أرشيف الجولات',
            'حذف النسخ المؤرشفة المنتهية فقط، دون لمس النتائج الحالية أو الدرجات.');
    if (reason == null || institution.text.trim() != inst) return;
    await run(() async {
      final r = await call('foundationCleanupRecommendationArchive',
          {'institutionId': inst, 'reason': reason});
      if (r['scope'] != 'institution_recommendation_archive_cleanup' ||
          r['institutionId'] != inst) {
        throw const FormatException('cleanup scope');
      }
      if (mounted && same) {
        setState(() {
          _stats = null;
          message =
              'حُذف ${r['deleted']}؛ تعذر ${r['failed']}؛ دفعة أخرى: ${r['mayHaveMore']}';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('تاريخ سياسات التوصيات والأرشيف')),
          body: !same
              ? const Center(child: Text('أعد تسجيل الدخول.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  institutionField(),
                  FilledButton(
                      onPressed: busy ? null : () => _load(),
                      child: const Text('تحميل المراجعات')),
                  if (_current != null)
                    Text('المراجعة الحالية: ${_current!.revision}'),
                  if (_current != null && _rows.isEmpty)
                    const HorizonInlineEmpty(
                        'لا توجد مراجعات مؤرشفة بعد. تُحفظ السياسة السابقة عند أول تعديل جديد.'),
                  for (final row in _rows)
                    FoundationRecommendationPolicyRevisionCard(
                        row: row,
                        onRestore: busy ||
                                _current == null ||
                                row.policy.revision > _current!.revision
                            ? null
                            : () => _restore(row)),
                  if (_cursor != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => _load(more: true),
                        child: const Text('المزيد')),
                  OutlinedButton(
                      onPressed: busy ? null : _monitor,
                      child: const Text('عرض مؤشرات الأرشيف')),
                  OutlinedButton(
                      onPressed: busy ? null : _cleanup,
                      child: const Text('تنظيف الأرشيف المنتهي')),
                  if (_stats != null)
                    FoundationRecommendationArchiveStatusPanel(status: _stats!),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!)
                ])));
}
