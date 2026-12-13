import 'dart:convert';
import 'dart:io' show File;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../text_limits.dart';
import 'horizon_motion_list.dart' show horizonShowDialog;

/// Exports and imports go through files the user picks, not raw text on
/// screen: a person saves «نسخة.json» and opens it again, the same way on a
/// phone, a tablet and a desktop.
class AcademyFileTransfer {
  /// Saves [text] as [fileName] where the user chooses. Where this device
  /// has no save dialog, the content goes to the clipboard instead (it is
  /// never shown as raw text). Returns a sentence for the user.
  static Future<String> saveText(
      {required String text,
      required String fileName,
      required String title,
      String extension = 'json'}) async {
    final bytes = Uint8List.fromList(utf8.encode(text));
    try {
      final path = await FilePicker.platform.saveFile(
          dialogTitle: title,
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: [extension],
          bytes: bytes);
      if (kIsWeb) return 'بدأ تنزيل الملف $fileName.';
      if (path == null) return 'لم يُحفظ الملف: لم يُختر مكان الحفظ.';
      // Desktop save dialogs only return a path; phones write the bytes.
      if (const {
        TargetPlatform.linux,
        TargetPlatform.windows,
        TargetPlatform.macOS
      }.contains(defaultTargetPlatform)) {
        await File(path).writeAsBytes(bytes, flush: true);
      }
      return 'حُفظ الملف $fileName.';
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      return 'لا تتوفر نافذة حفظ على هذا الجهاز؛ نُسخ محتوى الملف إلى '
          'الحافظة لتلصقه في ملف باسم $fileName.';
    }
  }

  /// The text of a file the user opens, or null when they cancel.
  /// Throws [FormatException] for a file that is too large or not UTF-8.
  static Future<String?> pickText(
      {List<String> extensions = const ['json'],
      int maxBytes = 8 * 1024 * 1024}) async {
    final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: extensions, withData: true);
    if (picked == null || picked.files.isEmpty) return null;
    final file = picked.files.single;
    if (file.size > maxBytes || file.bytes == null) {
      throw const FormatException('الملف كبير أو غير قابل للقراءة');
    }
    return utf8.decode(file.bytes!);
  }

  /// Import dialog: «اختيار ملف» is the main action; pasting the file's
  /// text stays available under «لصق النص بدلًا من ذلك» for devices without
  /// file access. Returns the text, or null when cancelled.
  static Future<String?> importDialog(BuildContext context,
      {required String title,
      String? note,
      List<String> extensions = const ['json'],
      int maxBytes = 8 * 1024 * 1024}) {
    return horizonShowDialog<String>(
        context: context,
        builder: (ctx) => _ImportDialog(
            title: title,
            note: note,
            extensions: extensions,
            maxBytes: maxBytes));
  }
}

class _ImportDialog extends StatefulWidget {
  const _ImportDialog(
      {required this.title,
      required this.note,
      required this.extensions,
      required this.maxBytes});
  final String title;
  final String? note;
  final List<String> extensions;
  final int maxBytes;
  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final paste = TextEditingController();
  String? problem;
  bool busy = false;

  @override
  void dispose() {
    paste.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      final text = await AcademyFileTransfer.pickText(
          extensions: widget.extensions, maxBytes: widget.maxBytes);
      if (!mounted) return;
      if (text != null) Navigator.pop(context, text);
    } catch (_) {
      if (mounted) {
        setState(() => problem = 'تعذرت قراءة الملف. اختر الملف الذي صدّرته '
            'من التطبيق (${widget.extensions.map((e) => '.$e').join(' أو ')}).');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.title),
          content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    if (widget.note != null) Text(widget.note!),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                        onPressed: busy ? null : _pick,
                        icon: const Icon(Icons.file_open_outlined),
                        label: const Text('اختيار ملف')),
                    if (problem != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(problem!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))),
                    const SizedBox(height: 8),
                    ExpansionTile(
                        title: const Text('لصق النص بدلًا من ذلك'),
                        children: [
                          TextField(
                              controller: paste,
                              maxLines: 6,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.bulk)
                              ],
                              decoration: const InputDecoration(
                                  labelText: 'محتوى الملف',
                                  border: OutlineInputBorder())),
                          const SizedBox(height: 8),
                          Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: OutlinedButton(
                                  onPressed: () =>
                                      Navigator.pop(context, paste.text),
                                  child: const Text('استخدام النص'))),
                        ]),
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
          ]);
}
