import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Private performance portfolio. A file alone never increases a mastery score.
class AcademyCompetencyEvidenceScreen extends StatelessWidget {
  const AcademyCompetencyEvidenceScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.competency,
      required this.role,
      this.studentCohortId});

  final String institutionId, courseId, role;
  final Map<String, dynamic> competency;
  final String? studentCohortId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'محفظة أدلة المهارات والكفاءات',
      builder: (_) => _AcademyCompetencyEvidenceScreenBody(
          institutionId: institutionId,
          courseId: courseId,
          role: role,
          competency: competency,
          studentCohortId: studentCohortId));
}

class _AcademyCompetencyEvidenceScreenBody extends StatefulWidget {
  const _AcademyCompetencyEvidenceScreenBody(
      {required this.institutionId,
      required this.courseId,
      required this.role,
      required this.competency,
      required this.studentCohortId});

  final String institutionId, courseId, role;
  final Map<String, dynamic> competency;
  final String? studentCohortId;

  @override
  State<_AcademyCompetencyEvidenceScreenBody> createState() => _EvidenceState();
}

class _EvidenceState extends State<_AcademyCompetencyEvidenceScreenBody> {
  final _description = TextEditingController();
  String? _cohortId, _cohortName, _cursor, _error;
  String? _criterionId;
  bool _busy = false, _more = false;
  UploadTask? _uploadTask;
  double? _progress;
  Map<String, dynamic>? _quota;
  final _items = <Map<String, dynamic>>[];
  late final String _ownerUid;
  bool get _student => widget.role == 'student';
  String get _skillId => '${widget.competency['id']}';
  @override
  void initState() {
    super.initState();
    _ownerUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _cohortId = widget.studentCohortId;
    final rubric = (widget.competency['rubric'] as List? ?? const []);
    if (rubric.isNotEmpty) _criterionId = '${(rubric.first as Map)['id']}';
    if (_cohortId != null) {
      _refresh();
    }
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _rows(dynamic data) => (data as List? ?? const [])
      .whereType<Map>()
      .map((x) => Map<String, dynamic>.from(x))
      .toList();
  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> extra = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != _ownerUid || !user.emailVerified) {
      throw StateError('انتهت صلاحية الحساب؛ أعد فتح الصفحة');
    }
    final token = await user.getIdTokenResult();
    if (token.claims?['institutionId'] != widget.institutionId ||
        token.claims?['role'] != widget.role) {
      throw StateError('تغيّر الدور أو المؤسسة');
    }
    await ensureAcademyAppCheck();
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCompetencies')
        .call({
      'action': action,
      'institutionId': widget.institutionId,
      'courseId': widget.courseId,
      'competencyId': _skillId,
      'cohortId': _cohortId,
      ...extra
    });
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> _chooseCohort() async {
    if (_student) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      String? cursor;
      while (mounted) {
        final data = await _call(
            'cohortDirectory', {if (cursor != null) 'cursor': cursor});
        if (!mounted) return;
        final page = _rows(data['items']);
        final chosen = await showSettledDialog<Map<String, dynamic>>(
            context: context,
            builder: (ctx) =>
                SimpleDialog(title: const Text('اختر شعبة معتمدة'), children: [
                  for (final row in page)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, row),
                        child: ListTile(
                            title: Text('${row['title']}'),
                            subtitle: Text('${row['id']}'))),
                  if (data['hasMore'] == true)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, {'_next': true}),
                        child: const Text('الشعب التالية')),
                ]));
        if (chosen == null) return;
        if (chosen['_next'] == true) {
          cursor = data['nextCursor'] as String?;
          continue;
        }
        setState(() {
          _cohortId = '${chosen['id']}';
          _cohortName = '${chosen['title']}';
        });
        break;
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر اختيار الشعبة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _cohortId != null) await _refresh();
  }

  Future<void> _loadQuota() async {
    if (!_student || _cohortId == null || _criterionId == null) return;
    try {
      final data = await _call('evidenceQuota', {'criterionId': _criterionId});
      if (mounted) setState(() => _quota = data);
    } catch (_) {
      if (mounted) setState(() => _quota = null);
    }
  }

  Future<void> _refresh() async {
    if (_cohortId == null) return;
    setState(() {
      _items.clear();
      _cursor = null;
      _more = true;
    });
    await _load();
    if (mounted) await _loadQuota();
  }

  Future<void> _load() async {
    if (_busy || _cohortId == null || !_more) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data =
          await _call('evidenceList', {if (_cursor != null) 'cursor': _cursor});
      if (!mounted) return;
      setState(() {
        _items.addAll(_rows(data['items']));
        _cursor = data['nextCursor'] as String?;
        _more = data['hasMore'] == true;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر قراءة المحفظة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _digest(Uint8List bytes) async {
    final hash = await Sha256().hash(bytes);
    return hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  String _newId() {
    final r = Random.secure();
    final data = Uint8List.fromList(List.generate(16, (_) => r.nextInt(256)));
    return 'ev_${base64UrlEncode(data).replaceAll('=', '')}';
  }

  String? _mime(String name, Uint8List data) {
    final extension = name.split('.').last.toLowerCase();
    if (extension == 'pdf' &&
        data.length > 8 &&
        utf8.decode(data.sublist(0, 5), allowMalformed: true) == '%PDF-') {
      return 'application/pdf';
    }
    if (extension == 'png' &&
        data.length > 16 &&
        data[0] == 137 &&
        data[1] == 80 &&
        data[2] == 78 &&
        data[3] == 71) {
      return 'image/png';
    }
    if ((extension == 'jpg' || extension == 'jpeg') &&
        data.length > 3 &&
        data[0] == 255 &&
        data[1] == 216) {
      return 'image/jpeg';
    }
    return null;
  }

  Future<void> _transfer(
      String path, Uint8List bytes, String mime, String hash) async {
    final task = FirebaseStorage.instance.ref(path).putData(
        bytes,
        SettableMetadata(
            contentType: mime,
            customMetadata: {'ownerUid': _ownerUid, 'sha256': hash}));
    if (mounted) {
      setState(() {
        _uploadTask = task;
        _progress = 0;
      });
    }
    final subscription = task.snapshotEvents.listen((snapshot) {
      if (!mounted || snapshot.totalBytes <= 0) return;
      setState(
          () => _progress = snapshot.bytesTransferred / snapshot.totalBytes);
    });
    try {
      await task;
    } finally {
      await subscription.cancel();
      if (mounted) {
        setState(() {
          _uploadTask = null;
          _progress = null;
        });
      }
    }
  }

  Future<void> _retryReserved(Map<String, dynamic> item) async {
    if (!_student ||
        _busy ||
        item['status'] != 'reserved' ||
        _cohortId == null) {
      return;
    }
    final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
        withData: true);
    if (selection == null || selection.files.isEmpty) return;
    final file = selection.files.single, bytes = file.bytes;
    if (bytes == null ||
        file.name != item['filename'] ||
        bytes.length != item['sizeBytes'] ||
        bytes.length > 6 * 1024 * 1024 ||
        _mime(file.name, bytes) != item['mimeType'] ||
        await _digest(bytes) != item['sha256']) {
      if (mounted) {
        setState(() => _error =
            'ملف إعادة المحاولة يجب أن يطابق الاسم والحجم والبصمة الأصلية');
      }
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final path =
          'academy_competency_evidence/${widget.institutionId}/${item['evidenceId']}';
      await _transfer(path, bytes, '${item['mimeType']}', '${item['sha256']}');
      try {
        final completed = await _call('evidenceFinalize', {
          'evidenceId': item['evidenceId'],
          'expectedRevision': item['revision']
        });
        final uploaded = Map<String, dynamic>.from(completed['item'] as Map);
        await _call('evidenceSubmit', {
          'evidenceId': item['evidenceId'],
          'expectedRevision': uploaded['revision']
        });
      } catch (e) {
        if ('$e'.contains('competency_av_scan_pending')) {
          if (mounted) {
            setState(() => _error =
                'الملف مرفوع وينتظر نتيجة الفحص الأمني. اضغط متابعة الفحص لاحقًا.');
          }
        } else {
          rethrow;
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذرت إعادة المحاولة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _refresh();
  }

  Future<void> _upload() async {
    if (!_student || _busy || _criterionId == null || _cohortId == null) return;
    final description = _description.text.trim();
    if (description.length < 12) {
      setState(() => _error = 'اكتب وصفًا من 12 حرفًا على الأقل');
      return;
    }
    final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
        withData: true);
    if (selection == null || selection.files.isEmpty) return;
    final file = selection.files.single, bytes = file.bytes;
    if (bytes == null || bytes.length < 12 || bytes.length > 6 * 1024 * 1024) {
      setState(() => _error = 'الملف يجب ألا يتجاوز 6 ميجابايت');
      return;
    }
    final mime = _mime(file.name, bytes);
    if (mime == null) {
      setState(() => _error = 'صيغة الملف لا تطابق بياناته');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final sha = await _digest(bytes), id = _newId();
      final prepared = await _call('evidencePrepare', {
        'evidenceId': id,
        'criterionId': _criterionId,
        'filename': file.name,
        'mimeType': mime,
        'sizeBytes': bytes.length,
        'sha256': sha,
        'description': description
      });
      final path = prepared['path'] as String;
      await _transfer(path, bytes, mime, sha);
      try {
        final completed = await _call(
            'evidenceFinalize', {'evidenceId': id, 'expectedRevision': 1});
        final uploaded = Map<String, dynamic>.from(completed['item'] as Map);
        await _call('evidenceSubmit',
            {'evidenceId': id, 'expectedRevision': uploaded['revision']});
        if (mounted) {
          setState(() => _error =
              'أُرسل الملف بعد اجتياز الفحص الأمني؛ لا يُحتسب كدرجة تلقائيًا');
        }
      } catch (e) {
        if (!'$e'.contains('competency_av_scan_pending')) rethrow;
        if (mounted) {
          setState(() => _error =
              'تم حفظ الملف وينتظر فحص ClamAV. من بطاقة الدليل اختر «متابعة الفحص وإرساله» بعد اكتمال المعالجة.');
        }
      }
      if (!mounted) return;
      _description.clear();
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            'تعذر إكمال رفع الدليل: ${describeError(e)}. راجع القائمة قبل إعادة الرفع.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _refresh();
  }

  Future<void> _submit(Map<String, dynamic> item) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (item['status'] == 'reserved') {
        final completed = await _call('evidenceFinalize', {
          'evidenceId': item['evidenceId'],
          'expectedRevision': item['revision']
        });
        final uploaded = Map<String, dynamic>.from(completed['item'] as Map);
        await _call('evidenceSubmit', {
          'evidenceId': item['evidenceId'],
          'expectedRevision': uploaded['revision']
        });
      } else {
        await _call('evidenceSubmit', {
          'evidenceId': item['evidenceId'],
          'expectedRevision': item['revision']
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر متابعة الدليل: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _refresh();
  }

  Future<void> _review(Map<String, dynamic> item, bool accept) async {
    String? reason;
    if (!accept) {
      final c = TextEditingController();
      try {
        reason = await showSettledDialog<String>(
            context: context,
            builder: (ctx) => DiscardChangesGuard(
                controllers: [c],
                child: AlertDialog(
                    title: const Text('سبب رفض الدليل'),
                    content:
                        TextField(controller: c, maxLength: 400, maxLines: 3),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, c.text.trim()),
                          child: const Text('تأكيد'))
                    ])));
      } finally {
        c.dispose();
      }
      if (reason == null || reason.length < 12) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _call('evidenceReview', {
        'evidenceId': item['evidenceId'],
        'expectedRevision': item['revision'],
        'accept': accept,
        if (reason != null) 'reason': reason
      });
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر اعتماد مراجعة الدليل: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _refresh();
  }

  Future<void> _withdraw(Map<String, dynamic> item) async {
    if (!_student || _busy || _cohortId == null) return;
    final confirmed = await showSettledDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إلغاء دليل الأداء وحذف الملف'),
                content: const Text(
                    'سيُمنع استخدام هذا الدليل فورًا. تُحذف بيانات الملف من التخزين بعد فترة أمان، ويعود حجز السعة بعد التحقق من الحذف. لا يمكن التراجع عن الطلب.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('الاحتفاظ بالدليل')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد الإلغاء'))
                ]));
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _call('evidenceCancel', {
        'evidenceId': item['evidenceId'],
        'expectedRevision': item['revision']
      });
      if (mounted) {
        setState(() => _error =
            'تم تعطيل الدليل؛ سيُحذف الملف آليًا بعد فترة الأمان (نحو 15 دقيقة أو أكثر حسب جدولة المعالجة).');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر إلغاء الدليل: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _refresh();
  }

  Future<void> _governRetention(
      Map<String, dynamic> item, String action) async {
    if (widget.role != 'admin' || _busy) return;
    final ctrl = TextEditingController();
    try {
      final entered = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [ctrl],
              child: AlertDialog(
                  title: Text(action == 'evidenceRetentionApprove'
                      ? 'موافقة إدارية مستقلة على الحذف'
                      : action == 'evidenceRetentionRequest'
                          ? 'طلب الاحتفاظ/الحذف وفق السياسة'
                          : action == 'evidenceRetentionHold'
                              ? 'تثبيت منع الحذف القانوني'
                              : 'رفع منع الحذف'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'لا يُحذف أي دليل معتمد قبل مرور 365 يومًا من تاريخ الاعتماد '
                        'وموافقة مسؤول ثانٍ مستقل، وبعد التحقق من عدم الاستشهاد به في تقييم.'),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: ctrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                            labelText: 'المبرر الإداري (20 حرفًا على الأقل)'))
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                        child: const Text('إرسال للمراجعة على الخادم'))
                  ])));
      if (entered == null || entered.trim().length < 20 || !mounted) return;
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        await _call(action, {
          'evidenceId': item['evidenceId'],
          'expectedRevision': item['revision'],
          'reason': entered.trim()
        });
        if (mounted) {
          setState(
              () => _error = 'حُفظ القرار بتوقيع صلاحيات الخادم وسجل تدقيق؛ '
                  'لا تُنشر أي عملية حذف قبل استيفاء السياسة.');
        }
      } catch (e) {
        if (mounted) {
          setState(
              () => _error = 'رفض الخادم إجراء الاحتفاظ: ${describeError(e)}');
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      if (mounted) await _refresh();
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _download(Map<String, dynamic> item) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result =
          await _call('evidencePreview', {'evidenceId': item['evidenceId']});
      final link = result['url'];
      if (link is! String || !link.startsWith('https://')) {
        throw StateError('رابط غير صالح');
      }
      final response = await http.get(Uri.parse(link));
      final bytes = response.bodyBytes;
      if (response.statusCode != 200 ||
          bytes.length > 6 * 1024 * 1024 ||
          bytes.length != item['sizeBytes']) {
        throw StateError('فشل تنزيل الملف أو تغير حجمه');
      }
      final sha = await _digest(bytes);
      // SHA256 is re-verified by the server before marking the file uploaded.
      // Local hash is checked against the server's protected evidence digest via
      // the metadata verification done in evidencePreview; never trust filenames.
      if (sha != result['sha256']) {
        throw StateError('بصمة الملف لا تطابق السجل الموثق');
      }
      if (mounted && '${item['mimeType']}'.startsWith('image/')) {
        await showSettledDialog<void>(
            context: context,
            builder: (ctx) => Dialog(
                child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 380),
                          child: InteractiveViewer(
                              child: Image.memory(bytes, fit: BoxFit.contain))),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق المعاينة')),
                    ]))));
      }
      await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ دليل أداء الطالب',
          fileName: '${item['filename']}',
          type: FileType.custom,
          allowedExtensions: ['${item['filename']}'.split('.').last],
          bytes: bytes);
    } catch (e) {
      if (mounted) {
        setState(
            () => _error = 'تعذر تنزيل الملف المصرح به: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _card(Map<String, dynamic> item) {
    const labels = {
      'reserved': 'بانتظار الرفع أو الفحص الأمني',
      'uploaded': 'جاهز للإرسال',
      'submitted': 'قيد المراجعة',
      'approved': 'مُعتمد كدليل',
      'rejected': 'مرفوض',
      'quarantine_hold': 'حجز أمني — غير متاح للتحميل أو التقييم',
      'delete_pending': 'طلب الحذف قيد التنفيذ',
      'cancelled': 'محذوف (سجل تدقيق فقط)'
    };
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.folder_outlined),
                const SizedBox(width: 8),
                Expanded(
                    child: Text('${item['filename']}',
                        style: const TextStyle(fontWeight: FontWeight.w800))),
                Chip(label: Text(labels[item['status']] ?? '${item['status']}'))
              ]),
              Text('${item['description']}'),
              Text(
                  'المعيار: ${item['criterionId']} • المراجعة: ${item['revision']}',
                  style: TextStyle(
                      color: AcademyProgramVisualIdentity.token(
                          context, AcademyProgramVisualIdentity.muted))),
              if (!_student) Text('الطالب: ${item['studentUid']}'),
              if ('${item['reviewReason'] ?? ''}'.isNotEmpty)
                Text('ملاحظة المراجع: ${item['reviewReason']}'),
              Wrap(spacing: 8, runSpacing: 6, children: [
                if (const {'uploaded', 'submitted', 'approved', 'rejected'}
                    .contains(item['status']))
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _download(item),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('تحميل بعد التحقق')),
                if (_student && item['status'] == 'uploaded')
                  FilledButton(
                      onPressed: _busy ? null : () => _submit(item),
                      child: const Text('إرسال للمراجعة')),
                if (_student && item['status'] == 'reserved') ...[
                  FilledButton(
                      onPressed: _busy ? null : () => _submit(item),
                      child: const Text('متابعة الفحص وإرساله')),
                  OutlinedButton(
                      onPressed: _busy ? null : () => _retryReserved(item),
                      child: const Text('إعادة الرفع فقط عند غياب الملف'))
                ],
                if (_student &&
                    const {'reserved', 'uploaded', 'rejected'}
                        .contains(item['status']))
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _withdraw(item),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('إلغاء الدليل وحذف ملفه')),
                if (widget.role == 'admin' && item['status'] == 'approved') ...[
                  OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _governRetention(
                              item, 'evidenceRetentionRequest'),
                      child: const Text('طلب إتلاف وفق سياسة الاحتفاظ')),
                  OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _governRetention(
                              item, 'evidenceRetentionApprove'),
                      child: const Text('مراجعة طلب الحذف مستقلاً')),
                  OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _governRetention(
                              item,
                              item['legalHold'] == true
                                  ? 'evidenceRetentionReleaseHold'
                                  : 'evidenceRetentionHold'),
                      child: Text(item['legalHold'] == true
                          ? 'رفع منع الحذف'
                          : 'تثبيت منع الحذف القانوني'))
                ],
                if (!_student && item['status'] == 'submitted') ...[
                  FilledButton(
                      onPressed: _busy ? null : () => _review(item, true),
                      child: const Text('اعتماد دليل الأداء')),
                  OutlinedButton(
                      onPressed: _busy ? null : () => _review(item, false),
                      child: const Text('رفض مع سبب')),
                ],
              ]),
            ])));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('محفظة أدلة المهارات والكفاءات'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: _busy || _cohortId == null ? null : _refresh,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: Container(
              decoration: BoxDecoration(
                  gradient: AcademyProgramVisualIdentity.backgroundFor(
                      Theme.of(context))),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                        gradient: AcademyProgramVisualIdentity.navigationFor(
                            Theme.of(context)),
                        borderRadius: AcademyDesignMetrics.scaled(context, 20)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${widget.competency['title']}',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900)),
                          const Text(
                              'أدلة الأداء الخاصة • مراجعة المعلم • حماية بيانات الطالب',
                              style: TextStyle(color: Color(0xFFD4EEFF))),
                          const Text(
                              'اعتماد الملف لا يساوي اعتماد درجة أو شهادة',
                              style: TextStyle(color: Color(0xFFBCEFFE))),
                        ])),
                const SizedBox(height: 14),
                if (!_student)
                  OutlinedButton.icon(
                      onPressed: _busy ? null : _chooseCohort,
                      icon: const Icon(Icons.groups_outlined),
                      label: Text(_cohortName ?? 'اختر الشعبة المعتمدة')),
                if (_cohortId != null) ...[
                  if (_student)
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('أضف دليلًا لمعيار أداء',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800)),
                                  AcademyDropdownFormField<String>(
                                      isExpanded: true,
                                      initialValue: _criterionId,
                                      decoration: const InputDecoration(
                                          labelText: 'معيار الأداء'),
                                      items: [
                                        for (final c
                                            in widget.competency['rubric']
                                                    as List? ??
                                                const [])
                                          if (c is Map)
                                            DropdownMenuItem(
                                                value: '${c['id']}',
                                                child: Text('${c['title']}'))
                                      ],
                                      onChanged: _busy
                                          ? null
                                          : (v) {
                                              setState(() => _criterionId = v);
                                              _loadQuota();
                                            }),
                                  if (_quota != null)
                                    Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8),
                                        child: Text(
                                            'الحجوزات النشطة: ${_quota!['activeReservations']} / 20 • '
                                            'المتاح: ${_quota!['availableSlots']} • المتبقي اليوم: ${_quota!['dailyRemaining']}',
                                            style: TextStyle(
                                                color: AcademyProgramVisualIdentity
                                                    .token(
                                                        context,
                                                        AcademyProgramVisualIdentity
                                                            .deepNavy)))),
                                  TextField(
                                      controller: _description,
                                      maxLength: 800,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'صف العمل المنجز وما الذي يثبته الدليل')),
                                  FilledButton.icon(
                                      onPressed: _busy ? null : _upload,
                                      icon: const Icon(
                                          Icons.cloud_upload_outlined),
                                      label: const Text(
                                          'اختيار ملف ورفعه وإرساله (حتى 6 MB)')),
                                ]))),
                  Row(children: [
                    Expanded(
                        child: Text('أدلة الشعبة',
                            style: Theme.of(context).textTheme.titleMedium)),
                    IconButton(
                        tooltip: 'تحديث',
                        onPressed: _busy ? null : _refresh,
                        icon: const Icon(Icons.refresh))
                  ]),
                  if (_items.isEmpty && !_busy)
                    const Card(
                        child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('لا توجد ملفات أدلة في هذه الصفحة.'))),
                  for (final row in _items) _card(row),
                  if (_more)
                    OutlinedButton(
                        onPressed: _busy ? null : _load,
                        child: const Text('عرض المزيد')),
                ],
                if (_progress != null) ...[
                  LinearProgressIndicator(value: _progress, minHeight: 8),
                  const SizedBox(height: 5),
                  Text('رفع الملف: ${((_progress ?? 0) * 100).round()}٪'),
                  OutlinedButton.icon(
                      onPressed: _uploadTask == null
                          ? null
                          : () => _uploadTask!.cancel(),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('إلغاء الرفع')),
                ],
                if (_busy)
                  const Center(
                      child: Padding(
                          padding: EdgeInsets.all(12),
                          child: CircularProgressIndicator())),
                if (_error != null)
                  Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))),
              ]))));
}
