import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:math';

import 'package:flutter/material.dart';

const examQuestionKinds = {
  'multiple_choice': 'اختيار من متعدد',
  'true_false': 'صواب أو خطأ',
  'short_answer': 'إجابة قصيرة',
  'essay': 'سؤال مقالي',
  'practical': 'حل عملي مكتوب',
};

final examIdentifier = RegExp(r'^[A-Za-z0-9_-]{1,120}$');

int? parseExamPoints(String text) {
  final digits = text.trim().runes.map((c) {
    if (c >= 0x0660 && c <= 0x0669) return c - 0x0660 + 48;
    if (c >= 0x06f0 && c <= 0x06f9) return c - 0x06f0 + 48;
    return c;
  });
  final result = String.fromCharCodes(digits);
  return RegExp(r'^[0-9]+$').hasMatch(result) ? int.tryParse(result) : null;
}

String newExamIdentifier(String prefix) {
  final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final suffix = Random.secure().nextInt(1 << 30).toRadixString(36);
  return '${prefix}_${time}_$suffix';
}

bool _hasRubric(String kind) =>
    const {'short_answer', 'essay', 'practical'}.contains(kind);

Map<String, dynamic> copyExamQuestion(Map source) => {
      'id': source['id'],
      'kind': source['kind'],
      'stem': source['stem'],
      'points': source['points'],
      'options': List<String>.from(source['options'] as List? ?? const []),
      'rubric': source['rubric'],
      'outcomeIds':
          List<String>.from(source['outcomeIds'] as List? ?? const []),
    };

String? examQuestionIssue(Map<String, dynamic> q,
    {bool requireOutcome = false}) {
  final id = q['id'];
  if (id is! String || !examIdentifier.hasMatch(id)) {
    return 'استخدم لمعرّف السؤال حروفًا لاتينية أو أرقامًا أو شرطة بطول أقصاه 120 حرفًا.';
  }
  if (RegExp(r'^__.*__$').hasMatch(id)) {
    return 'هذا المعرّف محجوز. اختر معرّفًا آخر للسؤال.';
  }
  final kind = q['kind'];
  if (!examQuestionKinds.containsKey(kind)) return 'اختر نوع السؤال.';
  final stem = q['stem'];
  if (stem is! String || stem.trim().isEmpty || stem.trim().length > 4000) {
    return 'أدخل نص السؤال في حدود 4000 حرف.';
  }
  final points = q['points'];
  if (points is! int || points < 1 || points > 1000) {
    return 'درجة السؤال من 1 إلى 1000.';
  }
  if (kind == 'multiple_choice') {
    final options = q['options'];
    if (options is! List ||
        options.length < 2 ||
        options.length > 8 ||
        options.any(
            (v) => v is! String || v.trim().isEmpty || v.trim().length > 500)) {
      return 'أدخل من خيارين إلى ثمانية خيارات، وبحد أقصى 500 حرف للخيار.';
    }
    if (options.map((v) => (v as String).trim()).toSet().length !=
        options.length) {
      return 'يجب أن تكون الخيارات مختلفة.';
    }
  }
  if (_hasRubric(kind as String)) {
    final rubric = q['rubric'];
    if (rubric is! String ||
        rubric.trim().isEmpty ||
        rubric.trim().length > 4000) {
      return 'أدخل معيار التصحيح في حدود 4000 حرف.';
    }
  }
  final outcomes = q['outcomeIds'];
  if (outcomes is! List ||
      outcomes.any((v) => v is! String || !examIdentifier.hasMatch(v))) {
    return 'تحقق من رموز نواتج التعلم.';
  }
  if (requireOutcome && outcomes.isEmpty) {
    return 'اربط السؤال بناتج تعلم واحد على الأقل.';
  }
  return null;
}

Future<Map<String, dynamic>?> editExamQuestion(
  BuildContext context, {
  Map<String, dynamic>? initial,
  List<String> suggestedOutcomes = const [],
  bool requireOutcome = false,
  Future<void> Function(Map<String, dynamic>)? persist,
}) =>
    Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _QuestionEditor(
          initial: initial,
          suggestedOutcomes: suggestedOutcomes,
          requireOutcome: requireOutcome,
          persist: persist),
    ));

Future<bool> confirmDiscardExamEdits(BuildContext context) async =>
    await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (ctx) => AlertDialog(
              title: const Text('ترك التعديلات؟'),
              content: const Text('لديك تغييرات لم تحفظها.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('متابعة التحرير')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('تجاهل التغييرات')),
              ],
            )) ??
    false;

class _QuestionEditor extends StatefulWidget {
  const _QuestionEditor(
      {required this.initial,
      required this.suggestedOutcomes,
      required this.requireOutcome,
      required this.persist});
  final Map<String, dynamic>? initial;
  final List<String> suggestedOutcomes;
  final bool requireOutcome;
  final Future<void> Function(Map<String, dynamic>)? persist;
  @override
  State<_QuestionEditor> createState() => _QuestionEditorState();
}

class _QuestionEditorState extends State<_QuestionEditor> {
  late final TextEditingController _id, _stem, _points, _rubric;
  final _newOutcome = TextEditingController();
  late final List<TextEditingController> _options;
  late final Set<String> _knownOutcomes, _selected;
  late String _kind;
  String? _error;
  bool _dirty = false, _asking = false, _saving = false;

  @override
  void initState() {
    super.initState();
    final q = widget.initial;
    _kind = q?['kind'] as String? ?? 'multiple_choice';
    _id = TextEditingController(
        text: q?['id'] as String? ?? newExamIdentifier('q'));
    _stem = TextEditingController(text: q?['stem'] as String?);
    _rubric = TextEditingController(text: q?['rubric'] as String?);
    _points = TextEditingController(text: '${q?['points'] ?? 1}');
    _options = [
      for (final v in q?['options'] as List? ?? const [])
        TextEditingController(text: v as String)
    ];
    while (_options.length < 2) {
      _options.add(TextEditingController());
    }
    _selected = Set<String>.from(q?['outcomeIds'] as List? ?? const []);
    _knownOutcomes = {...widget.suggestedOutcomes, ..._selected};
  }

  @override
  void dispose() {
    for (final c in [_id, _stem, _points, _rubric, _newOutcome, ..._options]) {
      c.dispose();
    }
    super.dispose();
  }

  void _change([VoidCallback? update]) => setState(() {
        update?.call();
        _dirty = true;
        _error = null;
      });

  void _addOutcome() {
    final code = _newOutcome.text.trim();
    if (!examIdentifier.hasMatch(code)) {
      setState(() => _error =
          'أدخل رمز ناتج صالحًا مثل LO_1 بحروف لاتينية أو أرقام أو شرطة.');
      return;
    }
    _change(() {
      _selected.add(code);
      _knownOutcomes.add(code);
      _newOutcome.clear();
    });
  }

  Future<void> _finish() async {
    if (_saving) return;
    final pending = _newOutcome.text.trim();
    if (pending.isNotEmpty) _addOutcome();
    if (_newOutcome.text.trim().isNotEmpty) return;
    final question = <String, dynamic>{
      'id': _id.text.trim(),
      'kind': _kind,
      'stem': _stem.text.trim(),
      'points': parseExamPoints(_points.text),
      'options': _kind == 'multiple_choice'
          ? [for (final c in _options) c.text.trim()]
          : <String>[],
      'rubric': _hasRubric(_kind) ? _rubric.text.trim() : null,
      'outcomeIds': _selected.toList(),
    };
    final issue =
        examQuestionIssue(question, requireOutcome: widget.requireOutcome);
    if (issue != null) {
      setState(() => _error = issue);
      return;
    }
    final send = widget.persist;
    if (send != null) {
      setState(() {
        _saving = true;
        _error = null;
      });
      try {
        await send(question);
      } catch (e) {
        if (mounted) {
          setState(() {
            _saving = false;
            final message = e.toString();
            _error = message.contains('revision_conflict')
                ? 'تغيّر إصدار سؤال البنك. أعد فتح الإصدار الحالي قبل الحفظ.'
                : 'تعذر حفظ سؤال البنك. $message';
          });
        }
        return;
      }
    }
    if (mounted) Navigator.pop(context, question);
  }

  Future<void> _leave() async {
    if (_saving || _asking) return;
    _asking = true;
    final leave = await confirmDiscardExamEdits(context);
    _asking = false;
    if (mounted && leave) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Map<String, dynamic>>(
        canPop: !_saving && !_dirty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leave();
        },
        child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              appBar: AcademyAppBar(
                  title: Text(
                      widget.initial == null ? 'إضافة سؤال' : 'تحرير السؤال')),
              body: SafeArea(
                  child: AbsorbPointer(
                      absorbing: _saving,
                      child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            AcademyDropdownFormField<String>(
                              initialValue: _kind,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                  labelText: 'نوع السؤال'),
                              items: [
                                for (final e in examQuestionKinds.entries)
                                  DropdownMenuItem(
                                      value: e.key, child: Text(e.value))
                              ],
                              onChanged: (v) {
                                if (v != null) _change(() => _kind = v);
                              },
                            ),
                            TextField(
                                controller: _stem,
                                key: const Key('question-stem'),
                                minLines: 2,
                                maxLines: 6,
                                maxLength: 4000,
                                decoration: const InputDecoration(
                                    labelText: 'نص السؤال'),
                                onChanged: (_) => _change()),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: _points,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                    labelText: 'درجة السؤال'),
                                onChanged: (_) => _change()),
                            if (_kind == 'multiple_choice') ...[
                              for (var i = 0; i < _options.length; i++)
                                Row(key: ObjectKey(_options[i]), children: [
                                  Expanded(
                                      child: TextField(
                                          inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                          controller: _options[i],
                                          minLines: 1,
                                          maxLines: 4,
                                          decoration: InputDecoration(
                                              labelText: 'الخيار ${i + 1}'),
                                          onChanged: (_) => _change())),
                                  IconButton(
                                      tooltip: 'حذف الخيار ${i + 1}',
                                      onPressed: _options.length <= 2
                                          ? null
                                          : () {
                                              final removed = _options[i];
                                              _change(
                                                  () => _options.removeAt(i));
                                              WidgetsBinding.instance
                                                  .addPostFrameCallback(
                                                      (_) => removed.dispose());
                                            },
                                      icon: const Icon(
                                          Icons.remove_circle_outline)),
                                ]),
                              Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: TextButton.icon(
                                      onPressed: _options.length >= 8
                                          ? null
                                          : () => _change(() => _options
                                              .add(TextEditingController())),
                                      icon: const Icon(Icons.add),
                                      label: const Text('إضافة خيار'))),
                            ],
                            if (_hasRubric(_kind))
                              TextField(
                                  controller: _rubric,
                                  minLines: 2,
                                  maxLines: 6,
                                  maxLength: 4000,
                                  decoration: const InputDecoration(
                                      labelText: 'معيار التصحيح'),
                                  onChanged: (_) => _change()),
                            const SizedBox(height: 16),
                            Text('نواتج التعلم',
                                style: Theme.of(context).textTheme.titleMedium),
                            Wrap(spacing: 8, children: [
                              for (final code in _knownOutcomes)
                                FilterChip(
                                    label: Text(code),
                                    selected: _selected.contains(code),
                                    onSelected: (selected) => _change(() {
                                          if (selected) {
                                            _selected.add(code);
                                          } else {
                                            _selected.remove(code);
                                          }
                                        })),
                            ]),
                            Row(children: [
                              Expanded(
                                  child: TextField(
                                      inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                      controller: _newOutcome,
                                      textDirection: TextDirection.ltr,
                                      decoration: const InputDecoration(
                                          labelText: 'إضافة رمز ناتج تعلم',
                                          hintText: 'LO_1'),
                                      onChanged: (_) => _change(),
                                      onSubmitted: (_) => _addOutcome())),
                              IconButton(
                                  tooltip: 'ربط الناتج بالسؤال',
                                  onPressed: _addOutcome,
                                  icon: const Icon(Icons.add)),
                            ]),
                            ExpansionTile(
                                title: const Text('معرّف السؤال'),
                                children: [
                                  TextField(
                                      controller: _id,
                                      readOnly: widget.initial != null,
                                      textDirection: TextDirection.ltr,
                                      maxLength: 120,
                                      decoration: const InputDecoration(
                                          labelText: 'المعرّف'),
                                      onChanged: (_) => _change())
                                ]),
                          ]))),
              bottomNavigationBar: SafeArea(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_saving) const LinearProgressIndicator(),
                            if (_error != null)
                              Semantics(
                                  liveRegion: true,
                                  child: Text(_error!,
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error))),
                            FilledButton(
                                onPressed: _saving ? null : _finish,
                                child: Text(widget.persist == null
                                    ? 'تأكيد السؤال'
                                    : 'حفظ في البنك')),
                          ]))),
            )));
  }
}
