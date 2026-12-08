import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_report_design.dart';
import '../../core/academy/academy_report_trash.dart';
import '../../core/academy/academy_report_archive.dart';
import '../../core/academy/academy_enterprise_report.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_report_trash_card.dart';
import 'widgets/foundation_enterprise_report_panel.dart';

class FoundationReportTrashScreen extends StatelessWidget {
  const FoundationReportTrashScreen(
      {super.key, this.initialInstitution = '', this.initialDays = 30});
  final String initialInstitution;
  final int initialDays;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'سلة استعادة التقارير',
      builder: (_) => _FoundationReportTrashScreenBody(
          initialInstitution: initialInstitution, initialDays: initialDays));
}

class _FoundationReportTrashScreenBody extends StatefulWidget {
  const _FoundationReportTrashScreenBody(
      {required this.initialInstitution, required this.initialDays});
  final String initialInstitution;
  final int initialDays;

  @override
  State<_FoundationReportTrashScreenBody> createState() => _TrashState();
}

class _TrashState
    extends FoundationInstitutionAdminState<_FoundationReportTrashScreenBody> {
  late int _days;
  final _rows = <AcademyReportTrashEntry>[];
  String? _next;
  AcademyReportArchiveSnapshot? _snapshot;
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
    _snapshot = null;
  }

  Future<Map<String, dynamic>> _request(
          String action, Map<String, dynamic> fields) =>
      call('foundationReportTrash', {
        'institutionId': institution.text.trim(),
        'action': action,
        ...fields
      });
  Future<void> _load({bool more = false}) => run(() async {
        final p = AcademyReportTrashPage.parse(
            await _request(
                'list', {'days': _days, 'cursor': more ? _next : null}),
            institution.text.trim(),
            _days);
        if (more && p.items.any((r) => _rows.any((old) => old.id == r.id))) {
          throw const FormatException('duplicate');
        }
        if (mounted && same) {
          setState(() {
            if (!more) clearData();
            _rows.addAll(p.items);
            _next = p.next;
          });
        }
      });
  Future<void> _open(AcademyReportTrashEntry r) => run(() async {
        final d = await _request('get', {'id': r.id});
        final item = AcademyReportTrashEntry.parse(
            d['item'] as Map, institution.text.trim(), _days);
        if (item.digest != r.digest || item.id != r.id) {
          throw const FormatException('changed');
        }
        final s = AcademyReportArchiveSnapshot.parse(
            {...d, 'scope': 'institution_enterprise_report_archive'},
            institution.text.trim(),
            _days);
        if (s.entry.id != r.id || s.entry.digest != r.snapshotDigest) {
          throw const FormatException('snapshot');
        }
        if (mounted && same) setState(() => _snapshot = s);
      });
  Future<void> _change(AcademyReportTrashEntry r, String action,
      {bool? approve}) async {
    final reason = await reasonDialog(
        action == 'restore'
            ? 'استعادة التقرير'
            : action == 'requestPurge'
                ? 'طلب حذف نهائي'
                : action == 'cancelPurge'
                    ? 'سحب طلب الحذف'
                    : approve == true
                        ? 'اعتماد حذف نهائي'
                        : 'رفض طلب الحذف',
        action == 'restore'
            ? 'تعود اللقطة الأصلية ببصمتها إلى الأرشيف.'
            : 'الحذف النهائي لا يمكن التراجع عنه. يلزم مرور 30 يومًا من النقل وطلب معتمد من مدير مستقل خلال سبعة أيام.');
    if (reason == null || !_rows.contains(r)) return;
    await run(() async {
      final d = await _request(action, {
        'id': r.id,
        'digest': r.digest,
        'reason': reason,
        if (approve != null) 'approve': approve
      });
      if (d['scope'] != 'institution_report_trash' ||
          d['institutionId'] != institution.text.trim() ||
          d['id'] != r.id ||
          ![
            'restored',
            'purge_requested',
            'purged',
            'purge_rejected',
            'purge_cancelled'
          ].contains(d['status'])) {
        throw const FormatException('trash result');
      }
      if (mounted && same) {
        setState(() {
          clearData();
          message = 'تم الإجراء؛ أعد تحميل السجل.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('سلة استعادة التقارير')),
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
                      'اللقطات المحذوفة قبل هذا الإصدار ليست قابلة للاستعادة بهذه الخدمة. لا حذف آلي من السلة.'),
                  FilledButton(
                      onPressed: busy ? null : () => _load(),
                      child: const Text('تحميل السلة')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  for (final r in _rows)
                    FoundationReportTrashCard(
                        entry: r,
                        busy: busy,
                        uid: uid,
                        onOpen: () => _open(r),
                        onRestore: () => _change(r, 'restore'),
                        onRequest: () => _change(r, 'requestPurge'),
                        onApprove: () =>
                            _change(r, 'reviewPurge', approve: true),
                        onReject: () =>
                            _change(r, 'reviewPurge', approve: false),
                        onCancel: () => _change(r, 'cancelPurge')),
                  if (_next != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => _load(more: true),
                        child: const Text('المزيد')),
                  if (_snapshot != null) ...[
                    SelectableText(_snapshot!.entry.digest),
                    for (final k in AcademyEnterpriseReport.groupLabels.keys)
                      FoundationEnterpriseReportPanel(
                          report: _snapshot!.report, group: k)
                  ]
                ])));
}
