import '../../app/widgets/academy_app_bar.dart';
import 'widgets/academy_snow_scope.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/academy/audio_listening.dart';
import '../../core/academy/learning_hall_pdf_notes.dart';
import '../../core/academy/learning_hall_video_observation.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Local data portability for PERSONAL observations only. This screen cannot
/// touch official assessments, enrollment, curriculum or academic evidence.
class LearningHallPrivacyScreen extends StatefulWidget {
  const LearningHallPrivacyScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<LearningHallPrivacyScreen> createState() => _PrivacyState();
}

class _PrivacyState extends State<LearningHallPrivacyScreen> {
  bool _working = false;
  final _selected = <String>{};
  String? _error;
  static const _groups = <String, String>{
    LearningHallVideoObservation.key: 'فيديو الدروس',
    AudioListening.storageKey: 'الملفات الصوتية',
    LearningHallPdfNotes.key: 'صفحات PDF والملاحظات',
  };
  Map<String, List<Map<String, dynamic>>> _read() {
    final rows = {
      for (final key in _groups.keys) key: widget.store.readRecords(key)
    };
    final v = LearningHallVideoObservation.validate(
        rows[LearningHallVideoObservation.key]!);
    final p = LearningHallPdfNotes.validate(rows[LearningHallPdfNotes.key]!);
    if (v.isNotEmpty || p.isNotEmpty) {
      throw FormatException(v.isNotEmpty ? v.first : p.first);
    }
    final audioKeys = <String>{};
    final audios = rows[AudioListening.storageKey]!;
    if (audios.length > AudioListening.maxRecords ||
        audios.any((r) =>
            r['key'] is! String ||
            !audioKeys.add(r['key'].toString()) ||
            AudioListening.validate(r).isNotEmpty)) {
      throw const FormatException(
          'سجلات الاستماع غير صالحة؛ لم يُغيَّر أي سجل');
    }
    return rows;
  }

  Future<void> _export() async {
    if (_working || _selected.isEmpty) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final rows = _read();
      final permitted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تصدير معلومات شخصية غير مشفرة؟'),
                  content: const Text(
                      'ملف JSON سيحتوي على الملاحظات والمواضع المسجلة. '
                      'قد يكشف تفاصيل الدراسة لمن يحصل عليه. خزنه في مكان خاص. '
                      'لا يتضمن هذا التصدير أي نتائج أو بيانات تقييم رسمية.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('فهمت، صدّر'))
                  ]));
      if (permitted != true || !mounted) return;
      final now = DateTime.now().toUtc();
      final content = {
        'kind': 'smart_horizons_private_study_export',
        'version': 1,
        'exportedAt': now.toIso8601String(),
        'personalOnly': true,
        'records': {for (final key in _selected) key: rows[key]},
      };
      final text = jsonEncode(content);
      final digest = sha256.convert(utf8.encode(text)).toString();
      final payload = Uint8List.fromList(
          utf8.encode(jsonEncode({...content, 'payloadSha256': digest})));
      final path = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ سجل التعلم الشخصي',
          type: FileType.custom,
          allowedExtensions: const ['json'],
          bytes: payload,
          fileName: 'smart_horizons_study_${now.millisecondsSinceEpoch}.json');
      if (mounted && path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('حُفظ ملف السجلات الشخصية المحددة.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر التصدير دون تغيير السجلات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _clear() async {
    if (_working || _selected.isEmpty) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final rows = _read();
      final toDelete = _selected.where((key) => rows[key]!.isNotEmpty).toList();
      if (toDelete.isEmpty) throw StateError('المجموعات المحددة فارغة');
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('حذف السجلات الشخصية المحددة؟'),
                  content: Text(
                      'ستُحذف بيانات ${toDelete.map((k) => _groups[k]).join('، ')} '
                      'من هذا الجهاز فقط، ولا يمكن التراجع بعد الحذف دون نسخة تصدير. '
                      'لن تتأثر درجاتك أو دروسك أو الواجبات أو أدلتك الرسمية.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حذف من الجهاز'))
                  ]));
      if (confirmed != true || !mounted) return;
      final raw = {for (final key in toDelete) key: widget.store.read(key)};
      // Immutable expected snapshots prevent an unrelated device-local update
      // from being replaced by a stale delete confirmation.
      final current = _read();
      for (final key in toDelete) {
        if (jsonEncode(current[key]) != jsonEncode(rows[key])) {
          throw StateError('تغيرت السجلات أثناء التأكيد؛ أعد المحاولة');
        }
      }
      await widget.store.writeRecordsBatch(
          {for (final key in toDelete) key: <Map<String, dynamic>>[]},
          expectedRaw: raw);
      if (mounted) {
        setState(() => _selected.clear());
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('حُذفت السجلات الشخصية المختارة من هذا الجهاز فقط.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'لم تُحذف السجلات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
      appBar: AcademyAppBar(title: const Text('خصوصية سجل التعلم')),
      body: ValueListenableBuilder<int>(
          valueListenable: widget.store.revision,
          builder: (context, _, __) {
            Map<String, List<Map<String, dynamic>>>? rows;
            String? issue;
            try {
              rows = _read();
            } catch (e) {
              issue = describeError(e);
            }
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text('تحكم في سجلاتك الشخصية على الجهاز فقط. '
                  'لا تشمل هذه الأداة البيانات الأكاديمية المؤسسية أو سجلات التقدم الرسمية.'),
              const SizedBox(height: 12),
              if (issue != null)
                SelectableText('تم منع التعديل بسبب سلامة البيانات: $issue'),
              if (rows != null)
                for (final entry in _groups.entries)
                  CheckboxListTile(
                      value: _selected.contains(entry.key),
                      title: Text(entry.value),
                      subtitle: Text('${rows[entry.key]!.length} سجلًا محليًا'),
                      onChanged: _working
                          ? (v) {}
                          : (value) => setState(() {
                                if (value == true) {
                                  _selected.add(entry.key);
                                } else {
                                  _selected.remove(entry.key);
                                }
                              })),
              if (_error != null)
                SelectableText(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              if (_working) const LinearProgressIndicator(),
              const SizedBox(height: 12),
              FilledButton.icon(
                  onPressed: rows == null || _working || _selected.isEmpty
                      ? null
                      : _export,
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('تصدير السجلات المحددة JSON')),
              OutlinedButton.icon(
                  onPressed: rows == null || _working || _selected.isEmpty
                      ? null
                      : _clear,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف السجلات المحددة من الجهاز')),
              const SizedBox(height: 12),
              const Text('التصدير لا ينقل هذه الملاحظات تلقائيًا إلى الخادم. '
                  'دفتر الدراسة السحابي الاختياري مستقل ويعمل بعد إثبات تسجيل الطالب.'),
            ]);
          }));
}
