import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_premium_menu.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/learning/spaced_review.dart';
import '../../core/learning/review_policy.dart';
import '../../core/storage/local_store.dart';
import '../../core/notifications/local_reminders.dart';
import '../../core/notifications/notification_preferences.dart';
import '../../core/learning/study_planner.dart';

import '../../core/errors/academy_error_text.dart';

class SpacedReviewScreen extends StatefulWidget {
  const SpacedReviewScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<SpacedReviewScreen> createState() => _SpacedReviewScreenState();
}

class _SpacedReviewScreenState extends State<SpacedReviewScreen> {
  List<Map<String, dynamic>> questions = [];
  List<Map<String, dynamic>> states = [];
  List<Map<String, dynamic>> _allBank = [];
  String? _bankRaw;

  bool revealed = false;
  bool saving = false;
  String? error;
  String? _stateRaw;
  String? _policyRaw;
  double multiplier = ReviewPolicy.defaultMultiplier;
  bool policySaving = false;
  bool showArchived = false;
  String search = '';

  void _load() {
    try {
      _allBank = widget.store.readRecords('stage3_questions');
      _bankRaw = widget.store.read('stage3_questions');
      questions = _allBank
          .where((q) =>
              q['archived'] != true &&
              (q['field0']?.toString().trim().isNotEmpty ?? false) &&
              (q['field1']?.toString().trim().isNotEmpty ?? false))
          .toList();
      states = widget.store.readRecords(SpacedReview.key);
      _stateRaw = widget.store.read(SpacedReview.key);
      multiplier =
          ReviewPolicy.multiplier(widget.store.readRecords(ReviewPolicy.key));
      _policyRaw = widget.store.read(ReviewPolicy.key);
      error = null;
    } catch (e) {
      error =
          'تعذر قراءة سجلات المراجعة؛ لن تُستبدل البيانات: ${describeError(e)}';
    }
  }

  void _reload() {
    setState(_load);
  }

  Future<void> _savePolicy(double selected) async {
    if (policySaving || saving || error != null) return;
    setState(() => policySaving = true);
    try {
      final policy = ReviewPolicy.encode(selected, DateTime.now());
      await widget.store.writeRecordsBatch({
        ReviewPolicy.key: [policy]
      }, expectedRaw: {
        ReviewPolicy.key: _policyRaw
      });
      if (mounted) {
        setState(() {
          multiplier = selected;
          _policyRaw = widget.store.read(ReviewPolicy.key);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'لم تُحفظ سياسة الجدولة؛ قد تكون تغيرت في نافذة أخرى: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => policySaving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Shares the existing Stage 3 question bank, retaining every original ID.
  /// New cards are immediately available to study and remain exportable through
  /// the existing workspace backup mechanism.
  Future<void> _editCard([Map<String, dynamic>? original]) async {
    if (saving || policySaving || error != null) return;
    final prompt =
        TextEditingController(text: original?['field0']?.toString() ?? '');
    final answer =
        TextEditingController(text: original?['field1']?.toString() ?? '');
    final subject =
        TextEditingController(text: original?['field2']?.toString() ?? '');
    final explanation =
        TextEditingController(text: original?['field3']?.toString() ?? '');
    final form = GlobalKey<FormState>();
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [prompt, answer, subject, explanation],
              child: AlertDialog(
                title: Text(
                    original == null ? 'إنشاء بطاقة تعلم' : 'تعديل البطاقة'),
                content: SizedBox(
                    width: 540,
                    child: SingleChildScrollView(
                        child: Form(
                            key: form,
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextFormField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: prompt,
                                      maxLines: 2,
                                      decoration: const InputDecoration(
                                          labelText: 'السؤال *'),
                                      validator: (v) =>
                                          (v?.trim().isEmpty ?? true)
                                              ? 'اكتب السؤال'
                                              : null),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: answer,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                          labelText: 'الإجابة *'),
                                      validator: (v) =>
                                          (v?.trim().isEmpty ?? true)
                                              ? 'اكتب الإجابة'
                                              : null),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: subject,
                                      decoration: const InputDecoration(
                                          labelText: 'المادة / المجموعة')),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: explanation,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                          labelText: 'ملاحظات / مصدر المعرفة')),
                                ])))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        if (form.currentState?.validate() == true) {
                          Navigator.pop(dialog, true);
                        }
                      },
                      child: const Text('حفظ البطاقة')),
                ],
              )));
      if (accepted != true || !mounted) return;
      final now = DateTime.now();
      final item = <String, dynamic>{
        ...?original,
        'id': original?['id'] ?? 'review_${now.microsecondsSinceEpoch}',
        'title': prompt.text.trim(),
        'field0': prompt.text.trim(),
        'field1': answer.text.trim(),
        'field2': subject.text.trim(),
        'field3': explanation.text.trim(),
        'updatedAt': now.toUtc().toIso8601String(),
      };
      final next = _allBank.map((e) => Map<String, dynamic>.from(e)).toList();
      if (original == null) {
        next.insert(0, item);
      } else {
        final index = original['id'] == null
            ? _allBank.indexOf(original)
            : next.indexWhere((e) => e['id'] == original['id']);
        if (index < 0) {
          if (mounted) {
            setState(() => error = 'لم تعد البطاقة موجودة؛ حدّث الصفحة');
          }
          return;
        }
        next[index] = item;
      }
      setState(() => saving = true);
      try {
        await widget.store.writeRecordsBatch({'stage3_questions': next},
            expectedRaw: {'stage3_questions': _bankRaw});
        if (mounted) {
          setState(() {
            _allBank = next;
            _bankRaw = widget.store.read('stage3_questions');
            questions = next
                .where((q) =>
                    q['archived'] != true &&
                    (q['field0']?.toString().trim().isNotEmpty ?? false) &&
                    (q['field1']?.toString().trim().isNotEmpty ?? false))
                .toList();
            revealed = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() => error =
              'تعذر حفظ البطاقة بسبب تعارض أو خطأ: ${describeError(e)}');
        }
      } finally {
        if (mounted) setState(() => saving = false);
      }
    } finally {
      prompt.dispose();
      answer.dispose();
      subject.dispose();
      explanation.dispose();
    }
  }

  Future<void> _archiveCard(Map<String, dynamic> record) async {
    if (saving || policySaving || error != null) return;
    final archived = record['archived'] == true;
    final confirmed = await horizonShowDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
              title: Text(archived ? 'استعادة البطاقة' : 'أرشفة البطاقة'),
              content: const Text(
                  'تبقى بيانات الإجابة والمراجعات السابقة محفوظة، ولن تُعرض البطاقة المؤرشفة في جلسات المذاكرة.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: Text(archived ? 'استعادة' : 'أرشفة')),
              ],
            ));
    if (confirmed != true || !mounted) return;
    final next = _allBank.map((e) => Map<String, dynamic>.from(e)).toList();
    final index = record['id'] == null
        ? _allBank.indexOf(record)
        : next.indexWhere((e) => e['id'] == record['id']);
    if (index < 0) return;
    next[index] = {
      ...next[index],
      'archived': !archived,
      'updatedAt': DateTime.now().toUtc().toIso8601String()
    };
    setState(() => saving = true);
    try {
      await widget.store.writeRecordsBatch({'stage3_questions': next},
          expectedRaw: {'stage3_questions': _bankRaw});
      if (mounted) {
        setState(() {
          _allBank = next;
          _bankRaw = widget.store.read('stage3_questions');
          questions = next
              .where((q) =>
                  q['archived'] != true &&
                  (q['field0']?.toString().trim().isNotEmpty ?? false) &&
                  (q['field1']?.toString().trim().isNotEmpty ?? false))
              .toList();
          revealed = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'تعذر تغيير حالة البطاقة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _grade(Map<String, dynamic> question, int rating) async {
    if (saving) return;
    final id = SpacedReview.questionKey(question);
    final index = states.indexWhere((s) => s['id'] == id);
    final updated = SpacedReview.grade(
        questionId: id,
        previous: index < 0 ? null : states[index],
        rating: rating,
        now: DateTime.now(),
        intervalMultiplier: multiplier);
    final next = [...states];
    if (index < 0) {
      next.add(updated);
    } else {
      next[index] = updated;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.store.writeRecordsBatch({SpacedReview.key: next},
          expectedRaw: {SpacedReview.key: _stateRaw});
      _stateRaw = widget.store.read(SpacedReview.key);
      // The review reminder must follow the newly calculated due date.
      // Failure to schedule must not roll back a successfully saved review.
      if (LocalReminders.instance.supported) {
        try {
          final saved = widget.store.readRecords(StudyPlanner.settingsKey);
          final prefs = NotificationPreferences.normalize(
              saved.isEmpty ? null : saved.first);
          await LocalReminders.instance.syncReview(
              questions: questions, states: next, preferences: prefs);
        } catch (_) {
          // The user may have denied notification permission.
        }
      }
      if (!mounted) return;
      setState(() {
        states = next;
        revealed = false;
        saving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = 'فشل حفظ التقدم. حاول مرة أخرى.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final due = SpacedReview.dueQuestions(
        questions: questions, states: states, now: now);
    final stats = SpacedReview.progress(states, now);
    return Scaffold(
      appBar: AcademyAppBar(
          title: const Text('المراجعة المتباعدة'),
          bottom: const HorizonAppBarAccent(),
          actions: [
            IconButton(
                tooltip: 'تحديث من التخزين',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: saving || policySaving ? null : _reload),
            IconButton(
                tooltip: 'بطاقة جديدة',
                icon: const Icon(Icons.add_card_outlined),
                onPressed: saving || policySaving || error != null
                    ? null
                    : () => _editCard()),
          ]),
      body: HorizonListView
          .children(padding: const EdgeInsets.all(16), children: [
        if (error != null) HorizonPanel(child: Text(error!)),
        HorizonHero(
            title: 'المراجعة المتباعدة',
            subtitle: 'أسئلة مستحقة الآن: ${due.length} من ${questions.length}',
            icon: Icons.event_repeat_rounded),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: HorizonStatTile(
                  label: 'تمت مراجعتها',
                  value: '${stats['reviewed']}',
                  icon: Icons.task_alt_rounded)),
          const SizedBox(width: 12),
          Expanded(
              child: HorizonStatTile(
                  label: 'مؤجلة للمستقبل',
                  value: '${stats['scheduled']}',
                  icon: Icons.schedule_rounded)),
        ]),
        const SizedBox(height: 14),
        HorizonPanel(
            padding: EdgeInsets.zero,
            variant: HorizonPanelVariant.filled,
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ضبط سرعة المراجعة القادمة',
                          style: Theme.of(context).textTheme.titleMedium),
                      const Text(
                          '0.5 = مواعيد أقرب، 2 = أبعد. يؤثر هذا على التقييمات اللاحقة فقط.'),
                      Slider(
                          value: multiplier,
                          min: .5,
                          max: 2,
                          divisions: 6,
                          label: '${multiplier.toStringAsFixed(2)}×',
                          onChanged: saving || policySaving || error != null
                              ? null
                              : (v) => setState(() => multiplier = v),
                          onChangeEnd: saving || policySaving || error != null
                              ? null
                              : _savePolicy),
                      Text('المعامل الحالي: ${multiplier.toStringAsFixed(2)}×'
                          '${policySaving ? ' · جارٍ الحفظ' : ''}'),
                    ]))),
        const SizedBox(height: 14),
        if (questions.isEmpty)
          HorizonEmptyState(
              icon: Icons.style_outlined,
              title: 'لا توجد بطاقات قابلة للمراجعة',
              body: 'أنشئ سؤالاً وإجابة، وستبدأ الجدولة عند أول تقييم.',
              action: FilledButton.tonalIcon(
                  onPressed: saving || error != null ? null : () => _editCard(),
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('إضافة بطاقة الآن'))),
        if (questions.isNotEmpty && due.isEmpty)
          const HorizonEmptyState(
              icon: Icons.celebration_outlined,
              title: 'أحسنت! لا توجد أسئلة مستحقة حالياً.',
              body: 'ارجع لاحقاً عندما يحين موعد المراجعة التالية.'),
        if (due.isNotEmpty) ...[
          Text(due.first['field2']?.toString() ?? 'غير مصنف'),
          const SizedBox(height: 10),
          Text(due.first['field0'].toString(),
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          if (!revealed)
            FilledButton.icon(
                onPressed: () => setState(() => revealed = true),
                icon: const Icon(Icons.visibility),
                label: const Text('إظهار الإجابة')),
          if (revealed) ...[
            HorizonPanel(child: SelectableText(due.first['field1'].toString())),
            const Text(
                'اختر مدى تذكرك بنفسك؛ لا توجد مراجعة آلية لصحة الإجابة.'),
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(
                  onPressed: saving ? null : () => _grade(due.first, 0),
                  child: const Text('نسيت — غداً')),
              OutlinedButton(
                  onPressed: saving ? null : () => _grade(due.first, 1),
                  child: Text('صعب — ${(2 * multiplier).round()} يوم')),
              FilledButton(
                  onPressed: saving ? null : () => _grade(due.first, 2),
                  child: const Text('تذكرت')),
            ]),
          ],
        ],
        const Divider(height: 32),
        const HorizonSectionHeader(
            title: 'إدارة البطاقات', icon: Icons.library_books_outlined),
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                labelText: 'بحث في الأسئلة والمواد'),
            onChanged: (v) => setState(() => search = v.trim().toLowerCase())),
        SwitchListTile.adaptive(
            title: const Text('إظهار البطاقات المؤرشفة'),
            value: showArchived,
            onChanged: (v) => setState(() => showArchived = v)),
        for (final card in _allBank
            .where((q) =>
                (showArchived || q['archived'] != true) &&
                ('${q['field0'] ?? ''} ${q['field2'] ?? ''}')
                    .toLowerCase()
                    .contains(search))
            .take(75))
          HorizonListRow(
              title: Text(card['field0']?.toString() ?? ''),
              subtitle: Text(card['field2']?.toString() ?? 'غير مصنف'),
              trailing: PopupMenuButton<String>(
                  constraints: const BoxConstraints(
                      minWidth: 210, maxWidth: 350, maxHeight: 430),
                  position: PopupMenuPosition.under,
                  tooltip: 'إجراءات البطاقة',
                  onSelected: (v) =>
                      v == 'edit' ? _editCard(card) : _archiveCard(card),
                  itemBuilder: (_) => [
                        if (card['archived'] != true)
                          AcademyPremiumMenu.action<String>(
                              'edit', 'تعديل', Icons.edit_outlined),
                        AcademyPremiumMenu.action<String>(
                            'archive',
                            card['archived'] == true ? 'استعادة' : 'أرشفة',
                            card['archived'] == true
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined),
                      ])),
        const Divider(height: 24),
        const HorizonSectionHeader(
            title: 'مواعيد المراجعة القادمة', icon: Icons.event_note_outlined),
        for (final state in (states.toList()
              ..sort((a, b) => (a['nextDue']?.toString() ?? '')
                  .compareTo(b['nextDue']?.toString() ?? '')))
            .take(25))
          HorizonListRow(
              leading: const Icon(Icons.event),
              title: Text(questions
                      .where((q) => SpacedReview.questionKey(q) == state['id'])
                      .isEmpty
                  ? 'سؤال قديم غير موجود حالياً'
                  : questions
                      .firstWhere((q) =>
                          SpacedReview.questionKey(q) == state['id'])['field0']
                      .toString()),
              subtitle: Text(
                  'الموعد: ${state['nextDue']?.toString().split('T').first ?? 'غير محدد'} • التكرار: ${state['attempts'] ?? 0}')),
      ]),
    );
  }
}
