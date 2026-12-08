import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../core/academy/academy_exam_desk_cloud.dart';
import 'exam_question_editor.dart';

typedef _Row = Map<String, dynamic>;

class ExamQuestionBankScreen extends StatefulWidget {
  const ExamQuestionBankScreen({
    super.key,
    required this.cloud,
    required this.identity,
    required this.departmentId,
    required this.canEdit,
    this.picking = false,
  });

  final AcademyExamDeskCloud cloud;
  final ExamDeskIdentity identity;
  final String departmentId;
  final bool canEdit;
  final bool picking;

  @override
  State<ExamQuestionBankScreen> createState() => _ExamQuestionBankScreenState();
}

class _ExamQuestionBankScreenState extends State<ExamQuestionBankScreen> {
  final _query = TextEditingController();
  final _rows = <String, _Row>{};
  final _selected = <String, _Row>{};
  final _cursors = <String>{};
  String _search = '', _kind = '', _status = 'active';
  String? _next, _error;
  bool _busy = false, _retryAppend = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<_Row> _call(String action, _Row fields) => widget.cloud.staffCall(
        widget.identity,
        'academyExamQuestionBank',
        {'action': action, 'departmentId': widget.departmentId, ...fields},
      );

  _Row _entry(dynamic raw) {
    if (raw is! Map ||
        raw['question'] is! Map ||
        raw['revision'] is! int ||
        !const {'active', 'archived'}.contains(raw['status'])) {
      throw const FormatException('تعذر قراءة سجل السؤال.');
    }
    final question = Map<String, dynamic>.from(raw['question'] as Map);
    if (question['id'] is! String ||
        question['stem'] is! String ||
        !examQuestionKinds.containsKey(question['kind'])) {
      throw const FormatException('بيانات السؤال غير مكتملة.');
    }
    return {...Map<String, dynamic>.from(raw), 'question': question};
  }

  String _message(Object e) {
    final detail = e is FirebaseFunctionsException
        ? '${e.code} ${e.message}'
        : e.toString();
    if (detail.contains('revision') || detail.contains('aborted')) {
      return 'تغيّر أحد الأسئلة على الخادم. حدّث القائمة وراجع النسخة الحالية.';
    }
    if (detail.contains('inactive') || detail.contains('archived')) {
      return 'لم يعد أحد الأسئلة نشطًا. حدّث اختيارك قبل الإضافة.';
    }
    if (detail.contains('outcome')) {
      return 'اختر ناتج تعلم واحدًا على الأقل للسؤال.';
    }
    if (detail.contains('permission')) {
      return 'تعذّر التحقق من صلاحيتك في هذا القسم.';
    }
    if (detail.contains('unavailable')) {
      return 'تعذّر الاتصال ببنك القسم. أعد المحاولة.';
    }
    return 'تعذّر إتمام العملية. $detail';
  }

  Future<void> _load({bool append = false, bool clearSelection = false}) async {
    if (_busy || (append && _next == null)) return;
    final cursor = append ? _next : null;
    setState(() {
      _busy = true;
      _error = null;
      _retryAppend = append;
      if (!append) {
        _rows.clear();
        _cursors.clear();
        _next = null;
      }
      if (clearSelection) _selected.clear();
    });
    try {
      final data = await _call('list', {
        'status': _status,
        if (_kind.isNotEmpty) 'kind': _kind,
        if (_search.isNotEmpty) 'search': _search,
        if (cursor != null) 'cursor': cursor,
      });
      if (!mounted) return;
      final items = data['items'], after = data['nextCursor'];
      if (items is! List ||
          (after != null && (after is! String || _cursors.contains(after)))) {
        throw const FormatException('تعذر قراءة صفحة بنك الأسئلة.');
      }
      final page = items.map(_entry).toList();
      setState(() {
        for (final item in page) {
          final id = item['question']['id'] as String;
          _rows[id] = item;
          if (_selected[id] != null &&
              _selected[id]!['revision'] != item['revision']) {
            _selected.remove(id);
          }
        }
        _next = after as String?;
        if (after != null) _cursors.add(after);
      });
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notice(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _mutate(String action, _Row data, String message) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _entry(await _call(action, data));
      if (!mounted) return;
      _notice(message);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _message(e);
          _retryAppend = false;
        });
      }
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  bool _sameQuestion(_Row current, _Row expected) =>
      ['id', 'kind', 'stem', 'points', 'rubric']
          .every((k) => current[k] == expected[k]) &&
      ['options', 'outcomeIds']
          .every((k) => listEquals(current[k] as List?, expected[k] as List?));

  Future<void> _saveQuestion(_Row question, int revision) async {
    try {
      final saved = _entry(await _call(
          'save', {'question': question, 'expectedRevision': revision}));
      if (saved['revision'] != revision + 1 ||
          saved['status'] != 'active' ||
          !_sameQuestion(saved['question'] as _Row, question)) {
        throw const FormatException('تعذر تأكيد نسخة السؤال المحفوظة.');
      }
    } catch (error) {
      // Recover a lost acknowledgement without writing or replacing a concurrent edit.
      try {
        final current =
            _entry(await _call('get', {'questionId': question['id']}));
        if (current['revision'] == revision + 1 &&
            current['status'] == 'active' &&
            _sameQuestion(current['question'] as _Row, question)) {
          return;
        }
      } catch (_) {/* Keep the original save failure for the editor. */}
      throw StateError(_message(error));
    }
  }

  Future<void> _edit([_Row? item]) async {
    final original = item?['question'] as _Row?;
    final revision = item?['revision'] as int? ?? 0;
    final question = await editExamQuestion(context,
        initial: original,
        requireOutcome: true,
        persist: (question) => _saveQuestion(question, revision));
    if (!mounted || question == null) return;
    _notice('حُفظ السؤال في بنك القسم');
    await _load();
  }

  Future<void> _archive(_Row item) async {
    final archiving = item['status'] == 'active';
    final verb = archiving ? 'أرشفة' : 'استعادة';
    final confirm = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
          title: Text('$verb السؤال'),
          content: Text(item['question']['stem'] as String,
              maxLines: 5, overflow: TextOverflow.ellipsis),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('رجوع')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true), child: Text(verb)),
          ]),
    );
    if (!mounted || confirm != true) return;
    await _mutate(
        archiving ? 'archive' : 'restore',
        {
          'questionId': item['question']['id'],
          'expectedRevision': item['revision']
        },
        archiving ? 'أُرشف السؤال' : 'أُعيد السؤال إلى الأسئلة النشطة');
  }

  void _toggle(String id, _Row item) {
    if (_selected.containsKey(id)) {
      setState(() => _selected.remove(id));
    } else if (_selected.length < 100) {
      setState(() => _selected[id] = item);
    } else {
      _notice('الحد الأقصى لمجموعة الترشيح 100 سؤال.');
    }
  }

  Future<void> _insert({int? randomCount, Map<String, int>? quotas}) async {
    if (_selected.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ids = _selected.keys.toList();
      final data = await _call(
          quotas != null
              ? 'blueprintPick'
              : randomCount == null
                  ? 'pick'
                  : 'randomPick',
          {
            if (randomCount != null) 'count': randomCount,
            if (quotas != null) 'quotas': quotas,
            'rows': [
              for (final id in ids)
                {
                  'questionId': id,
                  'expectedRevision': _selected[id]!['revision']
                },
            ]
          });
      if (!mounted) return;
      final raw = data['items'];
      if (raw is! List ||
          raw.length !=
              (quotas?.values.fold<int>(0, (a, b) => a + b) ??
                  randomCount ??
                  ids.length)) {
        throw const FormatException('اختيار غير مكتمل.');
      }
      final questions = <_Row>[];
      final seen = <String>{};
      for (final value in raw) {
        final row = _entry(value);
        final id = row['question']['id'] as String;
        if (row['status'] != 'active' ||
            !seen.add(id) ||
            !_selected.containsKey(id) ||
            (randomCount == null &&
                quotas == null &&
                id != ids[questions.length]) ||
            row['revision'] != _selected[id]!['revision']) {
          throw const FormatException('تغيّر السؤال المحدد. حدّث الاختيار.');
        }
        questions.add(row['question'] as _Row);
      }
      if (quotas != null) {
        final actual = <String, int>{};
        for (final q in questions) {
          final k = q['kind'] as String;
          actual[k] = (actual[k] ?? 0) + 1;
        }
        if (actual.keys.any((k) => !quotas.containsKey(k)) ||
            quotas.entries.any((e) => (actual[e.key] ?? 0) != e.value)) {
          throw const FormatException('توزيع الأسئلة غير مطابق.');
        }
      }
      Navigator.of(context).pop(questions);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _message(e);
          _retryAppend = false;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseRandom() async {
    if (_busy || _selected.isEmpty) return;
    final count = await showDialog<int>(
        context: context,
        builder: (dialogContext) =>
            SimpleDialog(title: const Text('عدد الأسئلة العشوائية'), children: [
              for (var n = 1;
                  n <= (_selected.length > 20 ? 20 : _selected.length);
                  n++)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(dialogContext, n),
                    child: Text('$n من ${_selected.length}')),
            ]));
    if (mounted && count != null) await _insert(randomCount: count);
  }

  Future<void> _blueprint() async {
    const labels = {
      'multiple_choice': 'اختيار متعدد',
      'true_false': 'صح أو خطأ',
      'short_answer': 'إجابة قصيرة',
      'essay': 'مقالي',
      'practical': 'عملي'
    };
    final available = <String, int>{};
    for (final row in _selected.values) {
      final k = row['question']['kind'] as String;
      available[k] = (available[k] ?? 0) + 1;
    }
    final quotas = <String, int>{for (final k in available.keys) k: 0};
    final result = await showDialog<Map<String, int>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                    title: const Text('مخطط توزيع الأسئلة'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final k in labels.keys.where(available.containsKey))
                        Row(children: [
                          Expanded(
                              child:
                                  Text('${labels[k]} (${available[k]} متاح)')),
                          AcademyDropdown<int>(
                              value: quotas[k],
                              items: [
                                for (var n = 0;
                                    n <=
                                        (available[k]! > 20
                                            ? 20
                                            : available[k]!);
                                    n++)
                                  DropdownMenuItem(value: n, child: Text('$n'))
                              ],
                              onChanged: (v) =>
                                  update(() => quotas[k] = v ?? 0))
                        ]),
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: ((quotas.values
                                          .fold<int>(0, (a, b) => a + b) <
                                      1) ||
                                  (quotas.values.fold<int>(0, (a, b) => a + b) >
                                      20))
                              ? null
                              : () => Navigator.pop(
                                  ctx, Map<String, int>.from(quotas)),
                          child: const Text('معاينة التوزيع'))
                    ])));
    if (mounted && result != null) await _previewBlueprint(result, labels);
  }

  Future<void> _previewBlueprint(
      Map<String, int> quotas, Map<String, String> labels) async {
    if (_busy || _selected.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    Map<String, dynamic>? preview;
    try {
      final data = await _call('blueprintPreview', {
        'quotas': quotas,
        'rows': [
          for (final e in _selected.entries)
            {'questionId': e.key, 'expectedRevision': e.value['revision']}
        ],
      });
      final rows = data['distribution'];
      if (rows is! List || rows.length != labels.length) {
        throw const FormatException('معاينة غير مكتملة.');
      }
      final seen = <String>{};
      var total = 0;
      var feasible = true;
      for (final value in rows) {
        if (value is! Map) throw const FormatException('توزيع غير صالح.');
        final kind = value['kind'];
        final requested = value['requested'];
        final available = value['available'];
        final shortage = value['shortage'];
        if (kind is! String ||
            !labels.containsKey(kind) ||
            !seen.add(kind) ||
            requested is! int ||
            requested != (quotas[kind] ?? 0) ||
            available is! int ||
            available < 0 ||
            available > _selected.length ||
            shortage is! int ||
            shortage != (requested > available ? requested - available : 0)) {
          throw const FormatException('بيانات المعاينة غير متطابقة.');
        }
        total += requested;
        if (shortage > 0) feasible = false;
      }
      if (data['requested'] != total || data['feasible'] != feasible) {
        throw const FormatException('ملخص المعاينة غير متطابق.');
      }
      preview = Map<String, dynamic>.from(data);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _message(e);
          _retryAppend = false;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || preview == null) return;
    final checked = preview;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('معاينة مخطط الاختبار'),
              content: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    for (final row in checked['distribution'] as List)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                              '${labels[row['kind']]}: مطلوب ${row['requested']}، متاح ${row['available']}، نقص ${row['shortage']}')),
                    Text('الإجمالي المطلوب: ${checked['requested']}'),
                    if (checked['feasible'] != true)
                      const Text(
                          'لا يمكن تنفيذ التوزيع الحالي. عدّل الحصص أو الأسئلة المرشحة.'),
                  ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('رجوع')),
                FilledButton(
                    onPressed: checked['feasible'] == true
                        ? () => Navigator.pop(ctx, true)
                        : null,
                    child: const Text('تأكيد الاختيار والإدراج'))
              ],
            ));
    if (mounted && confirmed == true) await _insert(quotas: quotas);
  }

  void _applySearch() {
    if (_busy) return;
    _search = _query.text.trim();
    _load();
  }

  Widget _filters() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
            controller: _query,
            enabled: !_busy,
            maxLength: 100,
            decoration: InputDecoration(
                labelText: 'بحث في نص السؤال أو معرّفه أو ناتج التعلّم',
                suffixIcon: IconButton(
                    tooltip: 'بحث',
                    onPressed: _busy ? null : _applySearch,
                    icon: const Icon(Icons.search))),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _applySearch()),
        AcademyDropdownFormField<String>(
            initialValue: _kind,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'نوع السؤال'),
            items: [
              const DropdownMenuItem(value: '', child: Text('كل الأنواع')),
              for (final kind in examQuestionKinds.entries)
                DropdownMenuItem(value: kind.key, child: Text(kind.value)),
            ],
            onChanged: _busy
                ? null
                : (v) {
                    if (v != null) {
                      _kind = v;
                      _load();
                    }
                  }),
        if (!widget.picking)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Wrap(spacing: 8, children: [
                for (final state
                    in const {'active': 'نشطة', 'archived': 'مؤرشفة'}.entries)
                  ChoiceChip(
                      label: Text(state.value),
                      selected: state.key == _status,
                      onSelected: _busy
                          ? null
                          : (_) {
                              _status = state.key;
                              _load();
                            }),
              ])),
      ]);

  Widget _card(_Row row) {
    final q = row['question'] as _Row;
    final id = q['id'] as String;
    final outcomes = (q['outcomeIds'] as List?) ?? const [];
    return Card(
        child: ExpansionTile(
            key: ValueKey('$id-${row['revision']}'),
            leading: widget.picking
                ? Checkbox(
                    value: _selected.containsKey(id),
                    onChanged: _busy ? null : (_) => _toggle(id, row))
                : null,
            title: Text(q['stem'] as String,
                maxLines: 3, overflow: TextOverflow.ellipsis),
            subtitle: Text(
                '${examQuestionKinds[q['kind']]} • ${q['points']} درجة • الإصدار ${row['revision']}'),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
          SelectableText(q['stem'] as String),
          if (q['kind'] == 'multiple_choice')
            for (final option in q['options'] as List) Text('• $option'),
          if (q['rubric'] != null) Text('معيار التصحيح: ${q['rubric']}'),
          Text('نواتج التعلّم: ${outcomes.join('، ')}'),
          SelectableText('معرّف السؤال: $id'),
          if (!widget.picking && widget.canEdit)
            HorizonFlow(spacing: 8, children: [
              if (row['status'] == 'active')
                TextButton(
                    onPressed: _busy ? null : () => _edit(row),
                    child: const Text('تعديل')),
              TextButton(
                  onPressed: _busy ? null : () => _archive(row),
                  child: Text(row['status'] == 'active' ? 'أرشفة' : 'استعادة')),
            ]),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final items = _rows.values.toList(growable: false);
    return Scaffold(
      appBar: AcademyAppBar(
          title:
              Text(widget.picking ? 'اختيار أسئلة للورقة' : 'بنك أسئلة القسم'),
          actions: [
            IconButton(
                tooltip: 'تحديث القائمة',
                onPressed: _busy ? null : () => _load(clearSelection: true),
                icon: const Icon(Icons.refresh))
          ]),
      body: SafeArea(
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length + 2,
                      itemBuilder: (_, i) {
                        if (i == 0) {
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _filters(),
                                if (!widget.picking &&
                                    widget.canEdit &&
                                    _status == 'active')
                                  Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: FilledButton.icon(
                                          onPressed:
                                              _busy ? null : () => _edit(),
                                          icon: const Icon(Icons.add),
                                          label: const Text('سؤال جديد'))),
                                if (widget.picking && _selected.isNotEmpty)
                                  Wrap(spacing: 6, children: [
                                    for (final item in _selected.entries)
                                      InputChip(
                                          label: Text(
                                              item.value['question']['stem']
                                                  as String,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis),
                                          onDeleted: _busy
                                              ? null
                                              : () => _toggle(
                                                  item.key, item.value)),
                                  ]),
                                if (_busy) const LinearProgressIndicator(),
                                if (_error != null)
                                  Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(_error!,
                                            style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .error)),
                                        TextButton(
                                            onPressed: _busy
                                                ? null
                                                : () => _load(
                                                    append: _retryAppend,
                                                    clearSelection:
                                                        !_retryAppend),
                                            child: const Text(
                                                'إعادة تحميل القائمة')),
                                      ]),
                              ]);
                        }
                        if (i <= items.length) return _card(items[i - 1]);
                        if (_next != null) {
                          return TextButton(
                              onPressed:
                                  _busy ? null : () => _load(append: true),
                              child: const Text('عرض المزيد'));
                        }
                        if (!_busy && _error == null && items.isEmpty) {
                          return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Text('لا توجد أسئلة مطابقة.'));
                        }
                        return const SizedBox.shrink();
                      })))),
      bottomNavigationBar: widget.picking
          ? SafeArea(
              top: false,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                            onPressed: _busy ||
                                    _selected.isEmpty ||
                                    _selected.length > 20
                                ? null
                                : () => _insert(),
                            child: Text(
                                'إدراج الأسئلة المحددة (${_selected.length})')),
                        OutlinedButton.icon(
                            onPressed:
                                _busy || _selected.isEmpty ? null : _blueprint,
                            icon: const Icon(Icons.tune),
                            label: const Text('توزيع عشوائي حسب نوع السؤال')),
                        OutlinedButton.icon(
                            onPressed: _busy || _selected.isEmpty
                                ? null
                                : _chooseRandom,
                            icon: const Icon(Icons.shuffle),
                            label: const Text('إدراج اختيار عشوائي من المحدد')),
                      ])))
          : null,
    );
  }
}
