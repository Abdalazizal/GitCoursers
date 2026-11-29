import 'package:flutter/material.dart';

class FoundationReportClockPanel extends StatelessWidget {
  final int? minute;
  final bool busy;
  final ValueChanged<int?> onChange;
  const FoundationReportClockPanel(
      {super.key,
      required this.minute,
      required this.busy,
      required this.onChange});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('توقيت الاستحقاق (UTC)',
                style: Theme.of(context).textTheme.titleLarge),
            SwitchListTile(
                title: const Text('وقت ثابت في اليوم'),
                value: minute != null,
                onChanged: busy ? null : (v) => onChange(v ? 480 : null)),
            if (minute != null)
              OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          final t = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay(
                                  hour: minute! ~/ 60, minute: minute! % 60));
                          if (t != null && context.mounted) {
                            onChange(t.hour * 60 + t.minute);
                          }
                        },
                  icon: const Icon(Icons.schedule),
                  label: Text(
                      '${(minute! ~/ 60).toString().padLeft(2, '0')}:${(minute! % 60).toString().padLeft(2, '0')} UTC')),
            const Text(
                'الوقت ثابت بتوقيت UTC، وليس توقيت الجهاز. يُحفظ مع السياسة. قد يتأخر التنفيذ حتى دورة العامل التالية.'),
          ])));
}
