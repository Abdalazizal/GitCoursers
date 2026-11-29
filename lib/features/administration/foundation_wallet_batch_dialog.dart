import 'package:flutter/material.dart';

/// Explicitly select at most eight wallets from the currently loaded directory.
Future<List<String>?> selectWalletAuditBatch(
  BuildContext context,
  List<Map<String, dynamic>> wallets,
) async {
  final selected = <String>{};
  final candidates = <String, Map<String, dynamic>>{
    for (final row in wallets)
      if (row['studentUid'] is String) row['studentUid'] as String: row,
  };
  return showDialog<List<String>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: const Text('جدولة تدقيق مجموعة محافظ'),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'اختر حتى 8 محافظ من الدليل المحمل. يبدأ فحص مستقل لكل طالب بعد التحقق من أهليته، ولا تُعدّل الأرصدة تلقائيًا.'),
            Text('المختار: ${selected.length} / 8'),
            if (candidates.isEmpty) const Text('حمّل دليل المحافظ أولًا.'),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final entry in candidates.entries)
                  CheckboxListTile(
                    title: Text(entry.key),
                    subtitle: Text('${entry.value['revision'] ?? '—'} إيصال'),
                    value: selected.contains(entry.key),
                    onChanged:
                        selected.length >= 8 && !selected.contains(entry.key)
                            ? null
                            : (value) => refresh(() {
                                  if (value == true) {
                                    selected.add(entry.key);
                                  } else {
                                    selected.remove(entry.key);
                                  }
                                }),
                  ),
              ]),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('رجوع')),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.pop(ctx, selected.toList()),
            child: const Text('تأكيد وجدولة المختار'),
          ),
        ],
      ),
    ),
  );
}
