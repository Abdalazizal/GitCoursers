import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'institution_lab_screen.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/knowledge/code_snippets.dart';
import '../../core/labs/code_draft.dart';
import '../../core/labs/code_solutions.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/labs/lab_challenges.dart';
import '../../core/labs/lab_workflow.dart';
import '../../core/labs/submission_review.dart';
import '../../core/labs/terminal_log.dart';
import '../../core/labs/terminal_simulator.dart';
import '../../core/storage/local_store.dart';
import 'python_trace_screen.dart';
import 'science_lab_screen.dart';
import 'lab_overview_banner.dart';
import 'widgets/reference_network_preview.dart';
import '../../app/widgets/premium_stat_grid.dart';
import '../../app/widgets/reference_design_shell.dart';

import '../../core/errors/academy_error_text.dart';

/// Section 05 workspace: editor (write-only), terminal (local simulator),
/// training steps, challenges and submissions, teacher review, attempt log,
/// and the existing science lab. Steps and challenges are SAMPLE content and
/// are labelled as such in the UI.
const _draftsKey = 'labs_drafts_v1';
const _stepDoneKey = 'labs_step_done_v1';

const _sampleSteps = <Map<String, dynamic>>[
  {'id': 'lab05_step1', 'order': 0, 'title': 'راجع هدف المختبر'},
  {'id': 'lab05_step2', 'order': 1, 'title': 'نفّذ الأمر help في المحاكي'},
  {'id': 'lab05_step3', 'order': 2, 'title': 'اكتب حلك للتحدي الأول'},
];

const _sampleLabChallenges = <LabChallenge>[
  LabChallenge(
    id: 'lab05_ch1',
    title: 'اكتب دالة تجمع رقمين',
    scenario: 'لديك رقمان ويجب إرجاع مجموعهما بدقة.',
    level: 'beginner',
    hints: [
      'ابدأ بتعريف الدالة واسم المعاملين.',
      'استخدم return لإرجاع المجموع.'
    ],
    timeLimitMinutes: 10,
    acceptanceTests: [
      'تعيد الدالة 2 + 3 = 5',
      'تعيد الدالة 0 عند إدخال صفر وصفر',
      'تعمل مع الأرقام السالبة'
    ],
  ),
  LabChallenge(
    id: 'lab05_ch2',
    title: 'اكتب شرطاً يتحقق من عدد زوجي',
    scenario: 'أعطِ الدالة عدداً صحيحاً وأرجِع هل هو زوجي.',
    level: 'beginner',
    hints: ['استخدم باقي القسمة على 2.'],
    timeLimitMinutes: 15,
    acceptanceTests: ['يعيد true للعدد 4', 'يعيد false للعدد 7'],
  ),
  LabChallenge(
    id: 'lab05_ch3',
    title: 'ابحث عن عنصر في قائمة مرتبة',
    scenario: 'لديك قائمة مرتبة تصاعدياً ويجب تحديد موضع عنصر بسرعة.',
    level: 'advanced',
    hints: [
      'قسّم القائمة إلى نصفين في كل خطوة.',
      'توقف عند تساوي الحدين.',
      'تحقق من الحالة الفارغة.'
    ],
    timeLimitMinutes: 45,
    acceptanceTests: [
      'تجد العنصر الموجود',
      'تعيد -1 للعنصر الغائب',
      'تعمل مع قائمة فارغة'
    ],
  ),
];

/// Returns null when stored data cannot be read. Callers then disable writes so
/// corrupted records are never overwritten by an empty list.
List<Map<String, dynamic>>? _readOrNull(LocalStore store, String key) {
  try {
    return store.readRecords(key);
  } catch (_) {
    return null;
  }
}

const _readError = 'تعذر قراءة هذه البيانات، والكتابة معطّلة لحمايتها.';

class LabWorkspaceScreen extends StatelessWidget {
  const LabWorkspaceScreen(
      {super.key, required this.store, this.initialTab = 0});
  final LocalStore store;
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    const tabs = [
      Tab(text: 'المحرر'),
      Tab(text: 'الطرفية'),
      Tab(text: 'التدريب'),
      Tab(text: 'التحديات'),
      Tab(text: 'المراجعة'),
      Tab(text: 'السجل'),
      Tab(text: 'مختبر العلوم'),
    ];
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width >= 1060;
    // The reference deck can exceed the remaining editor height on short
    // laptop windows. Keep it behind a user-controlled disclosure panel.
    final shortScreen = size.height < 1080;
    return DefaultTabController(
      length: tabs.length,
      initialIndex: initialTab.clamp(0, tabs.length - 1),
      child: Scaffold(
        appBar: AcademyAppBar(
            title: const Text('المختبرات'),
            actions: [
              IconButton(
                  tooltip: 'المختبرات المؤسسية',
                  icon: const Icon(Icons.science),
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const InstitutionLabScreen())))
            ],
            bottom:
                isWide ? null : const TabBar(isScrollable: true, tabs: tabs)),
        body: Builder(builder: (inner) {
          final controller = DefaultTabController.of(inner);
          final content = TabBarView(children: [
            _EditorTab(store: store),
            _TerminalTab(store: store),
            _StepsTab(store: store),
            _ChallengesTab(store: store),
            _ReviewTab(store: store),
            _AttemptsTab(store: store),
            ScienceLabScreen(store: store),
          ]);
          return SafeArea(
              child: Column(children: [
            // Use a scroll-bounded disclosure on short windows and tablets.
            // No tall non-scrolling card is allowed to squeeze TabBarView.
            if (!isWide || shortScreen)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: OutlinedButton.icon(
                  key: const ValueKey('labs-responsive-analytics'),
                  icon: const Icon(Icons.insights_outlined),
                  label: const Text('مؤشرات المختبر والتحكم في العرض'),
                  onPressed: () => _showMetricsSheet(inner, controller),
                ),
              )
            else ...[_metricsDeck(controller), _visualOptions()],
            Expanded(
                child: isWide
                    ? AnimatedBuilder(
                        animation: controller,
                        builder: (context, _) => Row(children: [
                              NavigationRail(
                                scrollable: true,
                                extended:
                                    MediaQuery.sizeOf(context).width > 1320,
                                selectedIndex: controller.index,
                                onDestinationSelected: controller.animateTo,
                                labelType:
                                    MediaQuery.sizeOf(context).width > 1320
                                        ? NavigationRailLabelType.none
                                        : NavigationRailLabelType.all,
                                destinations: const [
                                  NavigationRailDestination(
                                      icon: Icon(Icons.code),
                                      label: Text('المحرر')),
                                  NavigationRailDestination(
                                      icon: Icon(Icons.terminal),
                                      label: Text('الطرفية')),
                                  NavigationRailDestination(
                                      icon: Icon(Icons.playlist_add_check),
                                      label: Text('التدريب')),
                                  NavigationRailDestination(
                                      icon: Icon(Icons.emoji_events_outlined),
                                      label: Text('التحديات')),
                                  NavigationRailDestination(
                                      icon: Icon(Icons.rate_review_outlined),
                                      label: Text('المراجعة')),
                                  NavigationRailDestination(
                                      icon: Icon(Icons.history),
                                      label: Text('السجل')),
                                  NavigationRailDestination(
                                      icon: Icon(Icons.science_outlined),
                                      label: Text('العلوم')),
                                ],
                              ),
                              const VerticalDivider(width: 1),
                              Expanded(
                                  child: controller.index == 0 &&
                                          MediaQuery.sizeOf(context).width >=
                                              1350
                                      ? Row(children: [
                                          const SizedBox(
                                              width: 348,
                                              child: SingleChildScrollView(
                                                  padding: EdgeInsets.fromLTRB(
                                                      8, 5, 8, 16),
                                                  child:
                                                      ReferenceNetworkPreview())),
                                          const VerticalDivider(width: 1),
                                          Expanded(child: content),
                                        ])
                                      : content),
                            ]))
                    : content),
          ]));
        }),
      ),
    );
  }

  Future<void> _showMetricsSheet(
      BuildContext context, TabController controller) async {
    // A modal scroll surface keeps tall analytics out of the editor's Column.
    // Expanding them inline caused striped RenderFlex overflows on short laptops.
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .76,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _metricsDeck(controller),
            _visualOptions(),
          ]),
        ),
      ),
    );
  }

  Widget _visualOptions() => DashboardVisualScope(
      store: store,
      scope: 'labs',
      title: 'مظهر مساحة المختبر',
      builder: (context, options) => options.showCharts
          ? LabOverviewBanner(store: store)
          : const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                  'مؤشرات المختبر مخفية حسب تفضيلاتك؛ المحاولات محفوظة.')));

  Widget _metricsDeck(TabController controller) => AnimatedBuilder(
      animation: Listenable.merge([controller, store.revision]),
      builder: (context, _) {
        final attempts = _readOrNull(store, LabWorkflow.attemptsKey);
        final submissions = _readOrNull(store, LabWorkflow.submissionsKey);
        final reviewed = submissions
                ?.where((row) =>
                    row['state'] == 'approved' ||
                    row['state'] == 'needs_revision')
                .length ??
            0;
        final pending = submissions
                ?.where((row) => row['state'] == LabWorkflow.pendingReview)
                .length ??
            0;
        return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(children: [
              if (attempts == null || submissions == null)
                const HorizonNotice(
                    icon: Icons.warning_amber_outlined,
                    title:
                        'تعذرت قراءة بعض إحصاءات المختبر؛ لم تُعدّل السجلات.',
                    isError: true),
              ReferenceHeroDeck(
                title: 'مختبرات التطبيق العملية',
                subtitle: 'محرر ومحاكي وتحديات ومحاولات من سجلات جهازك.',
                icon: Icons.science_outlined,
                compact: true,
                metrics: attempts == null || submissions == null
                    ? const []
                    : [
                        PremiumStat(
                            label: 'التحديات النموذجية',
                            count: _sampleLabChallenges.length,
                            icon: Icons.emoji_events_outlined),
                        PremiumStat(
                            label: 'المحاولات',
                            count: attempts.length,
                            icon: Icons.history_rounded),
                        PremiumStat(
                            label: 'بانتظار المراجعة',
                            count: pending,
                            icon: Icons.pending_actions_outlined),
                        PremiumStat(
                            label: 'مراجعات مكتملة',
                            count: reviewed,
                            icon: Icons.verified_outlined),
                      ],
                actions: [
                  ReferenceQuickAction(
                      label: 'المحرر',
                      icon: Icons.code,
                      onTap: () => controller.animateTo(0),
                      selected: controller.index == 0),
                  ReferenceQuickAction(
                      label: 'التحديات',
                      icon: Icons.emoji_events_outlined,
                      onTap: () => controller.animateTo(3),
                      selected: controller.index == 3),
                  ReferenceQuickAction(
                      label: 'السجل',
                      icon: Icons.history,
                      onTap: () => controller.animateTo(5),
                      selected: controller.index == 5),
                ],
              ),
            ]));
      });
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class _EditorTab extends StatefulWidget {
  const _EditorTab({required this.store});
  final LocalStore store;
  @override
  State<_EditorTab> createState() => _EditorTabState();
}

class _EditorTabState extends State<_EditorTab> {
  final controller = TextEditingController();
  final solutionTitle = TextEditingController();
  String language = 'dart';
  String? openSolutionId;
  bool showArchived = false;
  bool showBackups = false;
  static const _previewChars = 5000;

  @override
  void initState() {
    super.initState();
    final rows = _readOrNull(widget.store, _draftsKey);
    if (rows != null && rows.isNotEmpty) {
      controller.text = rows.last['text']?.toString() ?? '';
      language = rows.last['language']?.toString() ?? 'dart';
    }
  }

  @override
  void dispose() {
    controller.dispose();
    solutionTitle.dispose();
    super.dispose();
  }

  Future<void> _saveSolution() async {
    final existing = _readOrNull(widget.store, CodeSolutions.key);
    if (existing == null) return _snack(context, _readError);
    try {
      final now = DateTime.now();
      final row = CodeSolutions.create(
          id: 'sol_${now.microsecondsSinceEpoch}',
          title: solutionTitle.text,
          language: language,
          text: controller.text,
          at: now);
      await widget.store
          .writeRecords(CodeSolutions.key, CodeSolutions.add(existing, row));
      solutionTitle.clear();
      openSolutionId = row['id'] as String;
      if (mounted) {
        setState(() {});
        _snack(context, 'حُفظ الحل في القائمة (لم يُشغَّل).');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر حفظ الحل: ${describeError(error)}');
    }
  }

  Future<void> _archiveSolution(String id) async {
    final existing = _readOrNull(widget.store, CodeSolutions.key);
    if (existing == null) return _snack(context, _readError);
    try {
      await widget.store
          .writeRecords(CodeSolutions.key, CodeSolutions.archive(existing, id));
      if (mounted) {
        if (openSolutionId == id) openSolutionId = null;
        setState(() {});
        _snack(context, 'أُرشف الحل ولم يُحذف.');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر الأرشفة: ${describeError(error)}');
    }
  }

  Future<void> _deleteSolutionForever(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف نهائي؟'),
        content: const Text('سيُحذف هذا الحل من الجهاز ولا يمكن استرجاعه.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حذف نهائي')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final existing = _readOrNull(widget.store, CodeSolutions.key);
    final backups = _readOrNull(widget.store, CodeSolutions.backupKey);
    if (existing == null || backups == null) return _snack(context, _readError);
    try {
      final out = CodeSolutions.removeWithBackup(existing, backups, id,
          at: DateTime.now());
      await widget.store.writeRecords(CodeSolutions.backupKey, out.backups);
      await widget.store.writeRecords(CodeSolutions.key, out.rows);
      if (mounted) {
        if (openSolutionId == id) openSolutionId = null;
        setState(() {});
        _snack(context, 'حُذف الحل نهائياً، وحُفظت نسخة احتياطية منه.');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر الحذف: ${describeError(error)}');
    }
  }

  Future<void> _restoreBackup(String id) async {
    final rows = _readOrNull(widget.store, CodeSolutions.key);
    final backups = _readOrNull(widget.store, CodeSolutions.backupKey);
    if (rows == null || backups == null) return _snack(context, _readError);
    try {
      final out = CodeSolutions.restoreBackup(rows, backups, id);
      await widget.store.writeRecords(CodeSolutions.key, out.rows);
      await widget.store.writeRecords(CodeSolutions.backupKey, out.backups);
      if (mounted) {
        setState(() {});
        _snack(context, 'استُعيد الحل إلى القائمة النشطة.');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر الاستعادة: ${describeError(error)}');
    }
  }

  Future<void> _restoreSolution(String id) async {
    final existing = _readOrNull(widget.store, CodeSolutions.key);
    if (existing == null) return _snack(context, _readError);
    try {
      await widget.store.writeRecords(
          CodeSolutions.key, CodeSolutions.unarchive(existing, id));
      if (mounted) {
        setState(() {});
        _snack(context, 'استُرجع الحل إلى القائمة.');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر الاسترجاع: ${describeError(error)}');
    }
  }

  void _loadSolution(Map<String, dynamic> row) => setState(() {
        controller.text = row['text'] as String;
        language = row['language'] as String;
        openSolutionId = row['id'] as String;
      });

  Future<void> _updateSolution() async {
    final existing = _readOrNull(widget.store, CodeSolutions.key);
    final id = openSolutionId;
    if (existing == null) return _snack(context, _readError);
    if (id == null) return _snack(context, 'افتح حلاً من القائمة أولاً.');
    try {
      final next = CodeSolutions.update(existing,
          id: id,
          language: language,
          text: controller.text,
          at: DateTime.now());
      await widget.store.writeRecords(CodeSolutions.key, next);
      if (mounted) {
        setState(() {});
        _snack(context, 'حُفظ التعديل على الحل (لم يُشغَّل).');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر حفظ التعديل: ${describeError(error)}');
    }
  }

  TextStyle? _tokenStyle(CodeTokenKind kind, BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (kind) {
      CodeTokenKind.keyword =>
        TextStyle(color: scheme.primary, fontWeight: FontWeight.bold),
      CodeTokenKind.string => TextStyle(color: scheme.tertiary),
      CodeTokenKind.comment =>
        TextStyle(color: scheme.outline, fontStyle: FontStyle.italic),
      CodeTokenKind.number => TextStyle(color: scheme.secondary),
      CodeTokenKind.plain => null,
    };
  }

  Widget _preview() {
    final code = controller.text;
    if (code.trim().isEmpty) {
      return const Text('المعاينة الملوّنة تظهر بعد كتابة الكود.');
    }
    final shown =
        code.length > _previewChars ? code.substring(0, _previewChars) : code;
    final tokens = CodeHighlight.tokenize(shown, language);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('معاينة ملوّنة (للقراءة فقط):'),
      SelectableText.rich(TextSpan(children: [
        for (final t in tokens)
          TextSpan(text: t.text, style: _tokenStyle(t.kind, context)),
      ])),
      if (shown.length < code.length)
        Text('المعاينة تعرض أول $_previewChars حرفاً فقط.'),
    ]);
  }

  Future<void> _save() async {
    final rows = _readOrNull(widget.store, _draftsKey);
    if (rows == null) return _snack(context, _readError);
    try {
      final now = DateTime.now();
      final next = [...rows];
      if (rows.isEmpty) {
        next.add(CodeDraft.create(
            id: 'draft_${now.microsecondsSinceEpoch}',
            language: language,
            text: controller.text,
            at: now));
      } else {
        final last = rows.last;
        next[next.length - 1] = CodeDraft.save(last, controller.text,
            expectedRevision: last['revision'] as int, at: now);
      }
      await widget.store.writeRecords(_draftsKey, next);
      if (mounted) {
        _snack(context, 'تم حفظ المسودة (للكتابة فقط، لا يُشغَّل الكود).');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر الحفظ: ${describeError(error)}');
    }
  }

  void _openTrace() {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => PythonTraceScreen(initialCode: controller.text)));
  }

  @override
  Widget build(BuildContext context) {
    return HorizonListView
        .children(padding: const EdgeInsets.all(16), children: [
      const Text(
          'محرر الأكواد: كتابة فقط. لا يُشغَّل الكود على الجهاز أو على أي خادم.'),
      const SizedBox(height: 12),
      AcademySelectField<String>(
          label: 'لغة البرمجة',
          icon: Icons.code_rounded,
          value: language,
          options: {for (final l in CodeDraft.languages) l: l},
          onChanged: (value) => setState(() => language = value ?? 'dart')),
      TextField(
        controller: controller,
        maxLines: null,
        minLines: 10,
        maxLength: CodeDraft.maxChars,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
            labelText: 'المسودة', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 8),
      FilledButton(onPressed: _save, child: const Text('حفظ المسودة')),
      const SizedBox(height: 16),
      _preview(),
      const SizedBox(height: 16),
      TextField(
        controller: solutionTitle,
        maxLength: CodeSolutions.maxTitleChars,
        decoration: const InputDecoration(
            labelText: 'عنوان الحل', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 8),
      FilledButton.tonal(
          onPressed: _saveSolution, child: const Text('حفظ كحل')),
      if (openSolutionId != null)
        FilledButton.tonal(
            onPressed: _updateSolution,
            child: const Text('حفظ التعديل على الحل المفتوح')),
      Builder(builder: (context) {
        final rows = _readOrNull(widget.store, CodeSolutions.key);
        final backups = _readOrNull(widget.store, CodeSolutions.backupKey);
        if (rows == null || backups == null) return const Text(_readError);
        final items = showBackups
            ? CodeSolutions.backupsNewestFirst(backups)
            : CodeSolutions.newestFirst(rows)
                .where((r) => (r['archived'] == true) == showArchived)
                .toList();
        final heading = showBackups
            ? 'النسخ الاحتياطية'
            : (showArchived ? 'الحلول المؤرشفة' : 'الحلول المحفوظة');
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('$heading (${items.length}):'),
                FilterChip(
                  label: const Text('عرض المؤرشفة'),
                  selected: showArchived && !showBackups,
                  onSelected: (v) => setState(() {
                    showBackups = false;
                    showArchived = v;
                  }),
                ),
                FilterChip(
                  label: const Text('النسخ الاحتياطية'),
                  selected: showBackups,
                  onSelected: (v) => setState(() => showBackups = v),
                ),
              ]),
          if (items.isEmpty)
            Text(showBackups
                ? 'لا توجد نسخ احتياطية.'
                : (showArchived
                    ? 'لا توجد حلول مؤرشفة.'
                    : 'لا توجد حلول محفوظة بعد.')),
          for (final row in items)
            if (showBackups)
              ListTile(
                title: Text(row['title']?.toString() ?? ''),
                subtitle: Text('نسخة احتياطية · ${row['backedUpAt']}'),
                trailing: IconButton(
                  icon: const Icon(Icons.restore),
                  tooltip: 'استعادة',
                  onPressed: () => _restoreBackup(row['id'] as String),
                ),
              )
            else
              ListTile(
                title: Text(row['title']?.toString() ?? ''),
                subtitle: Text('${row['language']} · اضغط لفتحه في المحرر'),
                onTap: () => _loadSolution(row),
                trailing: showArchived
                    ? Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          icon: const Icon(Icons.unarchive_outlined),
                          tooltip: 'استرجاع',
                          onPressed: () =>
                              _restoreSolution(row['id'] as String),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_forever_outlined),
                          tooltip: 'حذف نهائي',
                          onPressed: () =>
                              _deleteSolutionForever(row['id'] as String),
                        ),
                      ])
                    : IconButton(
                        icon: const Icon(Icons.archive_outlined),
                        tooltip: 'أرشفة',
                        onPressed: () => _archiveSolution(row['id'] as String),
                      ),
              ),
        ]);
      }),
      const SizedBox(height: 16),
      const Text(
          'التتبّع متاح للغة Python فقط، ويعمل على نص المحرر الحالي دون حفظه.'),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: language == 'python' ? _openTrace : null,
        child: const Text('تتبّع خطوة بخطوة'),
      ),
    ]);
  }
}

class _TerminalTab extends StatefulWidget {
  const _TerminalTab({required this.store});
  final LocalStore store;
  @override
  State<_TerminalTab> createState() => _TerminalTabState();
}

class _TerminalTabState extends State<_TerminalTab> {
  final input = TextEditingController();
  final lines = <String>[];
  late final TerminalSession session = TerminalSession(
    stepTitles: [for (final s in _sampleSteps) s['title'] as String],
    completedSteps: () =>
        (_readOrNull(widget.store, _stepDoneKey) ?? const []).length,
  );

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _saveLog() async {
    final rows = _readOrNull(widget.store, TerminalLog.key);
    if (rows == null) return _snack(context, _readError);
    try {
      final now = DateTime.now();
      final row = TerminalLog.create(
          id: 'log_${now.microsecondsSinceEpoch}', lines: lines, at: now);
      await widget.store
          .writeRecords(TerminalLog.key, TerminalLog.add(rows, row));
      if (mounted) {
        setState(() {});
        _snack(context, 'حُفظ ناتج الطرفية (${lines.length} سطراً).');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر حفظ الناتج: ${describeError(error)}');
    }
  }

  void _run() {
    final command = input.text;
    final output = session.run(command);
    setState(() {
      if (command.trim().toLowerCase() == 'clear') {
        lines.clear();
      } else if (command.trim().isNotEmpty) {
        lines.add('> ${command.trim()}');
        if (output.isNotEmpty) lines.add(output);
      }
      input.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        Expanded(
            child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          color: Colors.black87,
          child: HorizonListView.children(children: [
            for (final line in lines)
              Text(line,
                  style: const TextStyle(
                      color: Colors.greenAccent, fontFamily: 'monospace')),
          ]),
        )),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: TextField(
            controller: input,
            maxLength: TerminalSimulator.maxInputChars,
            decoration: const InputDecoration(labelText: 'أمر (help للبدء)'),
            onSubmitted: (_) => _run(),
          )),
          const SizedBox(width: 8),
          FilledButton(onPressed: _run, child: const Text('تنفيذ المحاكي')),
        ]),
        Text('محاكٍ محلي تعليمي: لا ينفذ أوامر حقيقية. المتبقي في الجلسة: '
            '${session.commandsLeft} من ${TerminalSession.maxCommands} أمر.'),
        OutlinedButton(
          onPressed: _saveLog,
          child: Text(
              'حفظ الناتج (المحفوظ: ${(_readOrNull(widget.store, TerminalLog.key) ?? const []).length})'),
        ),
      ]),
    );
  }
}

class _StepsTab extends StatefulWidget {
  const _StepsTab({required this.store});
  final LocalStore store;
  @override
  State<_StepsTab> createState() => _StepsTabState();
}

class _StepsTabState extends State<_StepsTab> {
  Set<String> _done() {
    final rows = _readOrNull(widget.store, _stepDoneKey) ??
        const <Map<String, dynamic>>[];
    return {for (final row in rows) row['id'].toString()};
  }

  Future<void> _toggle(String id, bool value) async {
    final done = _done();
    value ? done.add(id) : done.remove(id);
    if (_readOrNull(widget.store, _stepDoneKey) == null) {
      if (mounted) _snack(context, _readError);
      return;
    }
    await widget.store.writeRecords(_stepDoneKey, [
      for (final d in done) {'id': d}
    ]);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final done = _done();
    final next = LabWorkflow.nextStep(_sampleSteps, done);
    return HorizonListView.children(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('بيانات تجريبية: خطوات التدريب هنا عينة لتجربة الشاشة.'),
          const SizedBox(height: 8),
          Text(next == null
              ? 'أكملت كل الخطوات.'
              : 'الخطوة التالية: ${next['title']}'),
          for (final step in _sampleSteps)
            CheckboxListTile(
              value: done.contains(step['id']),
              title: Text(step['title'] as String),
              onChanged: (value) =>
                  _toggle(step['id'] as String, value ?? false),
            ),
        ]);
  }
}

class _ChallengesTab extends StatefulWidget {
  const _ChallengesTab({required this.store});
  final LocalStore store;
  @override
  State<_ChallengesTab> createState() => _ChallengesTabState();
}

class _ChallengesTabState extends State<_ChallengesTab> {
  String? selected;
  String level = 'all';
  String query = '';
  int revealed = 0;
  final checks = <int>{};
  final search = TextEditingController();
  final answer = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    answer.dispose();
    super.dispose();
  }

  LabChallenge? get _current {
    for (final c in _sampleLabChallenges) {
      if (c.id == selected) return c;
    }
    return null;
  }

  void _select(String id) {
    final rows = _readOrNull(widget.store, LabChallenges.progressKey) ??
        const <Map<String, dynamic>>[];
    final saved = LabChallenges.progressFor(rows, id);
    setState(() {
      selected = id;
      revealed = (saved?['revealed'] as int?) ?? 0;
      checks
        ..clear()
        ..addAll(saved == null
            ? const <int>[]
            : (saved['checked'] as List).cast<int>());
    });
  }

  Future<void> _persist() async {
    final current = _current;
    if (current == null) return;
    final rows = _readOrNull(widget.store, LabChallenges.progressKey);
    if (rows == null) return _snack(context, _readError);
    try {
      final row = LabChallenges.progressRow(
          challenge: current,
          checked: checks,
          revealed: revealed,
          at: DateTime.now());
      await widget.store.writeRecords(
          LabChallenges.progressKey, LabChallenges.saveProgress(rows, row));
    } catch (error) {
      if (mounted) _snack(context, 'تعذر حفظ التقدم: ${describeError(error)}');
    }
  }

  Future<void> _submit() async {
    final existing = _readOrNull(widget.store, LabWorkflow.submissionsKey);
    if (existing == null) return _snack(context, _readError);
    if (selected == null) return _snack(context, 'اختر تحدياً أولاً.');
    try {
      final now = DateTime.now();
      final row = LabWorkflow.createSubmission(
          id: 'sub_${now.microsecondsSinceEpoch}',
          challengeId: selected!,
          text: answer.text,
          at: now);
      final next = LabWorkflow.addSubmission(existing, row);
      await widget.store.writeRecords(LabWorkflow.submissionsKey, next);
      answer.clear();
      if (mounted) {
        setState(() {});
        _snack(context, 'أُرسل الحل وهو بانتظار مراجعة المعلم.');
      }
    } catch (error) {
      if (mounted) _snack(context, 'تعذر الإرسال: ${describeError(error)}');
    }
  }

  List<Widget> _detail(LabChallenge current) {
    final hint = LabChallenges.hintAt(current, revealed);
    final explain = LabChallenges.explain(current, checks);
    return [
      const Divider(),
      Text('السيناريو: ${current.scenario}'),
      Text(
          'الوقت المقترح: ${current.timeLimitMinutes} دقيقة (إرشادي ولا يُفرض).'),
      for (var i = 0; i < revealed; i++)
        Text('تلميح ${i + 1}: ${current.hints[i]}'),
      OutlinedButton(
        onPressed: hint == null
            ? null
            : () {
                setState(() => revealed++);
                _persist();
              },
        child: Text(hint == null
            ? 'لا تلميحات إضافية'
            : 'أظهر التلميح ${revealed + 1} من ${current.hints.length}'),
      ),
      const Text('اختبارات القبول (ضع علامة على ما تحقق منه بنفسك):'),
      for (var i = 0; i < current.acceptanceTests.length; i++)
        CheckboxListTile(
          value: checks.contains(i),
          title: Text(current.acceptanceTests[i]),
          onChanged: (v) {
            setState(() {
              if (v == true) {
                checks.add(i);
              } else {
                checks.remove(i);
              }
            });
            _persist();
          },
        ),
      Text(explain.text),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final mine = _readOrNull(widget.store, LabWorkflow.submissionsKey) ??
        const <Map<String, dynamic>>[];
    final visible = LabChallenges.filter(_sampleLabChallenges,
        level: level == 'all' ? null : level, query: query);
    final current = _current;
    return HorizonListView.children(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('بيانات تجريبية: التحديات هنا عينة لتجربة الشاشة.'),
          TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: search,
            onChanged: (v) => setState(() => query = v),
            decoration: const InputDecoration(
              labelText: 'ابحث في التحديات',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceChip(
              label: const Text('الكل'),
              selected: level == 'all',
              onSelected: (_) => setState(() => level = 'all'),
            ),
            for (final e in LabChallenges.levels.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: level == e.key,
                onSelected: (_) => setState(() => level = e.key),
              ),
          ]),
          Text('عدد النتائج: ${visible.length}'),
          if (visible.isEmpty)
            const HorizonInlineEmpty(
                'لا توجد تحديات تطابق البحث أو المستوى. جرّب كلمة أخرى أو اختر «الكل».'),
          // RadioGroup owns selection for all radios, preserving one-choice UX.
          RadioGroup<String>(
            groupValue: selected,
            onChanged: (value) {
              if (value != null) _select(value);
            },
            child: Column(children: [
              for (final c in visible)
                RadioListTile<String>(
                  value: c.id,
                  title: Text(c.title),
                  subtitle: Text(
                      '${LabChallenges.levels[c.level]} · ${c.timeLimitMinutes} دقيقة مقترحة'),
                ),
            ]),
          ),
          if (current != null) ..._detail(current),
          const Divider(),
          TextField(
            controller: answer,
            maxLines: null,
            minLines: 4,
            maxLength: LabWorkflow.maxSubmissionChars,
            decoration: const InputDecoration(
                labelText: 'حلك', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          FilledButton(
              onPressed: _submit, child: const Text('إرسال الحل للمراجعة')),
          const Divider(),
          Text('حلولي (${mine.length}):'),
          for (final row in mine.reversed)
            HorizonListRow(
                title: Text(row['challengeId']?.toString() ?? ''),
                subtitle: Text(_stateLabel(row['state']?.toString() ?? ''))),
        ]);
  }
}

String _stateLabel(String state) {
  switch (state) {
    case 'pending_review':
      return 'بانتظار مراجعة المعلم';
    case 'approved':
      return 'موافق عليه من المعلم';
    case 'needs_revision':
      return 'يحتاج تعديلاً';
    default:
      return state;
  }
}

class _ReviewTab extends StatefulWidget {
  const _ReviewTab({required this.store});
  final LocalStore store;
  @override
  State<_ReviewTab> createState() => _ReviewTabState();
}

class _ReviewTabState extends State<_ReviewTab> {
  final reviewer = TextEditingController();

  @override
  void dispose() {
    reviewer.dispose();
    super.dispose();
  }

  Future<void> _decide(
      Map<String, dynamic> row, String decision, String note) async {
    final rows = _readOrNull(widget.store, LabWorkflow.submissionsKey);
    if (rows == null) return _snack(context, _readError);
    try {
      final reviewed = SubmissionReview.decide(row,
          decision: decision,
          reviewerId: reviewer.text,
          note: note,
          at: DateTime.now());
      final next = [for (final r in rows) r['id'] == row['id'] ? reviewed : r];
      await widget.store.writeRecords(LabWorkflow.submissionsKey, next);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) _snack(context, 'تعذر الحفظ: ${describeError(error)}');
    }
  }

  Future<void> _askNote(Map<String, dynamic> row) async {
    final noteController = TextEditingController();
    final note = await horizonShowDialog<String>(
      context: context,
      builder: (ctx) => DiscardChangesGuard(
          controllers: [noteController],
          child: AlertDialog(
            title: const Text('ملاحظة التعديل'),
            content: TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.long)
                ],
                controller: noteController,
                maxLines: 4,
                decoration:
                    const InputDecoration(labelText: 'ما الذي يحتاج تعديلاً؟')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إلغاء')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, noteController.text),
                  child: const Text('حفظ')),
            ],
          )),
    );
    noteController.dispose();
    if (note != null) await _decide(row, 'needs_revision', note);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _readOrNull(widget.store, LabWorkflow.submissionsKey);
    final pending = [
      for (final r in rows ?? const <Map<String, dynamic>>[])
        if (r['state'] == 'pending_review') r
    ];
    return HorizonListView.children(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: reviewer,
              decoration:
                  const InputDecoration(labelText: 'معرّف المراجع (المعلم)')),
          const SizedBox(height: 8),
          if (rows == null) const Text(_readError),
          if (rows != null && pending.isEmpty)
            const HorizonInlineEmpty('لا توجد حلول بانتظار المراجعة.'),
          for (final row in pending)
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(row['text']?.toString() ?? ''),
                        const SizedBox(height: 8),
                        Row(children: [
                          FilledButton(
                              onPressed: () => _decide(row, 'approved', ''),
                              child: const Text('موافقة')),
                          const SizedBox(width: 8),
                          OutlinedButton(
                              onPressed: () => _askNote(row),
                              child: const Text('طلب تعديل')),
                        ]),
                      ]),
                )),
        ]);
  }
}

class _AttemptsTab extends StatefulWidget {
  const _AttemptsTab({required this.store});
  final LocalStore store;
  @override
  State<_AttemptsTab> createState() => _AttemptsTabState();
}

class _AttemptsTabState extends State<_AttemptsTab> {
  String step = _sampleSteps.first['id'] as String;
  String outcome = 'passed';

  Future<void> _record() async {
    final rows = _readOrNull(widget.store, LabWorkflow.attemptsKey);
    if (rows == null) return _snack(context, _readError);
    try {
      final now = DateTime.now();
      final next = LabWorkflow.recordAttempt(rows, {
        'id': 'att_${now.microsecondsSinceEpoch}',
        'labId': 'lab05',
        'stepId': step,
        'outcome': outcome,
        'at': now.toIso8601String(),
      });
      await widget.store.writeRecords(LabWorkflow.attemptsKey, next);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) _snack(context, 'تعذر التسجيل: ${describeError(error)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _readOrNull(widget.store, LabWorkflow.attemptsKey);
    return HorizonListView
        .children(padding: const EdgeInsets.all(16), children: [
      LayoutBuilder(builder: (context, constraints) {
        final fields = <Widget>[
          AcademySelectField<String>(
              label: 'الخطوة التدريبية',
              icon: Icons.route_rounded,
              value: step,
              options: {
                for (final s in _sampleSteps)
                  s['id'] as String: s['title'] as String
              },
              onChanged: (value) => setState(() => step = value ?? step)),
          AcademySelectField<String>(
              label: 'نتيجة المحاولة',
              icon: Icons.fact_check_outlined,
              value: outcome,
              options: {for (final o in LabWorkflow.attemptOutcomes) o: o},
              onChanged: (value) => setState(() => outcome = value ?? outcome)),
        ];
        return constraints.maxWidth < 540
            ? Column(
                children: [fields[0], const SizedBox(height: 10), fields[1]])
            : Row(children: [
                Expanded(child: fields[0]),
                const SizedBox(width: 12),
                Expanded(child: fields[1])
              ]);
      }),
      FilledButton(
          onPressed: rows == null ? null : _record,
          child: const Text('تسجيل محاولة')),
      if (rows == null) const Text(_readError),
      if (rows != null && rows.isEmpty)
        const HorizonInlineEmpty('لا توجد محاولات مسجلة بعد.'),
      for (final row in (rows ?? const <Map<String, dynamic>>[]).reversed)
        HorizonListRow(
            title: Text('${row['stepId']} — ${row['outcome']}'),
            subtitle: Text(row['at']?.toString() ?? '')),
    ]);
  }
}
