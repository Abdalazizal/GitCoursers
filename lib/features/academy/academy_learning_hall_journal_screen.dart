import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_learning_hall_journal_cloud.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Institutional private notebook tied to independently verified enrollment.
/// Checkpoints are manually entered; no official grade, attendance or unlock is
/// derived from them. Every read/write rechecks the real cloud enrollment.
class AcademyLearningHallJournalScreen extends StatefulWidget {
  const AcademyLearningHallJournalScreen(
      {super.key,
      required this.institutionId,
      required this.cohortId,
      required this.lessonId,
      required this.lessonTitle});
  final String institutionId, cohortId, lessonId, lessonTitle;
  @override
  State<AcademyLearningHallJournalScreen> createState() => _JournalState();
}

class _JournalState extends State<AcademyLearningHallJournalScreen> {
  final _note = TextEditingController(),
      _position = TextEditingController(text: '0');
  final _duration = TextEditingController(text: '0'),
      _page = TextEditingController(text: '0');
  String _kind = 'reading', _error = '', _identity = '';
  int _revision = 0;
  bool _busy = false, _sourceChanged = false, _reviewed = false;
  bool _autoSync = false, _dirty = false, _applying = false;
  Timer? _writeTimer, _readTimer;
  List<Map<String, dynamic>> _anchors = [];

  @override
  void initState() {
    super.initState();
    for (final controller in [_note, _position, _duration, _page]) {
      controller.addListener(_changed);
    }
    _readTimer = Timer.periodic(const Duration(seconds: 75), (_) {
      if (mounted &&
          _autoSync &&
          !_busy &&
          !_dirty &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        _read();
      }
    });
    _read();
  }

  void _changed() {
    if (_applying) return;
    _dirty = true;
    if (!_autoSync) return;
    _writeTimer?.cancel();
    _writeTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _autoSync && _dirty && !_busy) _save();
    });
  }

  void _setAutoSync(bool enabled) {
    setState(() => _autoSync = enabled);
    _writeTimer?.cancel();
    if (enabled && _dirty) _changed();
  }

  @override
  void dispose() {
    _writeTimer?.cancel();
    _readTimer?.cancel();
    _note.dispose();
    _position.dispose();
    _duration.dispose();
    _page.dispose();
    super.dispose();
  }

  String get _source =>
      AcademyLearningHallJournalCloud.sourceHash(widget.lessonId, _kind);
  Future<void> _auth() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null ||
        !user.emailVerified ||
        (_identity.isNotEmpty && _identity != user.uid)) {
      throw StateError('تغير حساب الطالب أو لم يُوثق البريد الإلكتروني');
    }
    final claims = (await user.getIdTokenResult()).claims;
    if (claims?['institutionId'] != widget.institutionId ||
        claims?['role'] != 'student') {
      throw StateError('المؤسسة أو دور الطالب لا يطابقان مساحة الدرس');
    }
    _identity = user.uid;
    await ensureAcademyAppCheck();
  }

  Future<Map<String, dynamic>> _call(
      String action, Map<String, dynamic> fields) async {
    await _auth();
    final src = _source, kind = _kind;
    final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyLearningHallJournal')
        .call(<String, dynamic>{
      'action': action,
      'institutionId': widget.institutionId,
      'lessonId': widget.lessonId,
      'cohortId': widget.cohortId,
      'mediaKind': kind,
      'sourceHash': src,
      ...fields
    });
    final data = AcademyLearningHallJournalCloud.parse(reply.data,
        kind: kind, source: src);
    if (data == null) {
      throw StateError('الخادم أعاد بيانات غير متوافقة مع عقد الأمان');
    }
    return data;
  }

  void _apply(Map<String, dynamic> data) {
    _writeTimer?.cancel();
    _applying = true;
    _revision = data['revision'] as int;
    _sourceChanged = data['sourceChanged'] as bool;
    _reviewed = false;
    final item = data['item'];
    final m =
        item is Map ? Map<String, dynamic>.from(item) : <String, dynamic>{};
    _note.text = (m['note'] ?? '').toString();
    _position.text = '${(m['positionMs'] as int? ?? 0) ~/ 1000}';
    _duration.text = '${(m['durationMs'] as int? ?? 0) ~/ 1000}';
    _page.text = '${m['page'] ?? 0}';
    _anchors = [
      for (final a in (m['anchors'] as List? ?? []))
        Map<String, dynamic>.from(a as Map)
    ];
    _applying = false;
    _dirty = false;
  }

  Future<void> _read() async {
    if (_busy) return;
    if (_dirty) {
      setState(() => _error =
          'لديك تعديلات غير محفوظة؛ احفظها أو الغِها قبل تحديث السحابة.');
      return;
    }
    final kind = _kind;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final result = await _call('read', {});
      if (mounted && kind == _kind) setState(() => _apply(result));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر جلب الدفتر: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int _number(String text, int max) {
    final value = int.tryParse(text.trim());
    if (value == null || value < 0 || value > max) {
      throw FormatException('العدد يجب أن يكون من 0 إلى $max');
    }
    return value;
  }

  Future<void> _save() async {
    if (_busy) return;
    _writeTimer?.cancel();
    if (_sourceChanged && !_reviewed) {
      setState(() => _error =
          'تغير مصدر الدرس. راجع الملاحظات، ثم أكد قبول الإصدار الجديد.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final position =
          _kind == 'pdf' ? 0 : _number(_position.text, 86400) * 1000;
      final duration =
          _kind == 'pdf' ? 0 : _number(_duration.text, 86400) * 1000;
      final page = _kind == 'pdf' ? _number(_page.text, 50000) : 0;
      if (duration != 0 && position > duration) {
        throw const FormatException('موضع الاستئناف أكبر من المدة');
      }
      if (_note.text.length > 1500) {
        throw const FormatException('الملاحظة تتجاوز 1500 حرف');
      }
      final result = await _call('save', {
        'expectedRevision': _revision,
        'consent': true,
        'note': _note.text,
        'positionMs': position,
        'durationMs': duration,
        'page': page,
        'anchors': _anchors,
        'acknowledgeSourceChange': _reviewed,
      });
      if (mounted) {
        setState(() => _apply(result));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'حُفظت الملاحظة الشخصية على الخادم؛ ليست إثبات حضور أو إكمال.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error =
            'تعذر الحفظ؛ لم تُستبدل المراجعة القديمة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (_busy || _revision == 0) return;
    final confirmation = await showSettledDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إزالة دفتر الوسيط من السحابة؟'),
                content: const Text(
                    'سيُحذف المحتوى الشخصي منطقيًا مع إبقاء سجل تدقيق تقني. لن يُحذف المحتوى الأكاديمي الرسمي.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (confirmation != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final next = await _call('remove', {'expectedRevision': _revision});
      if (mounted) setState(() => _apply(next));
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر الحذف: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addAnchor() async {
    if (_anchors.length >= 24) {
      setState(() => _error = 'الحد الأقصى 24 علامة');
      return;
    }
    final entry = TextEditingController();
    try {
      final title = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [entry],
              child: AlertDialog(
                  title: const Text('إضافة علامة شخصية'),
                  content: TextField(
                      controller: entry,
                      maxLength: 100,
                      decoration:
                          const InputDecoration(labelText: 'عنوان العلامة')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, entry.text.trim()),
                        child: const Text('إضافة'))
                  ])));
      if (!mounted || title == null || title.isEmpty) return;
      final at = _kind == 'pdf'
          ? _number(_page.text, 50000)
          : _number(_position.text, 86400) * 1000;
      if (_anchors.any((m) => m['at'] == at && m['label'] == title)) return;
      setState(() => _anchors = [
            ..._anchors,
            {'at': at, 'label': title}
          ]);
      _changed();
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر إضافة علامة: ${describeError(e)}');
      }
    } finally {
      entry.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('دفتر قاعة التعلم السحابي'),
              actions: [
                IconButton(
                    onPressed: _busy ? null : _read,
                    tooltip: 'تحديث المراجعة',
                    icon: const Icon(Icons.refresh))
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            Text(widget.lessonTitle,
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
                'دفتر شخصي اختياري للمواضع والملاحظات والعلامات المرجعية. '
                'الإدخال يدوي، ولا يؤكد مشاهدة الفيديو أو استماع الصوت أو اجتياز الدرس. '
                'يتحقق الخادم من تسجيلك الحالي ويمنع الوصول عند قفل الدرس.'),
            const SizedBox(height: 12),
            AcademyDropdownFormField<String>(
                isExpanded: true,
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'نوع المحتوى'),
                items: const [
                  DropdownMenuItem(
                      value: 'reading', child: Text('قراءة الدرس')),
                  DropdownMenuItem(value: 'video', child: Text('الفيديو')),
                  DropdownMenuItem(value: 'audio', child: Text('الصوت')),
                  DropdownMenuItem(value: 'pdf', child: Text('صفحات PDF'))
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value == null) return;
                        if (_dirty) {
                          setState(() => _error =
                              'احفظ الملاحظات الحالية قبل الانتقال إلى وسيط آخر');
                          return;
                        }
                        setState(() => _kind = value);
                        _read();
                      }),
            const SizedBox(height: 10),
            CheckboxListTile(
              value: _autoSync,
              onChanged: _busy ? null : (value) => _setAutoSync(value ?? false),
              title:
                  const Text('مزامنة ملاحظاتي تلقائيًا أثناء فتح هذه الصفحة'),
              subtitle: const Text(
                  'موافقة اختيارية: تحفظ التعديلات بعد 5 ثوانٍ، '
                  'وتفحص المراجعة السحابية دوريًا عند عدم وجود تعديلات محلية. '
                  'توقف المزامنة عند إغلاق الصفحة ولا تتجاوز تعارضات الأجهزة.'),
            ),
            Text('مراجعة السحابة: $_revision'),
            if (_busy) const LinearProgressIndicator(),
            if (_sourceChanged)
              CheckboxListTile(
                  value: _reviewed,
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _reviewed = v ?? false),
                  title: const Text(
                      'تغير إصدار الدرس؛ راجعت الملاحظة وأوافق على ربطها بالإصدار الحالي')),
            if (_error.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: SelectableText(_error,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            const SizedBox(height: 8),
            TextField(
                controller: _note,
                readOnly: _busy,
                maxLength: 1500,
                maxLines: 4,
                decoration: const InputDecoration(
                    labelText: 'ملاحظاتي الشخصية',
                    border: OutlineInputBorder())),
            if (_kind == 'pdf')
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _page,
                  readOnly: _busy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'رقم الصفحة (0 عند البداية)')),
            if (_kind != 'pdf')
              Row(children: [
                Expanded(
                    child: TextField(
                        inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                        controller: _position,
                        readOnly: _busy,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'موضع الاستئناف بالثواني'))),
                const SizedBox(width: 12),
                Expanded(
                    child: TextField(
                        inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                        controller: _duration,
                        readOnly: _busy,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'مدة الوسيط بالثواني (اختياري)'))),
              ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: _busy ? null : _addAnchor,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('إضافة علامة عند الموضع الحالي')),
            if (_anchors.isNotEmpty)
              Wrap(spacing: 6, children: [
                for (var i = 0; i < _anchors.length; i++)
                  InputChip(
                      label: Text(
                          '${_anchors[i]['label']} (${_kind == 'pdf' ? _anchors[i]['at'] : (_anchors[i]['at'] as int) ~/ 1000})'),
                      onDeleted: _busy
                          ? null
                          : () {
                              setState(() => _anchors.removeAt(i));
                              _changed();
                            })
              ]),
            const SizedBox(height: 14),
            FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('حفظ ملاحظاتي في السحابة')),
            if (_revision > 0)
              TextButton.icon(
                  onPressed: _busy ? null : _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف نسخة هذا الوسيط من الدفتر')),
          ])));
}
