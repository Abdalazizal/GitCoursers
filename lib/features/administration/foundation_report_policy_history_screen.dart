import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_report_design.dart';
import '../../core/academy/academy_report_policy_revision.dart';
import '../../core/academy/academy_report_schedule.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_report_policy_revision_card.dart';

class FoundationReportPolicyHistoryScreen extends StatelessWidget {
  const FoundationReportPolicyHistoryScreen(
      {super.key, this.initialInstitution = '', this.initialDays = 30});
  final String initialInstitution;
  final int initialDays;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مراجعات سياسة التقارير',
      builder: (_) => _FoundationReportPolicyHistoryScreenBody(
          initialInstitution: initialInstitution, initialDays: initialDays));
}

class _FoundationReportPolicyHistoryScreenBody extends StatefulWidget {
  const _FoundationReportPolicyHistoryScreenBody(
      {required this.initialInstitution, required this.initialDays});
  final String initialInstitution;
  final int initialDays;

  @override
  State<_FoundationReportPolicyHistoryScreenBody> createState() =>
      _HistoryState();
}

class _HistoryState extends FoundationInstitutionAdminState<
    _FoundationReportPolicyHistoryScreenBody> {
  late int _days;
  final _rows = <AcademyReportPolicyRevision>[];
  int? _next;
  AcademyReportSchedule? _policy;
  @override
  void initState() {
    super.initState();
    institution.text = widget.initialInstitution;
    _days = widget.initialDays;
  }

  @override
  void clearData() {
    _rows.clear();
    _next = null;
    _policy = null;
  }

  Future<Map<String, dynamic>> _request(String action,
          [Map<String, dynamic> fields = const {}]) =>
      call('foundationReportSchedule', {
        'institutionId': institution.text.trim(),
        'days': _days,
        'action': action,
        ...fields
      });
  Future<void> _load({bool more = false}) => run(() async {
        final inst = institution.text.trim(), days = _days;
        final policy =
            AcademyReportSchedule.parse(await _request('get'), inst, days);
        final p = AcademyReportPolicyRevisionPage.parse(
            await _request('policyHistory', {'cursor': more ? _next : null}),
            inst,
            days);
        if (more &&
            p.items
                .any((r) => _rows.any((old) => old.revision == r.revision))) {
          throw const FormatException('duplicate');
        }
        if (mounted && same) {
          setState(() {
            if (!more) clearData();
            _policy = policy;
            _rows.addAll(p.items);
            _next = p.next;
          });
        }
      });
  Future<void> _restore(AcademyReportPolicyRevision r) async {
    final p = _policy;
    if (p == null) return;
    final reason = await reasonDialog('استعادة سياسة سابقة',
        'ستحفظ إعدادات المراجعة ${r.revision} كمراجعة جديدة، وتبطل حجز التشغيل السابق. لن تستعيد اللقطات أو تغير بيانات الطلاب.');
    if (reason == null || p != _policy || !_rows.contains(r)) return;
    await run(() async {
      final updated = AcademyReportSchedule.parse(
          await _request('restorePolicy', {
            'expectedRevision': p.revision,
            'sourceRevision': r.revision,
            'reason': reason
          }),
          institution.text.trim(),
          _days);
      if (updated.revision != p.revision + 1) {
        throw const FormatException('policy revision');
      }
      if (mounted && same) {
        setState(() {
          clearData();
          message = 'استعيدت الإعدادات؛ أعد تحميل السجل.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('مراجعات سياسة التقارير')),
          body: !same
              ? const Center(child: Text('أعد تسجيل الدخول.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  institutionField(),
                  AcademyDropdownFormField<int>(
                      isExpanded: true,
                      initialValue: _days,
                      items: [
                        for (final n in [7, 30, 90])
                          DropdownMenuItem(value: n, child: Text('$n يومًا'))
                      ],
                      onChanged: busy
                          ? null
                          : (n) => setState(() {
                                _days = n!;
                                clearData();
                              })),
                  const Text(
                      'تظهر مراجعات السياسة المحفوظة منذ هذا الإصدار فقط. استعادة الإعدادات لا تعيد تاريخ التشغيل أو اللقطات المحذوفة.'),
                  FilledButton(
                      onPressed: busy ? null : () => _load(),
                      child: const Text('تحميل سجل السياسات')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  if (_policy != null)
                    Text('المراجعة الحالية: ${_policy!.revision}'),
                  for (final r in _rows)
                    FoundationReportPolicyRevisionCard(
                        item: r, busy: busy, onRestore: () => _restore(r)),
                  if (_next != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => _load(more: true),
                        child: const Text('المزيد'))
                ])));
}
