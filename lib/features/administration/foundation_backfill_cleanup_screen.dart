import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_backfill_cleanup_preview.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';

class FoundationBackfillCleanupScreen extends StatelessWidget {
  const FoundationBackfillCleanupScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'احتفاظ خطط الترحيل',
      builder: (_) => _FoundationBackfillCleanupScreenBody());
}

class _FoundationBackfillCleanupScreenBody extends StatefulWidget {
  const _FoundationBackfillCleanupScreenBody();

  @override
  State<_FoundationBackfillCleanupScreenBody> createState() => _CleanupState();
}

class _CleanupState extends FoundationInstitutionAdminState<
    _FoundationBackfillCleanupScreenBody> {
  AcademyBackfillCleanupPreview? preview;
  @override
  void clearData() {
    preview = null;
  }

  Future<void> load({bool more = false}) => run(() async {
        final cursor = more ? preview?.nextCursor : null;
        setState(clearData);
        final id = institution.text.trim();
        final raw = await call('foundationBackfillPlanCleanup',
            {'institutionId': id, 'action': 'preview', 'cursor': cursor});
        final p = AcademyBackfillCleanupPreview.parse(raw, id);
        setState(() => preview = p);
      });
  Future<void> remove() async {
    final p = preview, id = institution.text.trim();
    if (p == null || p.items.isEmpty || busy || !same) return;
    final reason = await reasonDialog('حذف خطط منتهية',
        'سيتم حذف ${p.items.length} سجل خطة فقط. لا تُحذف النقاط أو الإيصالات أو سجل التدقيق الأصلي. قد تفقد بيانات تقدم خطة غير مكتملة.');
    if (reason == null ||
        !mounted ||
        !same ||
        preview != p ||
        institution.text.trim() != id) {
      return;
    }
    await run(() async {
      setState(clearData);
      final r = await call('foundationBackfillPlanCleanup',
          {'institutionId': id, 'action': 'delete', ...p.confirmation(reason)});
      if (r['scope'] != 'institution_backfill_plan_cleanup' ||
          r['institutionId'] != id ||
          r['deleted'] != p.items.length) {
        throw const FormatException('cleanup response');
      }
      setState(() => message = 'تم حذف ${r["deleted"]} خطة؛ أعد المعاينة.');
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('احتفاظ خطط الترحيل')),
          body: !same
              ? const Center(child: Text('أعد تسجيل الدخول.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Card(
                      child: ListTile(
                          leading: Icon(Icons.delete_sweep_outlined),
                          title: Text('تنظيف الخطط المنتهية'),
                          subtitle: Text(
                              'بعد مرور سبعة أيام على انتهاء الخطة. تُستبعد الحجوزات النشطة والسجلات غير المطابقة. المعاينة صالحة لعشر دقائق.'))),
                  institutionField(),
                  FilledButton.icon(
                      onPressed: busy ? null : () => load(),
                      icon: const Icon(Icons.search),
                      label: const Text('معاينة الخطط القديمة')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (preview != null) ...[
                    Text(
                        'المؤهلة: ${preview!.items.length} • المستبعدة: ${preview!.skipped}'),
                    for (final r in preview!.items)
                      Card(
                          child: ListTile(
                              title: Text('خطة • ${r["status"]}'),
                              subtitle: Text(
                                  'انتهت: ${DateTime.fromMillisecondsSinceEpoch(r["expiresAtMs"] as int).toLocal()}\nدفعات: ${r["pages"]}'))),
                    FilledButton(
                        onPressed:
                            busy || preview!.items.isEmpty ? null : remove,
                        child: const Text('تأكيد حذف الصفحة المعاينة')),
                    if (preview!.nextCursor != null)
                      OutlinedButton(
                          onPressed: busy ? null : () => load(more: true),
                          child: const Text('الصفحة التالية دون حذف'))
                  ]
                ])));
}
