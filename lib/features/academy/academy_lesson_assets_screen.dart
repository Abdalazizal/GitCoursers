import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/horizon_motion_list.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_lesson_assets_cloud.dart';
import '../../core/security/academy_firebase.dart';

import '../../core/errors/academy_error_text.dart';

/// Server-reviewed lesson files; unrelated to local, offline-only attachments.
/// Never calls getDownloadURL: a download must pass current Storage Rules.
class AcademyLessonAssetsScreen extends StatefulWidget {
  const AcademyLessonAssetsScreen(
      {super.key,
      required this.lessonId,
      required this.lessonTitle,
      this.programId});
  final String lessonId;
  final String lessonTitle;
  final String? programId;
  @override
  State<AcademyLessonAssetsScreen> createState() => _AcademyLessonAssetsState();
}

class _AcademyLessonAssetsState extends State<AcademyLessonAssetsScreen> {
  static const _pageSize = 30;
  final _assets = <Map<String, dynamic>>[];
  QueryDocumentSnapshot<Map<String, dynamic>>? _cursor;
  String? _institution, _role, _uid, _error;
  String? _cohortId;
  bool _busy = false, _loading = false, _hasMore = true;
  String? _studentCursor;
  bool get _staff => _role == 'teacher' || _role == 'admin';

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<User> _verifiedUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_uid != null && user.uid != _uid)) {
      throw StateError('تغير الحساب أو لم يُؤكد البريد؛ أعد فتح الشاشة');
    }
    final token = await user.getIdTokenResult();
    if (_institution != null &&
        token.claims?['institutionId'] != _institution) {
      throw StateError('تغيرت المؤسسة؛ أعد فتح الشاشة');
    }
    if (_role != null && token.claims?['role'] != _role) {
      throw StateError('تغير الدور؛ أعد فتح الشاشة');
    }
    return user;
  }

  Future<void> _initialize() async {
    try {
      final user = await _verifiedUser();
      final token = await user.getIdTokenResult();
      final institution = token.claims?['institutionId'];
      final role = token.claims?['role'];
      if (institution is! String ||
          institution.isEmpty ||
          !const {'student', 'teacher', 'admin'}.contains(role)) {
        throw StateError('ليس لديك دور مؤسسي لعرض مرفقات الدروس');
      }
      AcademyLessonAssetsCloud.storagePath(
          institution, widget.lessonId, 'a_0123456789ABCDEFGHIJKL');
      if (!mounted) return;
      setState(() {
        _uid = user.uid;
        _institution = institution;
        _role = role;
      });
      if (!_staff) {
        await _chooseCohort();
      } else {
        await _loadMore();
      }
    } catch (error) {
      if (mounted) setState(() => _error = describeError(error));
    }
  }

  Future<void> _chooseCohort() async {
    if (_staff || widget.programId == null) {
      if (!_staff) {
        throw StateError('يفتقد مسار الطالب معرف البرنامج لاختيار شعبة');
      }
      return;
    }
    final result = await _call('academyProgramAdmissions', {
      'action': 'registrationCohorts',
      'institutionId': _institution,
      'programId': widget.programId,
    });
    final options = (result['items'] as List? ?? [])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    if (!mounted) return;
    final row = await showSettledDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialog) => SimpleDialog(
            title: const Text('اختر الشعبة المعتمدة'),
            children: options
                .where((r) => r['id'] is String && r['title'] is String)
                .map((r) => SimpleDialogOption(
                    onPressed: () => Navigator.pop(dialog, r),
                    child: Text(r['title'] as String)))
                .toList()));
    if (row == null || !mounted) return;
    setState(() {
      _cohortId = row['id'] as String;
      _assets.clear();
      _studentCursor = null;
      _hasMore = true;
    });
    await _loadMore();
  }

  CollectionReference<Map<String, dynamic>> get _collection =>
      FirebaseFirestore.instance
          .collection('institutions')
          .doc(_institution!)
          .collection('academy_lesson_assets');

  Future<void> _loadMore() async {
    if (_loading || !_hasMore || _institution == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _verifiedUser();
      if (!_staff) {
        if (_cohortId == null) {
          throw StateError('اختر الشعبة المعتمدة لقراءة المرفقات');
        }
        final data = await _call('academyStudentUnitAssets', {
          'action': 'list',
          'institutionId': _institution,
          'lessonId': widget.lessonId,
          'cohortId': _cohortId,
          if (_studentCursor != null) 'cursor': _studentCursor,
        });
        final seen = _assets.map((item) => item['assetId']).toSet();
        final valid = <Map<String, dynamic>>[];
        for (final raw in (data['items'] as List? ?? [])) {
          if (raw is! Map) continue;
          final item = Map<String, dynamic>.from(raw);
          final id = item['recordId'];
          if (id is! String) continue;
          final parsed = AcademyLessonAssetsCloud.readable(id, item,
              institutionId: _institution!,
              lessonId: widget.lessonId,
              staff: false);
          if (parsed != null && seen.add(id)) valid.add(parsed);
        }
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
        setState(() {
          _assets.addAll(valid);
          _studentCursor = data['nextCursor'] as String?;
          _hasMore = data['hasMore'] == true;
        });
        return;
      }
      Query<Map<String, dynamic>> query =
          _collection.where('lessonId', isEqualTo: widget.lessonId);
      if (!_staff) query = query.where('status', isEqualTo: 'published');
      query = query.orderBy(FieldPath.documentId).limit(_pageSize);
      if (_cursor != null) query = query.startAfterDocument(_cursor!);
      final page = await query.get(const GetOptions(source: Source.server));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != _uid) return;
      final known = _assets.map((item) => item['assetId']).toSet();
      final valid = <Map<String, dynamic>>[];
      for (final doc in page.docs) {
        final item = AcademyLessonAssetsCloud.readable(doc.id, doc.data(),
            institutionId: _institution!,
            lessonId: widget.lessonId,
            staff: _staff);
        if (item != null && known.add(doc.id)) valid.add(item);
      }
      setState(() {
        _assets.addAll(valid);
        if (page.docs.isNotEmpty) _cursor = page.docs.last;
        _hasMore = page.docs.length == _pageSize;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل المرفقات: ${describeError(error)}');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    if (_busy || _loading) return;
    setState(() {
      _assets.clear();
      _cursor = null;
      _studentCursor = null;
      _hasMore = true;
    });
    await _loadMore();
  }

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    await _verifiedUser();
    await ensureAcademyAppCheck();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name)
        .call(data);
    return Map<String, dynamic>.from(result.data as Map);
  }

  void _notice(String content) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(content)));
    }
  }

  Future<void> _upload() async {
    if (!_staff || _busy || _institution == null) return;
    try {
      final selection = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: AcademyLessonAssetsCloud.extensions.keys.toList(),
          withData: true);
      if (selection == null || selection.files.isEmpty) return;
      final picked = selection.files.single;
      final bytes = picked.bytes;
      if (picked.size > AcademyLessonAssetsCloud.maxBytes || bytes == null) {
        _notice('الملف أكبر من 8 ميجابايت أو تعذرت قراءة بياناته');
        return;
      }
      final mime = AcademyLessonAssetsCloud.mimeFor(picked.name, bytes);
      if (mime == null) {
        _notice('صيغة الملف أو الامتداد أو الاسم غير مدعوم');
        return;
      }
      setState(() => _busy = true);
      final user = await _verifiedUser();
      final hash = await AcademyLessonAssetsCloud.digest(bytes);
      final assetId = AcademyLessonAssetsCloud.newId();
      final path = AcademyLessonAssetsCloud.storagePath(
          _institution!, widget.lessonId, assetId);
      await _call('academyAssetPrepare', {
        'institutionId': _institution!,
        'lessonId': widget.lessonId,
        'assetId': assetId,
        'filename': picked.name,
        'mimeType': mime,
        'sizeBytes': bytes.length,
        'sha256': hash,
      });
      await FirebaseStorage.instance.ref(path).putData(
          bytes,
          SettableMetadata(contentType: mime, customMetadata: {
            'ownerUid': user.uid,
            'sha256': hash,
          }));
      await _call('academyAssetFinalize', {
        'institutionId': _institution!,
        'assetId': assetId,
      });
      _notice('تم رفع الملف وإرساله للمراجعة المستقلة. لا يراه الطلاب بعد.');
      await _refreshAfterBusy();
    } catch (error) {
      _notice(
          'لم يُنشر المرفق: ${describeError(error)}. تحقق من القائمة؛ قد يبقى الحجز بانتظار إعادة التحقق.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshAfterBusy() async {
    // The enclosing operation holds _busy; pagination itself does not.
    if (!mounted) return;
    setState(() {
      _assets.clear();
      _cursor = null;
      _studentCursor = null;
      _hasMore = true;
    });
    await _loadMore();
  }

  Future<void> _finalize(Map<String, dynamic> item) async {
    if (!_staff ||
        _busy ||
        item['ownerUid'] != _uid ||
        item['status'] != 'reserved') {
      return;
    }
    setState(() => _busy = true);
    try {
      await _call('academyAssetFinalize', {
        'institutionId': _institution!,
        'assetId': item['assetId'],
      });
      _notice('أصبح المرفق قيد المراجعة');
      await _refreshAfterBusy();
    } catch (error) {
      _notice(
          'تعذرت إعادة التحقق؛ قد يلزم اختيار ملف جديد: ${describeError(error)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(Map<String, dynamic> item, String action) async {
    if (_role != 'admin' || _busy || item['ownerUid'] == _uid) return;
    String reason = '';
    if (action != 'approve') {
      final controller = TextEditingController();
      try {
        final result = await showSettledDialog<String>(
            context: context,
            builder: (context) => DiscardChangesGuard(
                controllers: [controller],
                child: AlertDialog(
                    title: Text(action == 'reject'
                        ? 'سبب رفض المرفق'
                        : 'سبب سحب المرفق'),
                    content: TextField(
                        controller: controller,
                        maxLength: 300,
                        maxLines: 3,
                        decoration: const InputDecoration(
                            hintText: 'اكتب سببًا واضحًا لا يقل عن 10 أحرف')),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, controller.text),
                          child: const Text('تأكيد')),
                    ])));
        if (result == null) return;
        reason = result.trim();
        if (reason.length < 10) {
          _notice('سبب القرار يجب أن يكون 10 أحرف على الأقل');
          return;
        }
      } finally {
        controller.dispose();
      }
    }
    setState(() => _busy = true);
    try {
      await _call('academyAssetReview', {
        'institutionId': _institution!,
        'assetId': item['assetId'],
        'action': action,
        'expectedRevision': item['revision'],
        'reason': reason,
      });
      _notice(action == 'approve'
          ? 'اعتمد المرفق للنشر'
          : action == 'reject'
              ? 'رُفض المرفق'
              : 'سُحب نشر المرفق');
      await _refreshAfterBusy();
    } catch (error) {
      _notice('تعذر اعتماد القرار: ${describeError(error)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download(Map<String, dynamic> item) async {
    if (_busy || item['status'] != 'published') return;
    setState(() => _busy = true);
    try {
      await _verifiedUser();
      final path = AcademyLessonAssetsCloud.storagePath(
          _institution!, widget.lessonId, item['assetId'] as String);
      Uint8List? bytes;
      if (_staff) {
        bytes = await FirebaseStorage.instance
            .ref(path)
            .getData(AcademyLessonAssetsCloud.maxBytes);
      } else {
        final release = await _call('academyStudentUnitAssets', {
          'action': 'download',
          'institutionId': _institution,
          'lessonId': widget.lessonId,
          'assetId': item['assetId'],
          'cohortId': _cohortId,
        });
        final raw = release['url'];
        if (raw is! String || !raw.startsWith('https://')) {
          throw StateError('فشل الحصول على رابط مؤقت مصرح به');
        }
        final response = await http.get(Uri.parse(raw));
        if (response.statusCode != 200 ||
            response.bodyBytes.length > AcademyLessonAssetsCloud.maxBytes) {
          throw StateError('تعذر استلام الملف ضمن المدة المحددة');
        }
        bytes = response.bodyBytes;
      }
      if (bytes == null ||
          bytes.length != item['sizeBytes'] ||
          AcademyLessonAssetsCloud.detect(bytes) != item['mimeType'] ||
          await AcademyLessonAssetsCloud.digest(bytes) != item['sha256']) {
        throw StateError('فشل تحقق سلامة الملف المُحمّل');
      }
      final filename = item['filename'] as String;
      final extension = filename.split('.').last.toLowerCase();
      final destination = await FilePicker.platform.saveFile(
          dialogTitle: 'تنزيل مرفق الدرس',
          fileName: filename,
          type: FileType.custom,
          allowedExtensions: [extension],
          bytes: bytes);
      if (destination != null) _notice('حُفظ الملف بعد التحقق من سلامته');
    } catch (error) {
      _notice('تعذر التنزيل المصرح به: ${describeError(error)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
        appBar:
            AcademyAppBar(title: const Text('مكتبة مرفقات الدرس'), actions: [
          IconButton(
              tooltip: 'تحديث القائمة',
              onPressed: _busy || _loading ? null : _refresh,
              icon: const Icon(Icons.refresh_outlined)),
        ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(widget.lessonTitle,
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
              'مرفقات المؤسسة مستقلة عن الملفات المحلية؛ لا تظهر للطالب إلا بعد اعتمادها مستقلًا وبقاء الدرس منشورًا. التنزيل لا يثبت مشاهدة أو حضورًا أو إكمالًا.'),
          if (_staff) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
                onPressed: _busy || _institution == null ? null : _upload,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text(
                    'رفع ملف ومراجعته (PDF، صورة، MP3، MP4 • 8 MB)')),
            const Text(
                'يراجع المسؤول الإداري ملف معلم آخر. قد تبقى الحجوزات التي فشل رفعها؛ افتح العنصر لإعادة التحقق إن اكتمل الرفع.'),
          ],
          if (_institution == null && _error == null)
            const LinearProgressIndicator(),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(_error!)),
          if (_busy || _loading) const LinearProgressIndicator(),
          for (final item in _assets)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item['filename'] as String,
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(
                              '${item['mimeType']} • ${((item['sizeBytes'] as int) / 1024).toStringAsFixed(1)} KB'
                              '${_staff ? ' • ${item['status']} • المراجعة ${item['revision']}' : ''}'),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            if (item['status'] == 'published')
                              TextButton.icon(
                                  onPressed:
                                      _busy ? null : () => _download(item),
                                  icon: const Icon(Icons.download_outlined),
                                  label: const Text('تنزيل آمن')),
                            if (item['status'] == 'reserved' &&
                                item['ownerUid'] == _uid)
                              TextButton.icon(
                                  onPressed:
                                      _busy ? null : () => _finalize(item),
                                  icon: const Icon(Icons.verified_outlined),
                                  label: const Text('إعادة التحقق من الرفع')),
                            if (_role == 'admin' &&
                                item['ownerUid'] != _uid) ...[
                              if (item['status'] == 'submitted') ...[
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _review(item, 'approve'),
                                    child: const Text('اعتماد')),
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _review(item, 'reject'),
                                    child: const Text('رفض')),
                              ],
                              if (item['status'] == 'published')
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _review(item, 'revoke'),
                                    child: const Text('سحب النشر')),
                            ],
                          ]),
                        ]))),
          if (_assets.isEmpty && _institution != null && !_loading)
            const Padding(
                padding: EdgeInsets.all(14),
                child: Text('لا توجد مرفقات في الصفحة الحالية.')),
          if (_hasMore && _institution != null)
            OutlinedButton(
                onPressed: _busy || _loading ? null : _loadMore,
                child: const Text('تحميل المزيد من المرفقات')),
        ]),
      );
}
