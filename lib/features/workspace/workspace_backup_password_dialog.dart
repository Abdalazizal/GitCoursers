import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';

/// Password stays in memory; the caller must not log it or send it to Firebase.
Future<String?> workspaceBackupPassword(BuildContext context,
    {required bool creating}) async {
  final first = TextEditingController(), second = TextEditingController();
  try {
    return await showSettledDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                  title: Text(creating
                      ? 'تشفير النسخة الخارجية'
                      : 'فتح النسخة المشفرة'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'كلمة المرور لا تُحفظ في التطبيق. فقدانها يمنع فتح النسخة.'),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        controller: first,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        onChanged: (_) => refresh(() {}),
                        decoration: const InputDecoration(
                            labelText: 'كلمة المرور (12–128 حرفًا)')),
                    if (creating)
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: second,
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          onChanged: (_) => refresh(() {}),
                          decoration: const InputDecoration(
                              labelText: 'تأكيد كلمة المرور')),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: first.text.length >= 12 &&
                                first.text.length <= 128 &&
                                (!creating || first.text == second.text)
                            ? () => Navigator.pop(ctx, first.text)
                            : null,
                        child: Text(creating ? 'تشفير' : 'فتح'))
                  ],
                )));
  } finally {
    first.clear();
    second.clear();
    first.dispose();
    second.dispose();
  }
}
