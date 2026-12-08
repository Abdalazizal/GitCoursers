import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import 'foundation_institution_admin_session.dart';
import 'foundation_report_design.dart';

class FoundationLearningDeliveryScreen extends StatelessWidget {
  const FoundationLearningDeliveryScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'حوكمة تنبيهات التعلم',
      builder: (_) => _FoundationLearningDeliveryScreenBody());
}

class _FoundationLearningDeliveryScreenBody extends StatefulWidget {
  const _FoundationLearningDeliveryScreenBody();

  @override
  State<_FoundationLearningDeliveryScreenBody> createState() =>
      _DeliveryState();
}

class _DeliveryState extends FoundationInstitutionAdminState<
    _FoundationLearningDeliveryScreenBody> {
  Map<String, dynamic>? _policy, _report;
  bool _push = false, _email = false;
  final _roles = <String>{};
  @override
  void clearData() {
    _policy = null;
    _report = null;
    _push = false;
    _email = false;
    _roles.clear();
  }

  void _apply(Map<String, dynamic> p) {
    if (p['revision'] is! int ||
        p['push'] is! bool ||
        p['email'] is! bool ||
        p['roles'] is! List) {
      throw const FormatException('policy');
    }
    setState(() {
      _policy = p;
      _push = p['push'] as bool;
      _email = p['email'] as bool;
      _roles
        ..clear()
        ..addAll((p['roles'] as List).cast<String>());
    });
  }

  Future<void> _load() => run(() async {
        final inst = institution.text.trim();
        final res = await call('foundationLearningDeliveryPolicy',
            {'institutionId': inst, 'action': 'get'});
        _apply(Map<String, dynamic>.from(res['policy'] as Map));
        final report = await call(
            'foundationLearningDeliveryReport', {'institutionId': inst});
        if (report['scope'] != 'institution_learning_delivery_aggregate_only' ||
            report['institutionId'] != inst ||
            report['channels'] is! Map) {
          throw const FormatException('report');
        }
        setState(() => _report = report);
      });
  Future<void> _save() async {
    final old = _policy, inst = institution.text.trim();
    if (old == null) return;
    final reason = await reasonDialog('حفظ سياسة قنوات التنبيهات',
        'يتطلب الإرسال موافقة المستخدم أيضًا. لا يفعّل الحفظ رسائل قديمة. البريد يتطلب مزودًا مهيأً على الخادم، وقد تُطبق رسوم عليه.');
    if (reason == null ||
        !mounted ||
        !same ||
        inst != institution.text.trim() ||
        !identical(old, _policy)) {
      return;
    }
    await run(() async {
      final result = await call('foundationLearningDeliveryPolicy', {
        'institutionId': inst,
        'action': 'save',
        'expectedRevision': old['revision'],
        'push': _push,
        'email': _email,
        'roles': _roles.toList(),
        'reason': reason
      });
      _apply(Map<String, dynamic>.from(result['policy'] as Map));
      setState(() => message = 'حُفظت السياسة؛ حدّث المؤشرات.');
    });
  }

  Widget _summary(String key, String label) {
    final channels = _report?['channels'];
    final row = channels is Map ? channels[key] : null;
    final states = row is Map ? row['states'] : null;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: Theme.of(context).textTheme.titleLarge),
              Text('الإجمالي: ${row is Map ? row['total'] ?? '—' : '—'}'),
              for (final e in const {
                'queued': 'في الانتظار',
                'sending': 'قيد الإرسال',
                'accepted': 'قبله المزود',
                'skipped': 'تخطاه النظام',
                'failed': 'فشل'
              }.entries)
                ListTile(
                    dense: true,
                    title: Text(e.value),
                    trailing:
                        Text('${states is Map ? states[e.key] ?? '—' : '—'}')),
              if (row is Map && row['consistent'] != true)
                const Text('العدادات غير متطابقة؛ أعد التحميل.')
            ])));
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
          data: FoundationReportDesign.theme(context),
          child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('حوكمة تنبيهات التعلم'),
                  actions: [
                    IconButton(
                        tooltip: 'تحديث البيانات',
                        onPressed: busy || !same ? null : _load,
                        icon: const Icon(Icons.refresh_rounded))
                  ]),
              body: !same
                  ? const Center(child: Text('تغير الحساب. أعد فتح الشاشة.'))
                  : ListView(padding: const EdgeInsets.all(16), children: [
                      institutionField(),
                      FilledButton.icon(
                          onPressed: busy ? null : _load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('تحميل السياسة والمؤشرات')),
                      if (busy) const LinearProgressIndicator(),
                      if (message != null) Text(message!),
                      if (_policy != null) ...[
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          'قنوات المؤسسة • مراجعة ${_policy!['revision']}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge),
                                      SwitchListTile(
                                          value: _push,
                                          onChanged: busy
                                              ? null
                                              : (v) =>
                                                  setState(() => _push = v),
                                          title: const Text(
                                              'السماح بتنبيهات الهاتف')),
                                      SwitchListTile(
                                          value: _email,
                                          onChanged: busy
                                              ? null
                                              : (v) =>
                                                  setState(() => _email = v),
                                          title: const Text(
                                              'السماح بالبريد الإلكتروني')),
                                      for (final role in const {
                                        'student': 'الطلاب',
                                        'teacher': 'المعلمون',
                                        'admin': 'الإدارة'
                                      }.entries)
                                        CheckboxListTile(
                                            value: _roles.contains(role.key),
                                            onChanged: busy
                                                ? null
                                                : (v) => setState(() {
                                                      if (v == true) {
                                                        _roles.add(role.key);
                                                      } else {
                                                        _roles.remove(role.key);
                                                      }
                                                    }),
                                            title: Text(role.value)),
                                      const Text(
                                          'لا تُرسل تفاصيل أكاديمية عبر القنوات الخارجية. قبول المزود ليس إثبات وصول الرسالة.'),
                                      FilledButton.icon(
                                          onPressed: busy ? null : _save,
                                          icon: const Icon(Icons.save_outlined),
                                          label: const Text('حفظ السياسة'))
                                    ]))),
                        if (_report != null) ...[
                          _summary('push', 'الهاتف'),
                          _summary('email', 'البريد الإلكتروني')
                        ]
                      ]
                    ]))));
}
