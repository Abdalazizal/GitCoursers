import 'package:flutter/material.dart';
import 'learning_delivery_preferences_model.dart';

class LearningDeliveryPreferencesCard extends StatelessWidget {
  const LearningDeliveryPreferencesCard(
      {super.key,
      required this.current,
      required this.push,
      required this.email,
      required this.busy,
      required this.onPush,
      required this.onEmail,
      required this.onSave});
  final LearningDeliveryPreferences current;
  final bool push, email, busy;
  final ValueChanged<bool> onPush, onEmail;
  final VoidCallback onSave;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('اختيار قنوات التنبيه',
                style: Theme.of(context).textTheme.titleLarge),
            const Text(
                'تُرسل رسائل عامة فقط. لا تُرسل درجاتك أو إجاباتك أو تفاصيل دروسك. تظل الإشعارات الداخلية محفوظة حتى عند إيقاف القنوات.'),
            SwitchListTile(
                value: push,
                onChanged:
                    busy || (!current.pushAllowed && !push) ? null : onPush,
                title: const Text('تنبيهات الهاتف'),
                subtitle: Text(current.pushAllowed
                    ? 'تحتاج تسجيل جهاز وموافقة نظام التشغيل'
                    : 'غير متاحة وفق سياسة المؤسسة')),
            SwitchListTile(
                value: email,
                onChanged: busy ||
                        ((!current.emailAllowed ||
                                !current.verifiedEmailAvailable) &&
                            !email)
                    ? null
                    : onEmail,
                title: const Text('البريد الإلكتروني الموثق'),
                subtitle: Text(current.emailNeedsConsent
                    ? 'تغير بريدك. أعد تأكيد الموافقة لحفظه مجددًا.'
                    : current.emailAllowed
                        ? 'إرسال عبر مزود البريد المهيأ لدى المؤسسة'
                        : 'غير متاح وفق سياسة المؤسسة')),
            FilledButton.icon(
                onPressed: busy ? null : onSave,
                icon: const Icon(Icons.save_outlined),
                label: const Text('حفظ الموافقة والاختيارات')),
          ])));
}
