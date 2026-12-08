import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

class FoundationAwardApprovalScreen extends StatelessWidget {
  const FoundationAwardApprovalScreen({super.key, this.initialInstitution});

  final String? initialInstitution;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'الموافقات المستقلة على إلغاء الجوائز',
      builder: (_) => _FoundationAwardApprovalScreenBody(
          initialInstitution: initialInstitution));
}

class _FoundationAwardApprovalScreenBody extends StatefulWidget {
  const _FoundationAwardApprovalScreenBody({required this.initialInstitution});

  final String? initialInstitution;

  @override
  State<_FoundationAwardApprovalScreenBody> createState() => _ApprovalState();
}

class _ApprovalState extends FoundationInstitutionAdminState<
    _FoundationAwardApprovalScreenBody> {
  final items = <Map<String, dynamic>>[];
  String status = 'pending';
  String? cursor;
  Map<String, dynamic>? historical;
  final revision = TextEditingController();
  @override
  void initState() {
    super.initState();
    institution.text = widget.initialInstitution ?? '';
  }

  @override
  void dispose() {
    revision.dispose();
    super.dispose();
  }

  @override
  void clearData() {
    items.clear();
    cursor = null;
    historical = null;
    revision.clear();
  }

  Future<void> load({bool more = false}) => run(() async {
        final r = await call('foundationListBadgeRevocations', {
          'institutionId': institution.text.trim(),
          'status': status == 'all' ? null : status,
          'cursor': more ? cursor : null
        });
        setState(() {
          if (!more) items.clear();
          items.addAll((r['items'] as List)
              .map((x) => Map<String, dynamic>.from(x as Map)));
          cursor = r['nextCursor'] as String?;
        });
      });
  Future<void> decide(Map r, String action) async {
    final reason = await reasonDialog(
        action == 'approve'
            ? 'اعتماد الإلغاء'
            : action == 'reject'
                ? 'رفض الطلب'
                : 'سحب الطلب',
        'يُسجل القرار ولا يحذف تاريخ الجائزة. الإلغاء المعتمد لا يمكن عكسه.');
    if (reason == null) return;
    await run(() async {
      await call('foundationDecideBadgeRevocation', {
        'institutionId': institution.text.trim(),
        'id': r['id'],
        'expectedDigest': r['digest'],
        'action': action,
        'reason': reason
      });
      setState(() {
        items.clear();
        cursor = null;
        message = 'حُفظ القرار؛ حدّث القائمة.';
      });
    });
  }

  Future<void> expire() => run(() async {
        final r = await call('foundationExpireBadgeRevocations',
            {'institutionId': institution.text.trim()});
        setState(() {
          clearData();
          message =
              'انتهت ${r['expired']} طلبات؛ أخفق ${r['failed']}، ${r['mayHaveMore'] == true ? 'قد توجد دفعات أخرى' : 'اكتمل الفحص الحالي'}.';
        });
      });
  Future<void> history(Map r) => run(() async {
        final n = int.tryParse(revision.text);
        if (n == null || n < 1) throw StateError('revision');
        final x = await call('foundationBadgeRevocationHistory', {
          'institutionId': institution.text.trim(),
          'id': r['id'],
          'revision': n
        });
        setState(
            () => historical = Map<String, dynamic>.from(x['request'] as Map));
      });
  String label(Object? s) => switch (s) {
        'pending' => 'قيد الموافقة',
        'approved' => 'معتمد',
        'rejected' => 'مرفوض',
        'cancelled' => 'مسحوب',
        'expired' => 'منتهي الصلاحية',
        _ => 'غير معروف'
      };
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('الموافقات المستقلة على إلغاء الجوائز')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (!same)
              const Text('تغير الحساب؛ أعد فتح الشاشة.')
            else ...[
              institutionField(),
              const Text(
                  'لا يملك مقدم الطلب اعتماد إلغائه بنفسه. الموافقة من مدير منصة آخر مؤهل خلال سبعة أيام؛ انتهاء الطلب لا يلغي الجائزة.'),
              AcademyDropdownFormField<String>(
                  isExpanded: true,
                  initialValue: status,
                  items: const [
                    DropdownMenuItem(
                        value: 'pending', child: Text('قيد الموافقة')),
                    DropdownMenuItem(value: 'approved', child: Text('معتمدة')),
                    DropdownMenuItem(value: 'rejected', child: Text('مرفوضة')),
                    DropdownMenuItem(value: 'cancelled', child: Text('مسحوبة')),
                    DropdownMenuItem(value: 'expired', child: Text('منتهية')),
                    DropdownMenuItem(value: 'all', child: Text('الكل'))
                  ],
                  onChanged: busy
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() {
                              status = v;
                              clearData();
                            });
                          }
                        }),
              OutlinedButton(
                  onPressed: busy ? null : () => load(),
                  child: const Text('تحميل الطلبات')),
              OutlinedButton(
                  onPressed: busy ? null : expire,
                  child: const Text('إغلاق دفعة الطلبات المنتهية')),
              if (busy) const LinearProgressIndicator(),
              if (message != null) Text(message!),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: revision,
                  enabled: !busy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'رقم المراجعة المراد معاينتها')),
              for (final r in items)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${r['badgeName']} — ${label(r['status'])}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              Text(
                                  'الطالب: ${r['studentUid']} • المراجعة ${r['revision']}'),
                              Text(
                                  'مقدم الطلب: ${r['requestedBy']}\n${r['reason']}'),
                              if (r['decidedBy'] != null)
                                Text(
                                    'القرار: ${r['decidedBy']} • ${r['decisionReason']}'),
                              Wrap(spacing: 8, children: [
                                if (r['status'] == 'pending' &&
                                    r['requestedBy'] != uid) ...[
                                  FilledButton(
                                      onPressed: busy
                                          ? null
                                          : () => decide(r, 'approve'),
                                      child: const Text('اعتماد')),
                                  OutlinedButton(
                                      onPressed: busy
                                          ? null
                                          : () => decide(r, 'reject'),
                                      child: const Text('رفض'))
                                ],
                                if (r['status'] == 'pending' &&
                                    r['requestedBy'] == uid)
                                  OutlinedButton(
                                      onPressed: busy
                                          ? null
                                          : () => decide(r, 'cancel'),
                                      child: const Text('سحب الطلب')),
                                TextButton(
                                    onPressed: busy ? null : () => history(r),
                                    child: const Text('معاينة المراجعة'))
                              ])
                            ]))),
              if (cursor != null)
                OutlinedButton(
                    onPressed: busy ? null : () => load(more: true),
                    child: const Text('المزيد')),
              if (historical != null)
                Card(
                    child: ListTile(
                        title: Text(
                            'تاريخ الطلب — ${label(historical!['status'])}'),
                        subtitle: Text(
                            'مراجعة ${historical!['revision']}\n${historical!['reason']}\n${historical!['decisionReason'] ?? ''}'))),
            ]
          ])));
}
