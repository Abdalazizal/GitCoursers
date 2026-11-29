import 'package:flutter/material.dart';
import 'learning_delivery_preferences_model.dart';

class LearningDeliveryDevicesCard extends StatelessWidget {
  const LearningDeliveryDevicesCard(
      {super.key,
      required this.items,
      required this.enabled,
      required this.busy,
      required this.onRegister,
      required this.onRemove});
  final List<LearningDeliveryDevice> items;
  final bool enabled, busy;
  final VoidCallback onRegister;
  final ValueChanged<String> onRemove;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الأجهزة المرتبطة بالحساب',
                style: Theme.of(context).textTheme.titleLarge),
            const Text(
                'الأجهزة مشتركة مع تنبيهات التقويم. إزالتها توقف الإرسال إليها في النظامين، دون حذف الإشعارات الداخلية.'),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
                onPressed: enabled && !busy ? onRegister : null,
                icon: const Icon(Icons.add_to_home_screen),
                label: const Text('تسجيل الجهاز الحالي')),
            if (items.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text('لا توجد أجهزة محملة.')),
            for (final device in items)
              ListTile(
                  leading: Icon(device.platform == 'web'
                      ? Icons.computer
                      : Icons.phone_android),
                  title: Text(device.platform),
                  subtitle: Text(device.active
                      ? 'ارتباط فعّال'
                      : 'ارتباط يحتاج إعادة التسجيل'),
                  trailing: IconButton(
                      tooltip: 'إزالة الجهاز',
                      onPressed: busy ? null : () => onRemove(device.id),
                      icon: const Icon(Icons.remove_circle_outline))),
          ])));
}
