import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/academy_csv_import.dart';
import '../../core/academy/academy_xlsx_reader.dart';
import '../../core/academy/curriculum_import_governance.dart';
import '../../core/academy/curriculum_import_cloud_bridge.dart';
import '../../core/academy/curriculum_document_review.dart';
import '../../core/academy/curriculum_workspace_sync.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// V6.58 — human-reviewed documents, backup-first migration and job queue.
/// Specialized curriculum items are forwarded to their independent workflows.
class CurriculumImportCenterScreen extends StatefulWidget {
  const CurriculumImportCenterScreen(
      {super.key, required this.local, required this.store});
  final AcademyImport local;
  final LocalStore store;
  @override
  State<CurriculumImportCenterScreen> createState() =>
      _CurriculumImportCenterState();
}

class _CurriculumImportCenterState extends State<CurriculumImportCenterScreen> {
  String? _institution, _uid, _role, _error, _source;
  bool _busy = false,
      _ackExcluded = false,
      _backupSaved = false,
      _confirmedDoc = false,
      _ocrConsent = false;
  String? _sourceHash,
      _imageName,
      _ocrBatchId,
      _ocrBatchSourceHash,
      _ocrBatchSourceName,
      _ocrBatchStatus;
  Timer? _ocrPolling;
  Uint8List? _pendingImage;
  CurriculumDocumentReview? _document;
  Map<String, dynamic>? _longJob;
  List<dynamic> _jobErrors = [];
  int _page = 0, _errorCursor = 1, _nextErrorCursor = 1;
  List<Map<String, dynamic>> _records = [];
  List<String> _excluded = [], _issues = [];
  Map<String, dynamic>? _job, _serverPreview;
  final _batch = TextEditingController(),
      _owner = TextEditingController(),
      _reason =
          TextEditingController(text: 'مراجعة علمية مستقلة لمحتوى المنهج'),
      _docCourse = TextEditingController(),
      _imageTranscript = TextEditingController(),
      _jobId = TextEditingController(),
      _jobOwner = TextEditingController();
  @override
  void initState() {
    super.initState();
    _identify();
  }

  @override
  void dispose() {
    _batch.dispose();
    _owner.dispose();
    _reason.dispose();
    _docCourse.dispose();
    _imageTranscript.dispose();
    _ocrPolling?.cancel();
    _jobId.dispose();
    _jobOwner.dispose();
    super.dispose();
  }

  Future<void> _identify() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('حساب مؤسسي موثق مطلوب');
      }
      final token = await user.getIdTokenResult();
      final inst = token.claims?['institutionId'];
      final role = token.claims?['role'];
      if (inst is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(inst) ||
          !const {'teacher', 'admin'}.contains(role)) {
        throw StateError('حساب موظف أكاديمي مخول مطلوب');
      }
      if (!mounted) return;
      setState(() {
        _institution = inst;
        _uid = user.uid;
        _role = role.toString();
        _owner.text = user.uid;
        _jobOwner.text = user.uid;
      });
      final raw = widget.store.read(_pendingOcrKey(inst, user.uid));
      if (raw != null) {
        final saved = jsonDecode(raw);
        if (saved is Map &&
            saved['jobId'] is String &&
            saved['sha256'] is String &&
            saved['fileName'] is String) {
          if (mounted) {
            setState(() {
              _ocrBatchId = saved['jobId'].toString();
              _ocrBatchSourceHash = saved['sha256'].toString();
              _ocrBatchSourceName = saved['fileName'].toString();
              _ocrBatchStatus =
                  'تم استرجاع مهمة OCR غير المكتملة: $_ocrBatchId';
            });
          }
          _startPolling();
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> args = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        user.uid != _uid ||
        !user.emailVerified ||
        _institution == null) {
      throw StateError('الحساب تغير؛ افتح الصفحة مجددًا');
    }
    await ensureAcademyAppCheck();
    final response = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCurriculumImport')
        .call({
      'action': action,
      'institutionId': _institution,
      'batchId': _batch.text.trim(),
      'ownerUid': _owner.text.trim(),
      ...args
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  String _newBatch() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';
    final random = Random.secure();
    return 'ci_${List.generate(22, (_) => chars[random.nextInt(chars.length)]).join()}';
  }

  void _prepare(AcademyImport input, String source, {String? sourceHash}) {
    final secure = CurriculumImportGovernance.quarantine(input);
    final plan = CurriculumImportCloudBridge.prepare(secure,
        context: widget.local.nodes);
    if (!mounted) return;
    setState(() {
      _source = source;
      _sourceHash = sourceHash;
      _backupSaved = false;
      _records = plan.records;
      _excluded = plan.excluded;
      _issues = plan.issues;
      _ackExcluded = false;
      _page = 0;
      _job = null;
      _serverPreview = null;
    });
  }

  Future<void> _selectFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: [
            'json',
            'csv',
            'xlsx',
            'pdf',
            'docx',
            'jpg',
            'jpeg',
            'png',
            'webp'
          ],
          withData: true);
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single, bytes = file.bytes;
      if (bytes == null) throw const FormatException('تعذر قراءة الملف');
      final name = file.name.toLowerCase();
      final isMedia = RegExp(r'\.(pdf|jpg|jpeg|png|webp)$').hasMatch(name);
      if (bytes.length > (isMedia ? 48 : 8) * 1024 * 1024) {
        throw const FormatException('حجم الملف يتجاوز الحد المسموح');
      }
      if (RegExp(r'\.(pdf|docx|jpg|jpeg|png|webp)$').hasMatch(name)) {
        if (RegExp(r'\.(jpg|jpeg|png|webp)$').hasMatch(name)) {
          if (mounted) {
            setState(() {
              _pendingImage = bytes;
              _imageName = file.name;
              _ocrConsent = false;
              _document = null;
            });
          }
        } else {
          if (name.endsWith('.pdf') && bytes.length > 8 * 1024 * 1024) {
            if (mounted) {
              setState(() {
                _pendingImage = bytes;
                _imageName = file.name;
                _ocrConsent = false;
                _document = null;
              });
            }
            return;
          }
          try {
            final extracted =
                await CurriculumDocumentExtractor.extract(bytes, file.name);
            if (mounted) {
              setState(() {
                _document = extracted;
                _pendingImage = null;
                _confirmedDoc = false;
              });
            }
          } on FormatException catch (e) {
            if (name.endsWith('.pdf') && e.message.contains('OCR')) {
              if (mounted) {
                setState(() {
                  _pendingImage = bytes;
                  _imageName = file.name;
                  _ocrConsent = false;
                  _document = null;
                });
              }
            } else {
              rethrow;
            }
          }
        }
        return;
      }
      final AcademyImport bundle;
      if (name.endsWith('.json')) {
        bundle = AcademyCurriculum.readBundle(
            utf8.decode(bytes, allowMalformed: false));
      } else {
        final List<List<String>> rows;
        if (name.endsWith('.xlsx')) {
          final choices = AcademyXlsxReader.sheetNumbers(bytes);
          if (choices.isEmpty) {
            throw const FormatException('لا توجد أوراق في ملف Excel');
          }
          var selected = choices.first;
          if (choices.length > 1) {
            if (!mounted) return;
            final chosen = await showDialog<int>(
                context: context,
                builder: (dialog) => SimpleDialog(
                        title: const Text('اختر ورقة المنهج من Excel'),
                        children: [
                          for (final id in choices)
                            SimpleDialogOption(
                                onPressed: () => Navigator.pop(dialog, id),
                                child: Text('ورقة $id'))
                        ]));
            if (chosen == null) return;
            selected = chosen;
          }
          rows = AcademyXlsxReader.readSheet(bytes, selected);
        } else {
          rows = AcademyCsvImport.parseCsv(
              utf8.decode(bytes, allowMalformed: false));
        }
        final mapping =
            AcademyCsvImport.defaultMapping(AcademyCsvImport.headersOf(rows));
        if (AcademyCsvImport.mappingIssues(mapping).isNotEmpty) {
          throw const FormatException(
              'أعمدة الملف غير مطابقة. اربط الأعمدة في الاستيراد المحلي أولاً');
        }
        final parsed = AcademyCsvImport.fromRows(rows, mapping: mapping);
        if (parsed.warnings.isNotEmpty) {
          throw FormatException(
              'يوجد ${parsed.warnings.length} صفوف/أعمدة بحاجة لتصحيح: ${parsed.warnings.first}');
        }
        bundle = AcademyImport(nodes: parsed.nodes, links: const []);
      }
      _prepare(bundle, file.name, sourceHash: sha256.convert(bytes).toString());
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'فشل تحليل الملف دون تغيير البيانات: ${describeError(e)}');
      }
    }
  }

  Future<void> _ocrFile() async => _run(() async {
        if (!_ocrConsent) {
          throw StateError('الموافقة الصريحة مطلوبة قبل إرسال الملف');
        }
        final bytes = _pendingImage, name = _imageName;
        if (bytes == null || name == null) {
          throw StateError('حدد صورة أو PDF ممسوحًا');
        }
        if (bytes.length > 5 * 1024 * 1024) {
          throw StateError(
              'حد OCR السحابي 5 ميجابايت؛ قسم الكتاب إلى أجزاء أصغر');
        }
        final lower = name.toLowerCase();
        final mime = lower.endsWith('.pdf')
            ? 'application/pdf'
            : lower.endsWith('.png')
                ? 'image/png'
                : (lower.endsWith('.jpg') || lower.endsWith('.jpeg'))
                    ? 'image/jpeg'
                    : null;
        if (mime == null) {
          throw StateError(
              'للـ OCR استخدم PDF أو PNG أو JPEG. يمكن تفريغ WEBP يدويًا.');
        }
        await ensureAcademyAppCheck();
        final result =
            await FirebaseFunctions.instanceFor(region: 'us-central1')
                .sessionCallable('academyCurriculumOcr')
                .call({
          'institutionId': _institution,
          'consent': true,
          'fileName': name,
          'mimeType': mime,
          'base64': base64Encode(bytes),
        });
        final parsed = Map<String, dynamic>.from(result.data as Map);
        if (parsed['requiresHumanReview'] != true ||
            parsed['sourceSha256'] != sha256.convert(bytes).toString()) {
          throw StateError('تعذر التحقق من مصدر الاستجابة؛ لا تحفظ أي نتيجة');
        }
        final text = (parsed['text'] ?? '').toString();
        final reviewed = CurriculumDocumentExtractor.fromText(
            text, name, parsed['sourceSha256'].toString());
        final finalReview = CurriculumDocumentReview(
            name: reviewed.name,
            sha256Hex: reviewed.sha256Hex,
            candidates: reviewed.candidates,
            preview: reviewed.preview,
            requiresHumanReview: true,
            warnings: [
              ...reviewed.warnings,
              'نص OCR غير معتمد؛ الصفحات: ${parsed['pages']}، الثقة التقديرية: ${parsed['confidence'] ?? 'غير متاحة'}. يلزم مطابقته بصريًا بالأصل.',
              if (parsed['truncated'] == true)
                'نتيجة طويلة قُطعت؛ قسم الوثيقة إلى ملفات أصغر',
            ]);
        if (mounted) {
          setState(() {
            _document = finalReview;
            _pendingImage = null;
            _ocrConsent = false;
            _confirmedDoc = false;
          });
        }
      });

  /// PDF >5 MiB: immutable private Storage upload, then Document AI batch job.
  /// The text remains an unapproved candidate requiring visual comparison.
  static String _pendingOcrKey(String inst, String uid) =>
      'academy_ocr_batch_pending_v660_${inst}_$uid';
  void _startPolling() {
    _ocrPolling?.cancel();
    _ocrPolling = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted &&
          !_busy &&
          _ocrBatchId != null &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        unawaited(_pollLargeOcr());
      }
    });
  }

  Future<Map<String, dynamic>> _batchCall(
      String action, Map<String, dynamic> input) async {
    await ensureAcademyAppCheck();
    final res = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCurriculumOcrBatch')
        .call({'institutionId': _institution, 'action': action, ...input});
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> _startLargeOcr() async => _run(() async {
        if (!_ocrConsent) {
          throw StateError(
              'يلزم موافقتك الصريحة قبل إرسال الوثيقة إلى المعالج');
        }
        if (_ocrBatchId != null) {
          throw StateError(
              'لديك مهمة OCR سابقة؛ أكمل مراجعتها أو احذف مخرجاتها أولًا');
        }
        final bytes = _pendingImage, name = _imageName;
        if (bytes == null ||
            name == null ||
            !name.toLowerCase().endsWith('.pdf') ||
            bytes.length <= 5 * 1024 * 1024 ||
            bytes.length > 48 * 1024 * 1024) {
          throw StateError('يتطلب المسار المجزأ PDF بين 5 و48 ميجابايت');
        }
        final uid = _uid, inst = _institution;
        if (uid == null || inst == null) {
          throw StateError('حساب موظف موثق مطلوب');
        }
        final hash = sha256.convert(bytes).toString();
        final res = await CurriculumWorkspaceSync.callStorage(
            'start',
            {
              'kind': 'asset',
              'mimeType': 'application/pdf',
              'sizeBytes': bytes.length,
              'sha256': hash,
              'fileName': name
            },
            expectedUid: uid,
            expectedInstitution: inst);
        final path = res['storagePath'], id = res['transferId'];
        if (path is! String ||
            id is! String ||
            !path.startsWith('academy_curriculum_sync/$inst/$uid/assets/')) {
          throw StateError('حجز تخزين غير صالح');
        }
        await FirebaseStorage.instance.ref(path).putData(
            bytes,
            SettableMetadata(
                contentType: 'application/pdf',
                customMetadata: {'ownerUid': uid, 'sha256': hash}));
        await CurriculumWorkspaceSync.callStorage('finish', {'transferId': id},
            expectedUid: uid, expectedInstitution: inst);
        final job = await _batchCall('start', {'assetId': id, 'consent': true});
        if (job['jobId'] is! String) throw StateError('تعذر إنشاء مهمة OCR');
        await widget.store.write(
            _pendingOcrKey(inst, uid),
            jsonEncode(
                {'jobId': job['jobId'], 'sha256': hash, 'fileName': name}));
        if (mounted) {
          setState(() {
            _ocrBatchId = job['jobId'] as String;
            _ocrBatchSourceHash = hash;
            _ocrBatchSourceName = name;
            _ocrBatchStatus = 'معالجة الكتاب في الخلفية — ${job['jobId']}';
            _pendingImage = null;
            _ocrConsent = false;
          });
        }
        _startPolling();
      });
  Future<void> _pollLargeOcr() async => _run(() async {
        final id = _ocrBatchId;
        if (id == null) throw StateError('لا توجد مهمة OCR نشطة');
        final response = await _batchCall('poll', {'jobId': id});
        final state = response['status']?.toString() ?? 'unknown';
        if (state == 'complete') {
          if (response['sourceSha256'] != _ocrBatchSourceHash ||
              response['requiresHumanReview'] != true) {
            throw StateError('مصدر OCR غير مطابق');
          }
          final text = (response['text'] ?? '').toString();
          final sourceName = _ocrBatchSourceName ?? 'كتاب مصور';
          final draft = CurriculumDocumentExtractor.fromText(
              text, sourceName, _ocrBatchSourceHash!);
          final reviewed = CurriculumDocumentReview(
              name: draft.name,
              sha256Hex: draft.sha256Hex,
              candidates: draft.candidates,
              preview: draft.preview,
              requiresHumanReview: true,
              warnings: [
                ...draft.warnings,
                'نتيجة OCR للكتاب المصور غير معتمدة؛ تحقق بصريًا من جميع الصفحات والعناوين.',
                if (response['truncated'] == true)
                  'تم قص النص الطويل؛ قسّم الكتاب إلى أجزاء مستقلة'
              ]);
          _ocrPolling?.cancel();
          if (mounted) {
            setState(() {
              _document = reviewed;
              _ocrBatchStatus =
                  'اكتمل OCR؛ راجع النص، ثم احذف مخرجات المعالجة السحابية';
              _confirmedDoc = false;
            });
          }
        } else if (state == 'failed' || state == 'purged') {
          _ocrPolling?.cancel();
          if (mounted) {
            setState(() => _ocrBatchStatus =
                'تعذرت المعالجة: ${response['failureCode'] ?? state}');
          }
        } else if (mounted) {
          setState(() => _ocrBatchStatus = 'حالة OCR: $state — المهمة $id');
        }
      });
  Future<void> _stopLargeOcr() async => _run(() async {
        final id = _ocrBatchId;
        if (id == null) return;
        await _batchCall('purge', {'jobId': id});
        _ocrPolling?.cancel();
        if (_institution != null && _uid != null) {
          await widget.store.remove(_pendingOcrKey(_institution!, _uid!));
        }
        if (mounted) {
          setState(() {
            _ocrBatchId = null;
            _ocrBatchStatus = 'حُذفت مخرجات مهمة OCR السحابية';
          });
        }
      });
  Future<void> _extractImageTranscript() async {
    try {
      if (_pendingImage == null || _imageName == null) {
        throw StateError('اختر صورة أولاً');
      }
      final extracted = await CurriculumDocumentExtractor.extract(
          _pendingImage!, _imageName!,
          imageTranscript: _imageTranscript.text);
      if (mounted) {
        setState(() {
          _document = extracted;
          _confirmedDoc = false;
          _pendingImage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'فشل تجهيز الصورة: ${describeError(e)}');
      }
    }
  }

  void _acceptDocument() {
    try {
      final reviewed = _document;
      if (reviewed == null) throw StateError('لا توجد وثيقة للمراجعة');
      final records = CurriculumDocumentExtractor.reviewedRecords(
          reviewed, _docCourse.text.trim(),
          confirmed: _confirmedDoc);
      setState(() {
        _records = records;
        _source = 'وثيقة مراجعة: ${reviewed.name}';
        _sourceHash = reviewed.sha256Hex;
        _excluded = [];
        _issues = [];
        _page = 0;
        _backupSaved = false;
        _serverPreview = null;
        _longJob = null;
      });
    } catch (e) {
      setState(
          () => _error = 'يلزم استكمال المراجعة البشرية: ${describeError(e)}');
    }
  }

  Future<void> _saveLocalBackup() async => _run(() async {
        final content = AcademyCurriculum.exportBundle(
            widget.local.nodes, widget.local.links);
        final data = Uint8List.fromList(utf8.encode(content));
        final path = await FilePicker.platform.saveFile(
            dialogTitle: 'نسخة احتياطية كاملة قبل الترحيل',
            fileName:
                'academy_curriculum_backup_v658_${DateTime.now().toUtc().millisecondsSinceEpoch}.json',
            type: FileType.custom,
            allowedExtensions: ['json'],
            bytes: data);
        if (path == null) {
          throw StateError('لم يتم تأكيد حفظ النسخة الاحتياطية');
        }
        if (mounted) setState(() => _backupSaved = true);
      });
  Map<String, dynamic> _jobParams() =>
      {'jobId': _jobId.text.trim(), 'ownerUid': _jobOwner.text.trim()};
  Future<void> _startLongJob() async => _run(() async {
        if (_records.isEmpty || _issues.isNotEmpty) {
          throw StateError('فحص السجلات مطلوب');
        }
        if (_source == 'المنهج المحلي الحالي' && !_backupSaved) {
          throw StateError('احفظ نسخة كاملة من المناهج المحلية أولاً');
        }
        if (_excluded.isNotEmpty && !_ackExcluded) {
          throw StateError('راجع الروابط والعناصر التي تتطلب قرارات منفصلة');
        }
        final pages = (_records.length + 11) ~/ 12;
        if (pages > 200) {
          throw StateError(
              'الحد 2400 عنصر لكل مهمة؛ قسم المنهج إلى مهام مستقلة');
        }
        _jobId.text = _newBatch();
        _jobOwner.text = _uid!;
        final res = await _call('jobStart', {
          ..._jobParams(),
          'expectedPages': pages,
          'sourceLabel': _source ?? 'استيراد مناهج',
          if (_sourceHash != null) 'sourceDigest': _sourceHash
        });
        if (mounted) {
          setState(
              () => _longJob = Map<String, dynamic>.from(res['job'] as Map));
        }
      });
  Future<void> _jobAction(String action) async => _run(() async {
        if (_jobId.text.trim().isEmpty) throw StateError('أدخل معرف المهمة');
        final extra = <String, dynamic>{..._jobParams()};
        if (action != 'jobStatus' && action != 'jobErrors') {
          extra['expectedRevision'] = _longJob?['revision'];
        }
        if (action == 'jobAppend') {
          final page = (_longJob?['pageCount'] as int?) ?? 0;
          extra['records'] = _records.skip(page * 12).take(12).toList();
          if ((extra['records'] as List).isEmpty) {
            throw StateError('لا توجد صفحة لاحقة');
          }
        }
        if (action == 'jobApprove' || action == 'jobReject') {
          extra['reason'] = _reason.text.trim();
        }
        if (action == 'jobBackground') {
          extra['enabled'] = !(_longJob?['backgroundEnabled'] == true);
        }
        if (action == 'jobErrors') extra['from'] = _errorCursor;
        final res = await _call(action, extra);
        if (mounted) {
          setState(() {
            _longJob = Map<String, dynamic>.from(res['job'] as Map);
            if (action == 'jobErrors') {
              _jobErrors = List<dynamic>.from(res['items'] as List);
              _nextErrorCursor = (res['nextFrom'] as int?) ?? _errorCursor;
            }
          });
        }
      });
  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'رفض الخادم العملية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview() async => _run(() async {
        if (_issues.isNotEmpty) throw StateError('أصلح الأخطاء أولًا');
        if (_records.isEmpty) {
          throw StateError('لا سجلات متوافقة مع الاستيراد المؤسسي');
        }
        if (_batch.text.trim().isEmpty) _batch.text = _newBatch();
        _owner.text = _uid!;
        final records = _records.skip(_page * 12).take(12).toList();
        final value = await _call('preview', {'records': records});
        if (mounted) {
          setState(() => _serverPreview =
              Map<String, dynamic>.from(value['preview'] as Map));
        }
      });
  Future<void> _stage() async => _run(() async {
        if (_issues.isNotEmpty) {
          throw StateError('أصلح العناصر غير الصالحة قبل الاستيراد');
        }
        if (_records.isEmpty) {
          throw StateError('لا عناصر قابلة للاستيراد السحابي');
        }
        if (_excluded.isNotEmpty && !_ackExcluded) {
          throw StateError('راجع الأنواع المستثناة ووافق على استبعادها');
        }
        final start = _page * 12,
            subset = _records.skip(start).take(12).toList();
        if (_serverPreview == null) {
          throw StateError('نفّذ المعاينة الخادمية قبل الحفظ');
        }
        if ((_serverPreview!['conflicts'] as List? ?? const []).isNotEmpty) {
          throw StateError(
              'هناك عناصر موجودة بالفعل على الخادم؛ لا يسمح باستبدالها');
        }
        if (subset.isEmpty) throw StateError('صفحة خالية');
        _batch.text = _newBatch();
        _owner.text = _uid!;
        final result = await _call('start',
            {'records': subset, 'sourceLabel': _source ?? 'ملف مناهج'});
        if (mounted) {
          setState(
              () => _job = Map<String, dynamic>.from(result['batch'] as Map));
        }
      });
  Future<void> _action(String action) async => _run(() async {
        if (_batch.text.trim().isEmpty) throw StateError('أدخل معرف الدفعة');
        final extra = <String, dynamic>{};
        if (action != 'status') extra['expectedRevision'] = _job?['revision'];
        if (action == 'approve' || action == 'reject') {
          extra['reason'] = _reason.text.trim();
        }
        final result = await _call(action, extra);
        if (mounted) {
          setState(
              () => _job = Map<String, dynamic>.from(result['batch'] as Map));
        }
      });
  Future<void> _saveJobErrorsCsv() async => _run(() async {
        final res = await _call('jobErrors',
            {..._jobParams(), 'from': _errorCursor, 'format': 'csv'});
        final csv = (res['csv'] ?? '').toString();
        if (csv.isEmpty) throw StateError('لا توجد أخطاء في الصفحة المختارة');
        final path = await FilePicker.platform.saveFile(
            dialogTitle: 'حفظ سجل أخطاء الاستيراد',
            fileName:
                'curriculum_import_errors_${_jobId.text}_$_errorCursor.csv',
            type: FileType.custom,
            allowedExtensions: ['csv'],
            bytes: Uint8List.fromList(utf8.encode(csv)));
        if (path == null) throw StateError('لم يتم تأكيد الحفظ');
      });
  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final current = _job, status = current?['status']?.toString() ?? '';
    final count = (_records.length + 11) ~/ 12;
    return Scaffold(
        appBar:
            AcademyAppBar(title: const Text('مركز استيراد المناهج المؤسسي')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      'مسار مستقل عن استيراد الجهاز المحلي. المراحل: تجهيز ← مراجعة مستقلة ← إنشاء مسودة خادمية لكل عنصر. '
                      'لا نشر تلقائيًا ولا استبدال ولا اعتماد للدرجات. لا يُنشأ ابن إلا بعد نشر أبيه عبر سير المراجعة المؤسسي.'))),
          if (_institution == null) const LinearProgressIndicator(),
          if (_error != null)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)))),
          const SizedBox(height: 12),
          HorizonFlow(spacing: 10, runSpacing: 8, children: [
            OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _prepare(widget.local, 'المنهج المحلي الحالي'),
                icon: const Icon(Icons.folder_copy_outlined),
                label: const Text('فحص المنهج المحلي')),
            FilledButton.icon(
                onPressed: _busy ? null : _selectFile,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('ملف JSON / CSV / XLSX / PDF / DOCX / صورة')),
          ]),
          if (_pendingImage != null) ...[
            const SizedBox(height: 12),
            Text('الملف المرشح للتعرف الضوئي: ${_imageName ?? 'غير معروف'}'),
            const Text(
                'يمكن استخراج النص فعليًا باستخدام Google Cloud Document AI عند تهيئة الخدمة. '
                'ستُرسل صورة الوثيقة أو PDF إلى معالج المؤسسة السحابي بتكلفة تشغيل محتملة. '
                'لا يُنشأ منهج أو درس منشور دون المراجعة البشرية.'),
            CheckboxListTile(
                value: _ocrConsent,
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _ocrConsent = v == true),
                title: const Text(
                    'أوافق على إرسال الملف إلى خدمة OCR السحابية لمعالجته ضمن مشروع المؤسسة')),
            FilledButton.icon(
                onPressed: _busy || !_ocrConsent || _institution == null
                    ? null
                    : (_pendingImage!.length > 5 * 1024 * 1024
                        ? _startLargeOcr
                        : _ocrFile),
                icon: const Icon(Icons.document_scanner_outlined),
                label: Text(_pendingImage!.length > 5 * 1024 * 1024
                    ? 'رفع PDF وتفعيل OCR غير المتزامن (حتى 48 MB)'
                    : 'استخراج النص OCR مباشرة')),
            if (!(_imageName ?? '').toLowerCase().endsWith('.pdf')) ...[
              const Text(
                  'بديل في حال تعذر الخدمة: تفريغ النص يدويًا بعد التحقق من الأصل'),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.long)
                  ],
                  controller: _imageTranscript,
                  minLines: 3,
                  maxLines: 8,
                  decoration:
                      const InputDecoration(labelText: 'النص المستخرج يدويًا')),
              OutlinedButton(
                  onPressed: _busy ? null : _extractImageTranscript,
                  child: const Text('تحضير النص يدويًا للمراجعة البشرية')),
            ],
          ],
          if (_ocrBatchStatus != null) ...[
            const Divider(),
            SelectableText(_ocrBatchStatus!),
            if (_ocrBatchId != null)
              HorizonFlow(spacing: 8, children: [
                FilledButton.icon(
                    onPressed: _busy ? null : _pollLargeOcr,
                    icon: const Icon(Icons.refresh),
                    label: const Text('التحقق من اكتمال OCR')),
                OutlinedButton.icon(
                    onPressed: _busy ? null : _stopLargeOcr,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('حذف مخرجات المهمة')),
              ]),
          ],
          if (_document != null) ...[
            const Divider(),
            Text('معاينة وثيقة: ${_document!.name}',
                style: Theme.of(context).textTheme.titleLarge),
            SelectableText('SHA-256: ${_document!.sha256Hex}'),
            for (final warning in _document!.warnings) Text(warning),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _docCourse,
                decoration: const InputDecoration(
                    labelText:
                        'معرف الدورة المنشورة المعتمدة على الخادم courseId')),
            for (var i = 0; i < _document!.candidates.length; i++)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(children: [
                        CheckboxListTile(
                            value: _document!.candidates[i].selected,
                            onChanged: (v) => setState(() =>
                                _document!.candidates[i].selected = v == true),
                            title: Text(
                                '${_document!.candidates[i].kind == 'unit' ? 'وحدة' : 'درس'} • السطر ${_document!.candidates[i].sourceLine}')),
                        TextFormField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            key: ValueKey('title_$i'),
                            initialValue: _document!.candidates[i].title,
                            onChanged: (v) =>
                                _document!.candidates[i].title = v,
                            decoration: const InputDecoration(
                                labelText: 'العنوان بعد التحقق')),
                        TextFormField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.short)
                            ],
                            key: ValueKey('outcome_$i'),
                            initialValue: _document!.candidates[i].outcome,
                            onChanged: (v) =>
                                _document!.candidates[i].outcome = v,
                            decoration: const InputDecoration(
                                labelText:
                                    'مخرجات التعلم المرشحة — مراجعة بشرية')),
                        TextFormField(
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(TextLimits.long)
                            ],
                            key: ValueKey('body_$i'),
                            initialValue: _document!.candidates[i].body,
                            onChanged: (v) => _document!.candidates[i].body = v,
                            minLines: 2,
                            maxLines: 5,
                            decoration: const InputDecoration(
                                labelText: 'النص المرجعي — قابل للتحرير')),
                      ]))),
            CheckboxListTile(
                value: _confirmedDoc,
                onChanged: (v) => setState(() => _confirmedDoc = v == true),
                title: const Text(
                    'راجعت العناوين والنصوص وطابقتها بالمصدر؛ أطلب إنشاء مسودات فقط')),
            FilledButton(
                onPressed: _confirmedDoc ? _acceptDocument : null,
                child: const Text('اعتماد المراجعة وتحضير السجلات المؤسسية')),
          ],
          if (_source != null) ...[
            const SizedBox(height: 12),
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('المصدر: $_source',
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(
                              'قابل للاستيراد السحابي: ${_records.length} • غير مدعوم: ${_excluded.length} • أخطاء: ${_issues.length}'),
                          if (_issues.isNotEmpty)
                            SelectableText(_issues.take(12).join('\n')),
                          if (_excluded.isNotEmpty) ...[
                            const Text(
                                'العناصر المستثناة تحتاج إجراءات مراجعة أخرى. الدروس والوحدات والمهارات والمتطلبات لا تُنشر آليًا.'),
                            SelectableText(_excluded.take(12).join('، ')),
                            CheckboxListTile(
                                value: _ackExcluded,
                                onChanged: (v) =>
                                    setState(() => _ackExcluded = v == true),
                                title: const Text(
                                    'أفهم أن العناصر المستثناة لن تُنشأ في هذه الدفعة')),
                          ],
                          if (count > 1)
                            AcademyDropdownFormField<int>(
                                isExpanded: true,
                                initialValue: _page,
                                decoration: const InputDecoration(
                                    labelText:
                                        'رقم الدفعة — 12 عنصرًا كحد أقصى'),
                                items: [
                                  for (var i = 0; i < count; i++)
                                    DropdownMenuItem(
                                        value: i,
                                        child:
                                            Text('الدفعة ${i + 1} من $count'))
                                ],
                                onChanged: _busy
                                    ? null
                                    : (v) => setState(() {
                                          _page = v ?? 0;
                                          _serverPreview = null;
                                        })),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                              onPressed: _busy ||
                                      _institution == null ||
                                      _issues.isNotEmpty
                                  ? null
                                  : _preview,
                              icon: const Icon(Icons.fact_check_outlined),
                              label: const Text('معاينة التعارضات على الخادم')),
                          if (_serverPreview != null) ...[
                            Text(
                                'الموجود مسبقًا: ${(_serverPreview!['conflicts'] as List? ?? const []).length} • '
                                'ينتظر نشر مستوى أب: ${(_serverPreview!['awaitingPublishedParent'] as List? ?? const []).length}'),
                            if ((_serverPreview!['conflicts'] as List? ??
                                    const [])
                                .isNotEmpty)
                              SelectableText(
                                  (_serverPreview!['conflicts'] as List)
                                      .join('، ')),
                            const Text(
                                'العناصر التي تنتظر نشر المستوى الأب تبقى معلّقة؛ الاعتماد لا ينشر المستوى الأب.'),
                          ],
                          const SizedBox(height: 8),
                          FilledButton.icon(
                              onPressed: _serverPreview == null ||
                                      _busy ||
                                      _institution == null ||
                                      _issues.isNotEmpty ||
                                      (_excluded.isNotEmpty && !_ackExcluded)
                                  ? null
                                  : _stage,
                              icon: const Icon(Icons.save_outlined),
                              label:
                                  const Text('حفظ الدفعة للمراجعة على الخادم')),
                        ]))),
          ],
          const SizedBox(height: 20),
          Text('الدفعات الكبيرة والترحيل الآمن',
              style: Theme.of(context).textTheme.titleLarge),
          const Text(
              'الترحيل إلى الكتالوج ينشئ مسودات أو طلبات مستقلة؛ لا يمس البيانات المحلية ولا ينشر تلقائيًا.'),
          OutlinedButton.icon(
              onPressed: _busy ? null : _saveLocalBackup,
              icon: const Icon(Icons.save_alt_outlined),
              label: Text(_backupSaved
                  ? 'تم حفظ النسخة الاحتياطية'
                  : 'حفظ نسخة احتياطية JSON محلية كاملة')),
          if (_records.isNotEmpty)
            FilledButton.icon(
                onPressed: _busy ? null : _startLongJob,
                icon: const Icon(Icons.queue_outlined),
                label: Text(
                    'إنشاء مهمة استيراد طويلة (${(_records.length + 11) ~/ 12} صفحة)')),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: _jobId,
              decoration: const InputDecoration(
                  labelText: 'معرف مهمة الاستيراد jobId')),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: _jobOwner,
              decoration: const InputDecoration(
                  labelText: 'الموظف صاحب المهمة ownerUid')),
          OutlinedButton(
              onPressed: _busy || _institution == null
                  ? null
                  : () => _jobAction('jobStatus'),
              child: const Text('استرجاع حالة المهمة من الخادم')),
          if (_longJob != null) ...[
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              'الحالة: ${_longJob!['status']} • مراجعة ${_longJob!['revision']}'),
                          Text(
                              'الصفحات: ${_longJob!['pageCount']}/${_longJob!['expectedPages']} • '
                              'المعالجة: ${_longJob!['processed']}/${_longJob!['total']}'),
                          Text('الأخطاء الموثقة: ${_longJob!['errors']}'),
                          if (_longJob!['lastError'] != null)
                            SelectableText('${_longJob!['lastError']}'),
                        ]))),
            if (_longJob!['status'] == 'collecting') ...[
              OutlinedButton(
                  onPressed: _busy ? null : () => _jobAction('jobAppend'),
                  child: const Text('رفع الصفحة التالية والتحقق منها')),
              if (_longJob!['pageCount'] == _longJob!['expectedPages'])
                FilledButton(
                    onPressed: _busy ? null : () => _jobAction('jobSubmit'),
                    child: const Text('تقديم المهمة الكاملة لاعتماد مستقل')),
            ],
            if (_longJob!['status'] == 'submitted' && _role == 'admin') ...[
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.long)
                  ],
                  controller: _reason,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'سبب المراجعة المستقلة')),
              HorizonFlow(spacing: 8, children: [
                FilledButton(
                    onPressed: _busy ? null : () => _jobAction('jobApprove'),
                    child: const Text('اعتماد المهمة')),
                OutlinedButton(
                    onPressed: _busy ? null : () => _jobAction('jobReject'),
                    child: const Text('رفض المهمة')),
              ]),
            ],
            if (_longJob!['status'] == 'approved' ||
                _longJob!['status'] == 'paused')
              FilledButton(
                  onPressed: _busy ? null : () => _jobAction('jobResume'),
                  child: const Text('بدء / استئناف معالجة المهمة')),
            if (_longJob!['status'] == 'running') ...[
              FilledButton(
                  onPressed: _busy ? null : () => _jobAction('jobAdvance'),
                  child: const Text('معالجة السجل التالي بأمان')),
              OutlinedButton(
                  onPressed: _busy ? null : () => _jobAction('jobBackground'),
                  child: Text(_longJob!['backgroundEnabled'] == true
                      ? 'إيقاف المعالجة المجدولة'
                      : 'تفعيل المعالجة المجدولة')),
              OutlinedButton(
                  onPressed: _busy ? null : () => _jobAction('jobPause'),
                  child: const Text('إيقاف مؤقت')),
            ],
            OutlinedButton(
                onPressed: _busy ? null : () => _jobAction('jobErrors'),
                child: const Text('قراءة سجل الإخفاقات (أول 20)')),
            for (final item in _jobErrors) SelectableText(item.toString()),
            if (_jobErrors.isNotEmpty)
              HorizonFlow(spacing: 8, children: [
                OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () {
                            setState(() => _errorCursor = 1);
                            _jobAction('jobErrors');
                          },
                    child: const Text('بداية سجل الأخطاء')),
                if (_nextErrorCursor <= ((_longJob!['errors'] as int?) ?? 0))
                  OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () {
                              setState(() => _errorCursor = _nextErrorCursor);
                              _jobAction('jobErrors');
                            },
                      child: const Text('الصفحة التالية من الأخطاء')),
                OutlinedButton(
                    onPressed: _busy ? null : _saveJobErrorsCsv,
                    child: const Text('تصدير الصفحة الحالية CSV')),
              ]),
            if (const ['collecting', 'submitted', 'approved', 'paused']
                .contains(_longJob!['status']))
              TextButton(
                  onPressed: _busy ? null : () => _jobAction('jobCancel'),
                  child: const Text('إلغاء المهمة دون حذف ما نُشئ سابقًا')),
          ],
          const SizedBox(height: 20),
          Text('متابعة ومراجعة الدفعات',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: _batch,
              decoration: const InputDecoration(
                  labelText: 'معرّف الدفعة batchId',
                  border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: _owner,
              decoration: const InputDecoration(
                  labelText: 'معرّف الموظف المنشئ ownerUid',
                  border: OutlineInputBorder())),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: _busy || _institution == null
                  ? null
                  : () => _action('status'),
              child: const Text('قراءة الحالة من الخادم')),
          if (current != null) ...[
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              'الحالة: $status — مراجعة ${current['revision']}'),
                          Text(
                              'تم إنشاء ${current['processed']} من ${current['total']} مسودات'),
                          if (current['nextId'] != null)
                            Text('العنصر التالي: ${current['nextId']}'),
                          if (current['reviewedBy'] != null)
                            Text('المراجع: ${current['reviewedBy']}'),
                        ]))),
            if (status == 'staged')
              FilledButton(
                  onPressed: _busy ? null : () => _action('submit'),
                  child: const Text('تقديم الدفعة للمراجعة المستقلة')),
            if (status == 'submitted' && _role == 'admin') ...[
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.long)
                  ],
                  controller: _reason,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'سبب قرار المراجع',
                      border: OutlineInputBorder())),
              HorizonFlow(spacing: 10, children: [
                FilledButton(
                    onPressed: _busy ? null : () => _action('approve'),
                    child: const Text('اعتماد الدفعة')),
                OutlinedButton(
                    onPressed: _busy ? null : () => _action('reject'),
                    child: const Text('رفض الدفعة')),
              ]),
            ],
            if (status == 'approved' || status == 'applying')
              FilledButton.icon(
                  onPressed: _busy ? null : () => _action('advance'),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('إنشاء مسودة العنصر التالي')),
            if (status == 'staged' ||
                status == 'submitted' ||
                status == 'approved')
              TextButton(
                  onPressed: _busy ? null : () => _action('cancel'),
                  child: const Text('إلغاء الدفعة قبل التطبيق')),
          ],
          const SizedBox(height: 12),
          const Text(
              'مهم: العناصر المنشورة مسبقًا لا تُعدَّل. اعتماد الدفعة لا يعني نشر العنصر. '
              'تمر الوحدات والأسابيع والمهارات والمتطلبات عبر محركات اعتمادها المنفصلة. '
              'لا يُعتمد هذا المسار إنتاجيًا إلا بعد اختبار Firebase Emulator وFlutter.'),
        ]));
  }
}
