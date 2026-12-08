import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../core/administration/recovery_bundle/bundle_rehearsal_report.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/bounded_report_picker.dart';

class FoundationBundleRehearsalScreen extends StatelessWidget {
  const FoundationBundleRehearsalScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مراجعة الاستعادة المعزولة',
      builder: (_) => _FoundationBundleRehearsalScreenBody());
}

class _FoundationBundleRehearsalScreenBody extends StatefulWidget {
  const _FoundationBundleRehearsalScreenBody();

  @override
  State<_FoundationBundleRehearsalScreenBody> createState() =>
      _RehearsalState();
}

class _RehearsalState extends FoundationInstitutionAdminState<
    _FoundationBundleRehearsalScreenBody> {
  final source = TextEditingController(), target = TextEditingController();
  BundleRehearsalReport? plan, result;
  @override
  void clearData() {
    plan = null;
    result = null;
  }

  @override
  void dispose() {
    source.dispose();
    target.dispose();
    super.dispose();
  }

  Future<void> open(bool preview) => run(() async {
        final i = institution.text.trim(),
            s = source.text.trim(),
            t = target.text.trim();
        bool active() =>
            mounted &&
            same &&
            i == institution.text.trim() &&
            s == source.text.trim() &&
            t == target.text.trim();
        final files = await pickBoundedReports(
            maxBytes: BundleRehearsalReport.maxBytes, active: active);
        if (files == null || !active()) return;
        final parsed = BundleRehearsalReport.parse(files.single, i, s, t);
        if (parsed.preview != preview) {
          throw const FormatException('wrong report');
        }
        if (active()) {
          setState(() {
            if (preview) {
              plan = parsed;
            } else {
              result = parsed;
            }
          });
        }
      });
  Widget details(BundleRehearsalReport r) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(r.preview ? 'خطة الاستعادة المعزولة' : 'نتيجة التحقق المعزول',
                style: Theme.of(context).textTheme.titleMedium),
            Text('السجلات ${r.data['records']} • الوسائط ${r.data['assets']}'),
            if (r.preview)
              Text(
                  'الدفعات ${r.data['batches']} • مشكلات ${r.data['issues']} • تبعيات معطلة ${r.data['blocked']} • قيم غير صالحة ${r.data['invalidValues']}')
            else
              Text(
                  'السجلات المتحققة ${r.data['verifiedRecords']} • الوسائط المتحققة ${r.data['verifiedAssets']} • الدفعات ${r.data['completedBatches']}/${r.data['totalBatches']}'),
            Text(r.preview
                ? (r.data['ready'] == true
                    ? 'جاهزة للتجربة وفق التقرير'
                    : 'غير جاهزة')
                : (r.verified ? 'مطابقة وفق التقرير' : 'التحقق غير مكتمل')),
            ExpansionTile(title: const Text('بصمات التحقق'), children: [
              SelectableText('الحزمة: ${r.data['bundleDigest']}'),
              SelectableText('المحتوى: ${r.data['fingerprint']}'),
              SelectableText('الموافقة: ${r.data['approval']}')
            ])
          ])));
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('مراجعة الاستعادة المعزولة')),
          body: !same
              ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
              : Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            const Card(
                                child: ListTile(
                                    leading: Icon(Icons.security),
                                    title: Text('بيئة اختبار فقط'),
                                    subtitle: Text(
                                        'التقرير محلي غير موقع؛ لا يثبت صحة التخزين الحالي. الاستعادة الفعلية تتطلب محاكي Firestore معزولًا وموافقة صريحة على استخراج الوسائط غير المشفرة.'))),
                            institutionField(),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: source,
                                enabled: !busy,
                                onChanged: (_) => setState(clearData),
                                decoration: const InputDecoration(
                                    labelText: 'مشروع المصدر')),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: target,
                                enabled: !busy,
                                onChanged: (_) => setState(clearData),
                                decoration: const InputDecoration(
                                    labelText: 'مشروع الاختبار demo-shca-*')),
                            FilledButton.icon(
                                onPressed: busy ? null : () => open(true),
                                icon: const Icon(Icons.folder_open),
                                label: const Text('فتح خطة الاستعادة')),
                            OutlinedButton.icon(
                                onPressed: busy ? null : () => open(false),
                                icon: const Icon(Icons.fact_check_outlined),
                                label: const Text('فتح تقرير التحقق')),
                            if (busy) const LinearProgressIndicator(),
                            if (message != null) Text(message!),
                            if (plan != null) details(plan!),
                            if (result != null) details(result!),
                            if (plan != null && result != null)
                              Card(
                                  child: ListTile(
                                      leading: Icon(result!.matchesPlan(plan!)
                                          ? Icons.check_circle_outline
                                          : Icons.warning_amber),
                                      title: Text(result!.matchesPlan(plan!)
                                          ? 'التقرير يرتبط بالخطة المحددة'
                                          : 'التقرير لا يطابق الخطة'),
                                      subtitle: Text(result!.verified
                                          ? 'نتيجة محفوظة: تحقق مكتمل'
                                          : 'نتيجة محفوظة: تحقق غير مكتمل')))
                          ])))));
}
