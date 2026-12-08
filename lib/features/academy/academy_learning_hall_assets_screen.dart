import '../../app/widgets/academy_app_bar.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/academy/academy_learning_hall_assets_cloud.dart';
import '../../core/security/academy_firebase.dart';
import '../library/platform/pdf_view.dart';

import '../../core/errors/academy_error_text.dart';

/// Authenticated student lesson assets. Each click requests a fresh short-lived
/// URL; bytes are stream-capped, size/sha256 verified before viewing or export.
/// Neither signed URLs nor downloaded content are persisted in LocalStore.
class AcademyLearningHallAssetsScreen extends StatefulWidget {
  const AcademyLearningHallAssetsScreen(
      {super.key,
      required this.institutionId,
      required this.cohortId,
      required this.lessonId,
      required this.lessonTitle});
  final String institutionId, cohortId, lessonId, lessonTitle;
  @override
  State<AcademyLearningHallAssetsScreen> createState() => _AssetsState();
}

class _AssetsState extends State<AcademyLearningHallAssetsScreen> {
  final _items = <Map<String, dynamic>>[];
  String? _cursor, _error, _userId;
  bool _busy = false, _hasMore = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _auth() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_userId != null && user.uid != _userId)) {
      throw StateError('تغير حساب الطالب أو البريد غير موثق');
    }
    final claims = (await user.getIdTokenResult()).claims;
    if (claims?['role'] != 'student' ||
        claims?['institutionId'] != widget.institutionId) {
      throw StateError('حساب الطالب أو المؤسسة غير معتمد');
    }
    _userId = user.uid;
    await ensureAcademyAppCheck();
  }

  Future<dynamic> _call(Map<String, dynamic> args) async {
    await _auth();
    final response = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyStudentUnitAssets')
        .call({
      'institutionId': widget.institutionId,
      'cohortId': widget.cohortId,
      'lessonId': widget.lessonId,
      ...args
    });
    return response.data;
  }

  Future<void> _load({bool refresh = false}) async {
    if (_busy || (!_hasMore && !refresh)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final cursor = refresh ? null : _cursor;
      final raw =
          await _call({'action': 'list', if (cursor != null) 'cursor': cursor});
      final data = AcademyLearningHallAssetsCloud.parseList(raw);
      if (data == null) throw StateError('استجابة الملفات غير صالحة');
      final page = [
        for (final r in data['items'] as List)
          Map<String, dynamic>.from(r as Map)
      ];
      if (!mounted) return;
      final all = <Map<String, dynamic>>[if (!refresh) ..._items, ...page];
      final ids = <String>{};
      if (all.any((r) => !ids.add(r['recordId'] as String))) {
        throw StateError('تكرار ملف في صفحات الخادم');
      }
      setState(() {
        _items
          ..clear()
          ..addAll(all);
        _cursor = data['nextCursor'] as String?;
        _hasMore = data['hasMore'] as bool;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر جلب الملفات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Uint8List> _download(Map<String, dynamic> item) async {
    final info =
        await _call({'action': 'download', 'assetId': item['recordId']});
    final url = AcademyLearningHallAssetsCloud.downloadUrl(info);
    if (url == null) {
      throw const FormatException('رابط التنزيل لم يمر بعقد الأمان');
    }
    final declared = item['sizeBytes'] as int;
    if (declared > 24 * 1024 * 1024) {
      throw const FormatException(
          'الملف يتجاوز 24 MiB؛ معاينته أو حفظه من هذه الشاشة غير مدعوم');
    }
    final client = http.Client();
    try {
      final reply = await client.send(http.Request('GET', url));
      if (reply.statusCode != 200) throw StateError('الخادم رفض التنزيل');
      final bytes = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in reply.stream) {
        total += chunk.length;
        if (total > declared || total > 24 * 1024 * 1024) {
          throw const FormatException('بيانات التنزيل تجاوزت الحجم المتوقع');
        }
        bytes.add(chunk);
      }
      final data = bytes.takeBytes();
      if (data.length != declared ||
          sha256.convert(data).toString().toLowerCase() !=
              item['sha256'].toString().toLowerCase()) {
        throw const FormatException('بصمة الملف لا تطابق المصدر الأكاديمي');
      }
      return data;
    } finally {
      client.close();
    }
  }

  Future<void> _open(Map<String, dynamic> item, {required bool save}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _download(item);
      if (!mounted) return;
      if (save) {
        final path = await FilePicker.platform.saveFile(
            dialogTitle: 'حفظ نسخة شخصية من ملف الدرس',
            fileName: item['filename'] as String,
            bytes: data,
            type: FileType.any);
        if (mounted && path != null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('حُفظ الملف في الموقع الذي اخترته.')));
        }
      } else {
        final mime = item['mimeType'] as String;
        Widget viewer;
        if (mime == 'application/pdf' &&
            data.length >= 5 &&
            utf8.decode(data.sublist(0, 5)) == '%PDF-') {
          viewer = pdfView(data);
        } else if (mime == 'image/png' || mime == 'image/jpeg') {
          viewer =
              InteractiveViewer(child: Image.memory(data, fit: BoxFit.contain));
        } else if (mime == 'text/plain' || mime == 'text/markdown') {
          viewer = SingleChildScrollView(
              child: SelectableText(utf8.decode(data, allowMalformed: false)));
        } else {
          throw const FormatException(
              'هذا النوع متاح للحفظ فقط، وليس للمعاينة');
        }
        if (!mounted) return;
        await showDialog<void>(
            context: context,
            builder: (ctx) => Dialog(
                child: SizedBox(
                    width: 820,
                    height: 620,
                    child: Column(children: [
                      ListTile(
                          title: Text(item['filename'].toString()),
                          trailing: IconButton(
                              tooltip: 'إغلاق',
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close))),
                      Expanded(child: viewer),
                    ]))));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            'تعذرت العملية دون حفظ بيانات غير موثوقة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
      appBar: AcademyAppBar(
          title: Text('ملفات الدرس — ${widget.lessonTitle}'),
          actions: [
            IconButton(
                onPressed: _busy ? null : () => _load(refresh: true),
                tooltip: 'إعادة التحقق من الصلاحيات والملفات',
                icon: const Icon(Icons.refresh))
          ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'ملفات منشورة عبر الخادم بعد التحقق من تسجيل الطالب ومتطلبات الدرس. '
            'كل تنزيل يستخدم رابطًا مؤقتًا، ويُتحقق من الحجم والبصمة SHA-256. '
            'لا تعتمد بيانات القاعة هذه على روابط مباشرة محفوظة في التطبيق.'),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          SelectableText(_error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (_items.isEmpty && !_busy)
          const Padding(
              padding: EdgeInsets.all(20),
              child: Text('لا توجد ملفات منشورة ومتاحة لهذا الدرس.')),
        for (final item in _items)
          Card(
              child: ListTile(
                  title: Text(item['filename'] as String),
                  subtitle:
                      Text('${item['mimeType']} • ${item['sizeBytes']} بايت'),
                  trailing: Wrap(children: [
                    IconButton(
                        onPressed:
                            _busy ? null : () => _open(item, save: false),
                        tooltip: 'معاينة الملف بعد التحقق',
                        icon: const Icon(Icons.visibility_outlined)),
                    IconButton(
                        onPressed: _busy ? null : () => _open(item, save: true),
                        tooltip: 'حفظ نسخة شخصية بعد التحقق',
                        icon: const Icon(Icons.download_outlined)),
                  ]))),
        if (_hasMore)
          OutlinedButton(
              onPressed: _busy ? null : _load,
              child: const Text('عرض المزيد من الملفات')),
      ]));
}
