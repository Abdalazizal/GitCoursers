import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

class FoundationInstitutionParticipationScreen extends StatelessWidget {
  const FoundationInstitutionParticipationScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'سياسة نقاط المؤسسة',
      builder: (_) => _FoundationInstitutionParticipationScreenBody());
}

class _FoundationInstitutionParticipationScreenBody extends StatefulWidget {
  const _FoundationInstitutionParticipationScreenBody();

  @override
  State<_FoundationInstitutionParticipationScreenBody> createState() =>
      _ParticipationState();
}

class _ParticipationState extends FoundationInstitutionAdminState<
    _FoundationInstitutionParticipationScreenBody> {
  final points = TextEditingController(),
      level = TextEditingController(),
      revision = TextEditingController();
  Map<String, dynamic>? loaded;
  bool overridePolicy = false, first = true, lesson = true, all = true;
  @override
  void clearData() {
    loaded = null;
    points.clear();
    level.clear();
    revision.clear();
    overridePolicy = false;
  }

  @override
  void dispose() {
    points.dispose();
    level.dispose();
    revision.dispose();
    super.dispose();
  }

  void apply(Map local, Map effective) {
    overridePolicy = local['override'] != null;
    final p = (local['override'] as Map?) ?? effective;
    points.text = '${p['pointsPerActivity']}';
    level.text = '${p['pointsPerLevel']}';
    first = p['firstBadge'] == true;
    lesson = p['lessonBadge'] == true;
    all = p['loadedBadge'] == true;
  }

  Future<void> load() => run(() async {
        final r = await call('foundationGetInstitutionParticipationPolicy',
            {'institutionId': institution.text.trim()});
        setState(() {
          loaded = r;
          apply(r['local'] as Map, r['effective'] as Map);
        });
      });
  Future<void> history() => run(() async {
        final n = int.tryParse(revision.text);
        if (n == null || n < 1 || loaded == null) throw StateError('revision');
        final r = await call('foundationInstitutionParticipationHistory',
            {'institutionId': institution.text.trim(), 'revision': n});
        setState(() {
          apply(r['policy'] as Map, loaded!['global'] as Map);
          message =
              'قيم تاريخية للمعاينة؛ الحفظ ينشئ مراجعة جديدة. ${r['reason']}';
        });
      });
  Future<void> save() async {
    final p = int.tryParse(points.text),
        l = int.tryParse(level.text),
        current = loaded;
    if (current == null ||
        (overridePolicy &&
            (p == null ||
                p < 0 ||
                p > 100 ||
                l == null ||
                l < 1 ||
                l > 10000))) {
      setState(() => message = 'النقاط 0–100، ونقاط المستوى 1–10000.');
      return;
    }
    final change = overridePolicy
        ? {
            'pointsPerActivity': p,
            'pointsPerLevel': l,
            'firstBadge': first,
            'lessonBadge': lesson,
            'loadedBadge': all
          }
        : null;
    final reason = await reasonDialog('حفظ سياسة المؤسسة',
        'تتغير قيمة النقاط الجديدة فقط؛ الإيصالات السابقة تبقى محفوظة.');
    if (reason == null) return;
    await run(() async {
      final r = await call('foundationSaveInstitutionParticipationPolicy', {
        'institutionId': institution.text.trim(),
        'expectedDigest': current['digest'],
        'override': change,
        'reason': reason
      });
      setState(() {
        loaded = r;
        apply(r['local'] as Map, r['effective'] as Map);
        message = 'حُفظت السياسة كمراجعة جديدة.';
      });
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar:
              AcademyAppBar(title: const Text('سياسة نقاط المؤسسة'), actions: [
            IconButton(
                tooltip: 'تحديث البيانات',
                onPressed: busy || !same ? null : load,
                icon: const Icon(Icons.refresh_rounded))
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (!same)
              const Text('تغير الحساب؛ أعد فتح الشاشة.')
            else ...[
              institutionField(),
              OutlinedButton.icon(
                  onPressed: busy ? null : load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('تحميل السياسة')),
              if (busy) const LinearProgressIndicator(),
              if (message != null) Text(message!),
              if (loaded != null) ...[
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  'المصدر الحالي: ${loaded!['source'] == 'institution' ? 'المؤسسة' : 'المنصة'}'),
                              Text(
                                  'مراجعة المؤسسة: ${(loaded!['local'] as Map)['revision']}'),
                              SwitchListTile(
                                  value: overridePolicy,
                                  onChanged: busy
                                      ? null
                                      : (v) =>
                                          setState(() => overridePolicy = v),
                                  title: const Text('تخصيص سياسة المؤسسة')),
                              if (overridePolicy) ...[
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: points,
                                    enabled: !busy,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText: 'نقاط النشاط (0–100)')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: level,
                                    enabled: !busy,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText: 'نقاط المستوى (1–10000)')),
                                SwitchListTile(
                                    value: first,
                                    onChanged: busy
                                        ? null
                                        : (v) => setState(() => first = v),
                                    title: const Text('شارة أول مشاركة')),
                                SwitchListTile(
                                    value: lesson,
                                    onChanged: busy
                                        ? null
                                        : (v) => setState(() => lesson = v),
                                    title:
                                        const Text('شارة اكتمال أنشطة الدرس')),
                                SwitchListTile(
                                    value: all,
                                    onChanged: busy
                                        ? null
                                        : (v) => setState(() => all = v),
                                    title: const Text(
                                        'شارة اكتمال الأنشطة المحملة')),
                              ],
                              FilledButton(
                                  onPressed: busy ? null : save,
                                  child: const Text('حفظ كمراجعة جديدة'))
                            ]))),
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: revision,
                    enabled: !busy,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'رقم مراجعة سابقة')),
                OutlinedButton(
                    onPressed: busy ? null : history,
                    child: const Text('معاينة المراجعة السابقة')),
              ],
            ],
          ])));
}
