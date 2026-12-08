import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/storage/local_store.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/curriculum_workspace_sync.dart';

import '../../core/errors/academy_error_text.dart';

/// Private, non-publishing cross-device curriculum AUTHORING workspace.
/// Requires explicit decisions before overwriting conflicting drafts.
class CurriculumWorkspaceSyncScreen extends StatefulWidget {
  const CurriculumWorkspaceSyncScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<CurriculumWorkspaceSyncScreen> createState() =>
      _CurriculumWorkspaceSyncScreenState();
}

class _CurriculumWorkspaceSyncScreenState
    extends State<CurriculumWorkspaceSyncScreen> {
  bool _busy = false, _backupSaved = false, _auto = false;
  String? _autoSettingKey;
  String? _message;
  CurriculumWorkspaceStatus? _result;
  List<int> _history = [];
  List<Map<String, dynamic>> _media = [];
  final _nodeToLink = TextEditingController();
  int? _restoreVersion;
  final _decisions = <String, String>{};
  late final CurriculumWorkspaceSync _service =
      CurriculumWorkspaceSync(widget.store);
  @override
  void initState() {
    super.initState();
    _loadSetting();
  }

  @override
  void dispose() {
    _nodeToLink.dispose();
    super.dispose();
  }

  Future<void> _loadSetting() async {
    try {
      final key = await CurriculumWorkspaceSync.currentAutoSettingKey();
      if (mounted) {
        setState(() {
          _autoSettingKey = key;
          _auto = widget.store.read(key) == 'true';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => _message = 'تعذر قراءة صلاحية المزامنة: ${describeError(e)}');
      }
    }
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) {
        setState(() => _message =
            'تعذر الإجراء دون تجاوز حماية البيانات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sync() async => _run(() async {
        final result = await _service.sync();
        if (mounted) {
          setState(() {
            _result = result;
            _decisions.clear();
            _backupSaved = false;
            _message = result.message;
          });
        }
      });
  Future<void> _backup() async => _run(() async {
        final local = _service.current();
        final text = AcademyCurriculum.exportBundle(local.nodes, local.links);
        final path = await FilePicker.platform.saveFile(
            fileName:
                'curriculum_before_cloud_resolution_${DateTime.now().millisecondsSinceEpoch}.json',
            dialogTitle: 'احفظ نسخة محلية مؤكدة قبل الاستعادة أو حل التعارض',
            type: FileType.custom,
            allowedExtensions: ['json'],
            bytes: Uint8List.fromList(utf8.encode(text)));
        if (path == null) throw StateError('حفظ النسخة الاحتياطية مطلوب');
        if (mounted) setState(() => _backupSaved = true);
      });
  Future<void> _resolve() async => _run(() async {
        final pending = _result?.pending;
        if (pending == null || !_backupSaved) {
          throw StateError('احفظ النسخة الاحتياطية قبل حل التعارض');
        }
        if (_result!.conflicts.any((key) => !_decisions.containsKey(key))) {
          throw StateError('اتخذ قرارًا لكل تعارض');
        }
        await _service.applyExplicit(pending, _decisions);
        if (mounted) {
          setState(() {
            _result = null;
            _message =
                'نُفّذت قرارات التعارض بعد حفظ النسخة المحلية؛ أعد فتح الاستوديو لتحديث عرضه.';
            _backupSaved = false;
            _decisions.clear();
          });
        }
      });
  Future<void> _getHistory() async => _run(() async {
        final h = await _service.history();
        if (mounted) {
          setState(() {
            _history = h;
            _restoreVersion = h.isEmpty ? null : h.first;
          });
        }
      });
  Future<void> _restore() async => _run(() async {
        if (_restoreVersion == null || !_backupSaved) {
          throw StateError('احفظ نسخة محلية وحدد مراجعة للاستعادة');
        }
        await _service.restoreCloud(_restoreVersion!);
        final result = await _service.sync();
        if (mounted) {
          setState(() {
            _message = result.pending == null
                ? 'استُعيدت النسخة السحابية والمحلية بعد إنشاء نسخة محلية احتياطية.'
                : 'استُعيدت السحابة؛ لم تُمسّ البيانات المحلية بسبب تعارض يحتاج قرارك.';
            _result = result;
            _backupSaved = result.pending != null;
            _decisions.clear();
          });
        }
      });
  static String? _mime(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.mp4')) return 'video/mp4';
    return null;
  }

  Future<void> _loadMedia() async => _run(() async {
        final items = await _service.mediaLibrary();
        if (mounted) setState(() => _media = items);
      });
  Future<void> _uploadMedia() async => _run(() async {
        final chosen = await FilePicker.platform.pickFiles(
            type: FileType.custom,
            allowedExtensions: const [
              'pdf',
              'png',
              'jpg',
              'jpeg',
              'webp',
              'docx',
              'mp3',
              'mp4'
            ],
            withData: true);
        if (chosen == null || chosen.files.isEmpty) return;
        final file = chosen.files.single;
        final mime = _mime(file.name);
        final bytes = file.bytes;
        if (mime == null || bytes == null) {
          throw StateError('تعذر قراءة الملف؛ يجب اختيار ملف حتى 48 ميجابايت');
        }
        if (bytes.length > CurriculumWorkspaceSync.maxAssetBytes) {
          throw StateError(
              'حد المرفق الواحد 48 ميجابايت؛ الملفات الأكبر تحتاج مسار رفع مؤسسي مستقل');
        }
        final asset = await _service.uploadMedia(file.name, mime, bytes);
        final items = await _service.mediaLibrary();
        if (mounted) {
          setState(() {
            _media = items;
            _message =
                'حُفظ ${asset['fileName']} بأمان في مكتبة المرفقات الخاصة بعد التحقق من البصمة.';
          });
        }
      });
  Future<void> _downloadMedia(Map<String, dynamic> item) async =>
      _run(() async {
        final bytes = await _service.downloadMedia(item);
        final fileName = item['fileName'] as String? ?? 'curriculum_asset';
        await FilePicker.platform.saveFile(
            dialogTitle: 'حفظ المرفق الموثق', fileName: fileName, bytes: bytes);
        if (mounted) {
          setState(
              () => _message = 'تحققت من سلامة المرفق واخترت حفظه محليًا.');
        }
      });
  Future<void> _linkMedia(Map<String, dynamic> item) async => _run(() async {
        final node = _nodeToLink.text.trim();
        if (node.isEmpty) {
          throw StateError('أدخل معرف الدرس أو العنصر الأكاديمي أولًا');
        }
        await _service.linkMediaToNode(node, item);
        if (mounted) {
          setState(() => _message =
              'رُبط المرفق بالعنصر المحلي $node. ستزامن الإشارة في المزامنة التالية.');
        }
      });

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
      appBar: AcademyAppBar(title: const Text('المزامنة الآمنة والمرفقات')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Card(
            child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'تُحفظ مسودات المنهج الكبيرة حتى 32 ميجابايت كملفات سحابية غير قابلة للتعديل، '
                    'والمرفقات الخاصة حتى 48 ميجابايت لكل ملف. تتطلب التغييرات المتعارضة قرارًا بشريًا. '
                    'المنهج المنشور في المؤسسة لا يتغير بهذه المزامنة.'))),
        if (_busy) const LinearProgressIndicator(),
        if (_message != null) SelectableText(_message!),
        SwitchListTile(
            title: const Text('مزامنة تلقائية أثناء استخدام التطبيق'),
            subtitle: const Text(
                'تحاول المزامنة كل دقيقتين أو بعد التحرير أو عند فتح التطبيق؛ إغلاق التطبيق يمنع التشغيل المضمون، خصوصًا في الويب.'),
            value: _auto,
            onChanged: _busy || _autoSettingKey == null
                ? null
                : (v) async {
                    await widget.store
                        .write(_autoSettingKey!, v ? 'true' : 'false');
                    if (mounted) setState(() => _auto = v);
                  }),
        HorizonFlow(spacing: 10, runSpacing: 10, children: [
          FilledButton.icon(
              onPressed: _busy ? null : _sync,
              icon: const Icon(Icons.sync),
              label: const Text('مزامنة وسحب التغييرات الآن')),
          OutlinedButton.icon(
              onPressed: _busy ? null : _backup,
              icon: const Icon(Icons.save_alt),
              label: Text(_backupSaved
                  ? 'النسخة المحلية محفوظة'
                  : 'حفظ نسخة احتياطية محلية')),
          OutlinedButton.icon(
              onPressed: _busy ? null : _getHistory,
              icon: const Icon(Icons.history),
              label: const Text('سجل النسخ السحابية')),
        ]),
        if (_result?.pending != null) ...[
          const Divider(),
          Text('التعارضات التي تمنع الكتابة: ${_result!.conflicts.length}',
              style: Theme.of(context).textTheme.titleMedium),
          for (final issue in _result!.issues)
            Text('تحقق من سلامة الارتباطات: $issue'),
          for (final key in _result!.conflicts)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: AcademyDropdownFormField<String>(
                    isExpanded: true,
                    key: ValueKey(key),
                    initialValue: _decisions[key],
                    decoration: InputDecoration(
                        labelText: 'تعارض $key',
                        border: const OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(
                          value: 'local', child: Text('اعتماد السجل المحلي')),
                      DropdownMenuItem(
                          value: 'cloud', child: Text('اعتماد السجل السحابي')),
                    ],
                    onChanged: (value) => setState(() {
                          if (value != null) _decisions[key] = value;
                        }))),
          FilledButton.icon(
              onPressed: _busy || !_backupSaved ? null : _resolve,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('تطبيق قرارات التعارض بعد النسخ الاحتياطي')),
        ],
        if (_history.isNotEmpty) ...[
          const Divider(),
          Text('إصدارات النسخ السحابية الخاصة',
              style: Theme.of(context).textTheme.titleMedium),
          AcademyDropdownFormField<int>(
              isExpanded: true,
              initialValue: _restoreVersion,
              items: [
                for (final n in _history)
                  DropdownMenuItem(
                      value: n, child: Text('المراجعة السحابية $n'))
              ],
              onChanged: (n) => setState(() => _restoreVersion = n)),
          OutlinedButton.icon(
              onPressed: _busy || !_backupSaved ? null : _restore,
              icon: const Icon(Icons.restore),
              label: const Text(
                  'استعادة النسخة المختارة على السحابة دون محو الجهاز')),
        ],
        const Divider(),
        Text('مكتبة المرفقات السحابية الخاصة',
            style: Theme.of(context).textTheme.titleMedium),
        const Text(
            'ارفع PDF أو صورة أو DOCX أو ملفًا صوتيًا/مرئيًا. لا يُنشر المرفق للطلاب، وتظل مراجعة المحتوى وصلاحيات نشره مستقلة.'),
        const SizedBox(height: 8),
        HorizonFlow(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
              onPressed: _busy ? null : _uploadMedia,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('رفع مرفق والتحقق منه')),
          OutlinedButton.icon(
              onPressed: _busy ? null : _loadMedia,
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('تحديث المكتبة')),
        ]),
        const SizedBox(height: 8),
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: _nodeToLink,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
                labelText: 'معرف العنصر الأكاديمي لربط المرفق (اختياري)',
                border: OutlineInputBorder(),
                helperText: 'يمكن نسخ معرف الدرس من استوديو المناهج')),
        if (_media.isEmpty)
          const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                  'لا توجد مرفقات محمّلة في القائمة. اضغط تحديث المكتبة.')),
        for (final item in _media.take(60))
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item['fileName']?.toString() ?? 'مرفق',
                            maxLines: 2,
                            style: Theme.of(context).textTheme.titleSmall),
                        Text(
                            '${item['sizeBytes'] ?? 0} بايت — ${item['mimeType'] ?? ''}',
                            style: Theme.of(context).textTheme.bodySmall),
                        HorizonFlow(spacing: 8, children: [
                          TextButton.icon(
                              onPressed:
                                  _busy ? null : () => _downloadMedia(item),
                              icon: const Icon(Icons.download_outlined),
                              label: const Text('تنزيل مع فحص البصمة')),
                          TextButton.icon(
                              onPressed: _busy ? null : () => _linkMedia(item),
                              icon: const Icon(Icons.link),
                              label: const Text('ربط بالعنصر')),
                        ]),
                      ]))),
        if (_media.length > 60)
          const Text(
              'تعرض أول 60 مرفقًا؛ يتم تحديد السجلات عبر الخدمة الخاصة بالمستخدم.'),
        const SizedBox(height: 16),
        const Text(
            'عند العودة إلى استوديو المناهج اضغط إعادة تحميل البيانات بعد نجاح السحب أو الدمج. بيانات الطلاب والكتالوج المنشور خارج هذه المزامنة.'),
      ]));
}
