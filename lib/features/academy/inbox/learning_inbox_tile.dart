import 'package:flutter/material.dart';
import 'learning_inbox_model.dart';

class LearningInboxTile extends StatelessWidget {
  const LearningInboxTile(
      {super.key,
      required this.item,
      required this.selected,
      required this.onSelect});
  final LearningInboxItem item;
  final bool selected;
  final ValueChanged<bool?>? onSelect;
  @override
  Widget build(BuildContext context) => Card(
          child: CheckboxListTile(
        value: selected,
        onChanged: item.unread ? onSelect : null,
        controlAffinity: ListTileControlAffinity.leading,
        secondary: Icon(item.eventType == 'calendarReminder'
            ? Icons.calendar_today_outlined
            : item.unread
                ? Icons.mark_email_unread_outlined
                : Icons.mark_email_read_outlined),
        title: Text(learningInboxEvents[item.eventType] ?? 'إشعار تعليمي'),
        subtitle: Text(
            'الدورة: ${item.courseId} • ${item.createdOn}\n${item.unread ? "غير مقروء" : "تمت القراءة"}${item.dueOn == null ? "" : " • موعد UTC: ${item.dueOn}"}${item.eventStartAtMs == null ? "" : "\nموعد محفوظ: ${DateTime.fromMillisecondsSinceEpoch(item.eventStartAtMs!, isUtc: true).toLocal()}"}'),
        isThreeLine: true,
      ));
}
