import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_report_design.dart';
import '../../core/academy/academy_report_alert.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/foundation_report_alert_card.dart';

class FoundationReportAlertsScreen extends StatelessWidget {
  const FoundationReportAlertsScreen(
      {super.key, this.initialInstitution = '', this.initialDays = 30});
  final String initialInstitution;
  final int initialDays;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تنبيهات تشغيل التقارير',
      builder: (_) => _FoundationReportAlertsScreenBody(
          initialInstitution: initialInstitution, initialDays: initialDays));
}

class _FoundationReportAlertsScreenBody extends StatefulWidget {
  const _FoundationReportAlertsScreenBody(
      {required this.initialInstitution, required this.initialDays});
  final String initialInstitution;
  final int initialDays;

  @override
  State<_FoundationReportAlertsScreenBody> createState() => _AlertsState();
}

class _AlertsState
    extends FoundationInstitutionAdminState<_FoundationReportAlertsScreenBody> {
  late int _days;
  bool _unread = true;
  String? _next;
  final _rows = <AcademyReportAlert>[];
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
  }

  Future<Map<String, dynamic>> _request(
          String action, Map<String, dynamic> fields) =>
      call('foundationReportAlerts', {
        'institutionId': institution.text.trim(),
        'days': _days,
        'action': action,
        ...fields
      });
  Future<void> _load({bool more = false}) => run(() async {
        final p = AcademyReportAlertPage.parse(
            await _request(
                'list', {'cursor': more ? _next : null, 'unreadOnly': _unread}),
            institution.text.trim(),
            _days,
            _unread);
        if (more &&
            p.items.any((r) => _rows.any((old) => old.run.id == r.run.id))) {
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
  Future<void> _ack(AcademyReportAlert r) async {
    final reason = await reasonDialog(
        'تسجيل مراجعة التنبيه', 'هذا إقرار بالاطلاع ولا يعني إصلاح المشكلة.');
    if (reason == null || !_rows.contains(r)) return;
    await run(() async {
      final data = await _request(
          'ack', {'id': r.run.id, 'digest': r.digest, 'reason': reason});
      if (data['scope'] != 'institution_report_alerts' ||
          data['institutionId'] != institution.text.trim() ||
          data['days'] != _days) {
        throw const FormatException('alert result');
      }
      final item = AcademyReportAlert.parse(
          data['item'] as Map, institution.text.trim(), _days);
      if (item.run.id != r.run.id || !item.acknowledged) {
        throw const FormatException('ack');
      }
      if (mounted && same) {
        setState(() {
          clearData();
          message = 'سُجل الاطلاع. أعد تحميل القائمة.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('تنبيهات تشغيل التقارير')),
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
                  SwitchListTile(
                      title: const Text('غير المراجعة فقط'),
                      value: _unread,
                      onChanged: busy
                          ? null
                          : (v) => setState(() {
                                _unread = v;
                                clearData();
                              })),
                  const Text(
                      'تنبيهات مشتركة لمديري المنصة، وليست إشعارات Push. تُنشأ عند تسجيل فشل أو حفظ تقرير جزئي.'),
                  FilledButton(
                      onPressed: busy ? null : () => _load(),
                      child: const Text('تحميل التنبيهات')),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  for (final r in _rows)
                    FoundationReportAlertCard(
                        alert: r, busy: busy, onAck: () => _ack(r)),
                  if (_next != null)
                    OutlinedButton(
                        onPressed: busy ? null : () => _load(more: true),
                        child: const Text('المزيد'))
                ])));
}
