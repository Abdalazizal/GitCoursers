import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'curriculum_workspace_sync_screen.dart';
import 'academy_prerequisites_screen.dart';
import 'academy_cloud_governance_screen.dart';
import 'academy_program_admissions_screen.dart';
import 'academy_departments_screen.dart';
import 'academy_official_results_screen.dart';
import '../../core/academy/academy_specialization_import_service.dart';
import '../../core/academy/academy_specialization_import_formats.dart';
import '../../core/academy/academy_dual_governance.dart';
import '../../core/academy/academy_learning_analytics.dart';
import '../../core/academy/academy_verified_analytics_cloud.dart';
import 'domain_operations_screen.dart';
import '../../core/academy/academy_domain_operations.dart';
import '../../core/academy/academy_domain_governance.dart';
import '../../core/academy/academy_domain_portfolio.dart';
import '../../core/home/home_progress_coordinator.dart';
import '../../core/academy/academy_duration.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../core/academy/curriculum_revisions.dart';
import '../../core/academy/curriculum_restore_guard.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../app/widgets/reference_design_shell.dart';
import '../../core/academy/lesson_attachments.dart';
import '../../core/knowledge/knowledge_studio.dart';
import '../../core/storage/extended_backup_validation.dart';
import 'curriculum_quality_screen.dart';
import 'curriculum_learning_path_screen.dart';
import '../../core/academy/curriculum_publication.dart';
import '../../core/academy/lesson_reading.dart';
import 'lesson_reading_screen.dart';
import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import '../../core/academy/curriculum_import_governance.dart';
import 'curriculum_import_center_screen.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/academy/academy_curriculum.dart';
import '../../core/academy/academy_program_seed.dart';
import '../../core/academy/studio_section_prefs.dart';
import '../../app/appearance.dart';
import '../../app/motion_prefs.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/academy/academy_domains.dart';
import '../../core/academy/academy_translations.dart';
import '../../core/academy/academy_tree.dart';
import '../../core/academy/academy_track.dart';
import '../../core/academy/academy_program.dart';
import '../../core/academy/academy_course.dart';
import '../../core/academy/academy_units.dart';
import '../../core/academy/academy_weeks.dart';
import '../../core/academy/academy_resources.dart';
import '../../core/academy/academy_lessons.dart';
import '../../core/academy/academy_skills.dart';
import '../../core/projects/project_tracker.dart';
import '../../core/academy/academy_csv_import.dart';
import '../../core/academy/academy_xlsx_reader.dart';
import 'dependency_graph_view.dart';
import '../../core/learning/lesson_progress.dart';
import '../../core/assessments/objective_quiz.dart';
import '../../core/academy/curriculum_skill_evidence.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Specialized academic hierarchy authoring and publication, not a generic
/// text workspace. Visibility for connected users requires server enforcement.
class CurriculumStudioScreen extends StatefulWidget {
  const CurriculumStudioScreen(
      {super.key,
      required this.store,
      required this.initialTab,
      required this.canEdit});
  final LocalStore store;
  final int initialTab;
  final bool canEdit;
  @override
  State<CurriculumStudioScreen> createState() => _CurriculumStudioScreenState();
}

class _CurriculumStudioScreenState extends State<CurriculumStudioScreen> {
  Widget _curriculumFilter(
      {required String label,
      required IconData icon,
      required String value,
      required Map<String, String> options,
      required ValueChanged<String?> onChanged}) {
    return SizedBox(
        width: 190,
        child: AcademySelectField<String>(
            label: label,
            icon: icon,
            value: value,
            options: options,
            onChanged: onChanged));
  }

  List<Map<String, dynamic>> nodes = [];
  List<Map<String, dynamic>> links = [];
  // Ids of saved projects; null when the project store cannot be read, so no warning is shown.
  Set<String>? projectIds;
  List<Map<String, dynamic>> revisions = [];
  String? rawRevisions;
  List<Map<String, dynamic>> lessonProgress = [];
  String? rawProgress;
  String? rawNodes;
  String? rawLinks;
  String? readError;
  String search = '';
  String filterState = 'all';
  String languageFilter = 'all';
  String fieldFilter = 'all';
  String durationFilter = 'all';
  String authorFilter = '';
  String levelFilter = 'all';
  String skillFilter = 'all';

  /// Sort order of the list inside the current section; kept across sections.
  String sortMode = 'order';

  /// Saved per-section settings (sort, state, archive, expansion, density).
  Map<String, StudioSectionPrefs> sectionPrefs = {};

  /// Shared motion scale from Appearance; rows reveal with it.
  MotionPrefs motionPrefs = MotionPrefs.defaults;
  bool previewLearner = false;
  bool showArchived = false;

  /// Language used for item titles; the Arabic title is the fallback.
  String displayLang = 'ar';
  bool saving = false;
  late int tab = widget.initialTab.clamp(0, 10).toInt();

  @override
  void initState() {
    super.initState();
    _load();
    _seedSamplesIfEmpty();
  }

  /// First open of an empty curriculum adds sample programs for editors; existing data is never touched.
  Future<void> _seedSamplesIfEmpty() async {
    if (!widget.canEdit) return;
    try {
      final wrote = await AcademyProgramSeed.seedIfEmpty(widget.store);
      if (wrote && mounted) setState(_load);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text('تعذر إضافة البرامج التجريبية: ${describeError(error)}')));
      }
    }
  }

  StudioSectionPrefs get _sectionSettings =>
      tab < AcademyCurriculum.types.length
          ? StudioSectionPrefsStore.forType(
              sectionPrefs, AcademyCurriculum.types[tab])
          : StudioSectionPrefs.defaults;

  /// Copies the saved settings of the current section into the live filters.
  void _applyPrefs() {
    final saved = _sectionSettings;
    sortMode = saved.sort;
    filterState = saved.state;
    showArchived = saved.showArchived;
  }

  Future<void> _saveSectionSettings(StudioSectionPrefs value) async {
    final type = AcademyCurriculum.types[tab];
    final next = {...sectionPrefs, type: value.normalized};
    await widget.store.write(
        StudioSectionPrefsStore.key, StudioSectionPrefsStore.encode(next));
    if (!mounted) return;
    setState(() {
      sectionPrefs = next;
      _applyPrefs();
    });
  }

  Set<String>? _readProjectIds() {
    try {
      return {
        for (final r in widget.store.readRecords(ProjectTracker.projectsKey))
          r['id'].toString()
      };
    } catch (_) {
      return null;
    }
  }

  void _load() {
    try {
      final n = widget.store.readRecords(AcademyCurriculum.nodesKey);
      final l = widget.store.readRecords(AcademyCurriculum.linksKey);
      final p = widget.store.readRecords(LessonProgress.key);
      final progressErrors = LessonProgress.validate(p);
      if (progressErrors.isNotEmpty) {
        throw FormatException(progressErrors.first);
      }
      final errors = AcademyCurriculum.validateAll(n, l);
      if (errors.isNotEmpty) throw FormatException(errors.first);
      final versions = widget.store.readRecords(CurriculumRevisions.key);
      CurriculumRevisions.validate(versions);
      revisions = versions;
      rawRevisions = widget.store.read(CurriculumRevisions.key);
      nodes = n;
      links = l;
      lessonProgress = p;
      projectIds = _readProjectIds();
      rawProgress = widget.store.read(LessonProgress.key);
      rawNodes = widget.store.read(AcademyCurriculum.nodesKey);
      rawLinks = widget.store.read(AcademyCurriculum.linksKey);
      readError = null;
      sectionPrefs = StudioSectionPrefsStore.decode(
          widget.store.read(StudioSectionPrefsStore.key));
      _applyPrefs();
      motionPrefs = Appearance.readMotion(widget.store);
    } catch (e) {
      // Never overwrite unreadable data with an apparently empty catalogue.
      readError =
          'تعذر قراءة بيانات المنهج: ${describeError(e)}. احتفظ بنسخة قبل الإصلاح.';
    }
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<AcademyVerifiedAnalyticsReport> _loadOfficialEvidence() async =>
      AcademyVerifiedAnalyticsCloud().fetch();

  Future<void> _showOfficialEvidence({required bool specializations}) async {
    final request = _loadOfficialEvidence();
    await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              title: Text(specializations
                  ? 'إنجازات التخصصات من الخادم'
                  : 'إنجازات المجالات من الخادم'),
              content: SizedBox(
                  width: 550,
                  height: 440,
                  child: FutureBuilder<AcademyVerifiedAnalyticsReport>(
                    future: request,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Text(
                            'تعذر التحقق من السجلات المؤسسية: ${describeError(snapshot.error)}\nلن يُستعاض عنها بالأدلة المحلية.');
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final report = snapshot.data!;
                      final rows = specializations
                          ? report.specializations
                          : report.fields;
                      return ListView(children: [
                        Text(
                            'المؤسسة: ${report.institutionId}\nالمصدر: سجلات تقييم وإنجاز خادمية مستوردة إداريًا ومقيدة بالمناهج المنشورة.\nوقت القراءة: ${report.asOf.toLocal()}'),
                        const Text(
                            'أعداد المجموعات الصغيرة (أقل من 5 طلاب) محجوبة؛ لا تدخل بيانات الجهاز في هذه الأرقام.'),
                        if (report.status == 'unavailable')
                          const Text(
                              'لا توجد أدلة مؤسسية موثقة متاحة؛ لا يُعرض الصفر بوصفه نتيجة.'),
                        for (final row in rows)
                          ListTile(
                            title: Text(row['title'] as String),
                            subtitle: Text(() {
                              final status = row['status'];
                              if (status == 'unavailable') {
                                return 'لا توجد أدلة خادمية';
                              }
                              if (status == 'suppressed') {
                                return 'العدد أقل من 5: البيانات محجوبة';
                              }
                              final m = row['metrics'] as Map<String, dynamic>;
                              final average = m['averageScore'];
                              return 'طلاب: ${m['students']} • تقييمات: ${m['assessments']} • نجاحات: ${m['passedAssessments']}\n'
                                  'إنجازات معتمدة: ${m['achievements']} • متوسط درجات: ${average == null ? 'غير متاح' : '$average%'}';
                            }()),
                          ),
                      ]);
                    },
                  )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('إغلاق'))
              ],
            ));
  }

  Future<bool> _commit(
      List<Map<String, dynamic>> n, List<Map<String, dynamic>> l,
      {String reason = 'تعديل المنهج أو روابطه',
      Map<String, String?> expectedUnchanged = const {},
      Map<String, List<Map<String, dynamic>>> extraUpdates = const {}}) async {
    if (!widget.canEdit || saving || readError != null) return false;
    final issues = AcademyCurriculum.validateAll(n, l);
    if (issues.isNotEmpty) {
      _notice(issues.first);
      return false;
    }
    setState(() => saving = true);
    try {
      final nextRevisions = [
        ...revisions,
        CurriculumRevisions.snapshot(nodes, links, reason)
      ];
      await widget.store.writeRecordsBatch({
        CurriculumRevisions.key: nextRevisions,
        AcademyCurriculum.nodesKey: n,
        AcademyCurriculum.linksKey: l,
        ...extraUpdates,
      }, expectedRaw: {
        CurriculumRevisions.key: rawRevisions,
        AcademyCurriculum.nodesKey: rawNodes,
        AcademyCurriculum.linksKey: rawLinks,
        ...expectedUnchanged,
      });
      if (mounted) {
        setState(() {
          nodes = n;
          links = l;
          revisions = nextRevisions;
          rawRevisions = widget.store.read(CurriculumRevisions.key);
          rawNodes = widget.store.read(AcademyCurriculum.nodesKey);
          rawLinks = widget.store.read(AcademyCurriculum.linksKey);
        });
      }
      return true;
    } catch (e) {
      _notice(
          'تعذر الحفظ دون فقد البيانات: ${describeError(e)}. أعد تحميل الصفحة.');
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  /// Student progress uses the existing stable-ID lesson progress store.
  /// Local/device-scoped in this release; not proof of mastery or cloud RBAC.
  Future<void> _updateLessonProgress(String lessonId, int nextStatus) async {
    if (saving || readError != null) return;
    final item = nodes.where((n) => n['id'] == lessonId).firstOrNull;
    if (item == null ||
        item['type'] != 'lesson' ||
        !AcademyCurriculum.isVisible(lessonId, nodes)) {
      return;
    }
    final questionRaw = widget.store.read(ObjectiveQuiz.questionsKey);
    final attemptRaw = widget.store.read(ObjectiveQuiz.attemptsKey);
    if (nextStatus == 2) {
      final questions = widget.store.readRecords(ObjectiveQuiz.questionsKey);
      final attempts = widget.store.readRecords(ObjectiveQuiz.attemptsKey);
      final locallyAssessed = CurriculumSkillEvidence.passedSkillIds(
          nodes: nodes, questions: questions, attempts: attempts);
      final missing = LessonReading.incompletePrerequisites(
          lessonId, nodes, links, lessonProgress,
          locallyAssessedSkillIds: locallyAssessed);
      if (missing.isNotEmpty) {
        _notice(
            'متطلبات سابقة لم تثبت بعد: ${missing.join(', ')}. يلزم إكمال تقييم المهارات الموضوعي المحلي.');
        return;
      }
      final confirmed = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تسجيل إكمال الدرس؟'),
                  content: const Text(
                      'يسجل هذا إنجاز الدراسة فقط، ولا يثبت إتقان المهارة أو نجاح الاختبار.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('اعتماد الإنجاز'))
                  ]));
      if (confirmed != true || !mounted) return;
    }
    setState(() => saving = true);
    try {
      final updated = await HomeProgressCoordinator.commitAcademy(
          store: widget.store,
          nodes: nodes,
          links: links,
          before: lessonProgress,
          lessonId: lessonId,
          status: nextStatus,
          evidenceRaw: {
            ObjectiveQuiz.questionsKey: questionRaw,
            ObjectiveQuiz.attemptsKey: attemptRaw,
          });
      if (mounted) {
        setState(() {
          lessonProgress = updated;
          rawProgress = widget.store.read(LessonProgress.key);
        });
      }
    } catch (e) {
      _notice('تعذر حفظ تقدم الدرس: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  List<Map<String, dynamic>> _parents(String type) {
    final expected = AcademyCurriculum.parentType[type];
    if (expected == null) return [];
    final choices = AcademyCurriculum.parentOptions[type] ?? {expected};
    return nodes
        .where((e) => choices.contains(e['type']) && e['archived'] != true)
        .toList();
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    if (!widget.canEdit || saving) return;
    if (item?['status'] == 'published') {
      _notice(
          'اسحب العنصر المنشور إلى المراجعة أولاً؛ لا تعديل مباشر لمحتوى منشور.');
      return;
    }
    final type = item?['type']?.toString() ?? AcademyCurriculum.types[tab];
    final parentChoices = _parents(type);
    if (AcademyCurriculum.parentType[type] != null && parentChoices.isEmpty) {
      _notice(type == 'lesson'
          ? 'أنشئ وحدة أو أسبوعاً أولاً ثم أضف الدرس.'
          : 'أنشئ ${AcademyCurriculum.titles[AcademyCurriculum.parentType[type]]} أولاً ثم أضف هذا العنصر.');
      return;
    }
    final title = TextEditingController(text: item?['title']?.toString() ?? '');
    final instructorsCtl = TextEditingController(
        text: AcademyProgram.cleanInstructors(item?['instructors']).join('، '));
    final startCtl =
        TextEditingController(text: item?['startDate']?.toString() ?? '');
    final endCtl =
        TextEditingController(text: item?['endDate']?.toString() ?? '');
    final deadlineCtl = TextEditingController(
        text: item?['enrollmentDeadline']?.toString() ?? '');
    final capacityCtl =
        TextEditingController(text: item?['seatCapacity']?.toString() ?? '');
    String deliveryMode = item?['deliveryMode']?.toString() ?? 'self_paced';
    final percentCtl = TextEditingController(
        text: item?['completionPercent']?.toString() ?? '');
    final certCtl = TextEditingController(
        text: item?['certificateTitle']?.toString() ?? '');
    final finalCtl =
        TextEditingController(text: item?['finalAssessment']?.toString() ?? '');
    final unitPercentCtl = TextEditingController(
        text: item?['completionPercent']?.toString() ?? '');
    final weekHoursCtl =
        TextEditingController(text: item?['targetHours']?.toString() ?? '');
    final weekPointsCtl = TextEditingController(
        text: item?['achievementPoints']?.toString() ?? '');
    final resourcesCtl = TextEditingController(
        text: AcademyResources.format(item?['resources']));
    final ownerCtl =
        TextEditingController(text: item?['scientificOwner']?.toString() ?? '');
    final teacherCtl = TextEditingController(
        text: item?['teacherInstructions']?.toString() ?? '');
    final masteryCtl =
        TextEditingController(text: item?['masteryPercent']?.toString() ?? '');
    final activitiesCtl = TextEditingController(
        text: AcademyLessons.cleanActivities(item?['activities']).join('\n'));
    final assessmentCtl = TextEditingController(
        text: item?['linkedAssessmentId']?.toString() ?? '');
    final videoCtl =
        TextEditingController(text: item?['videoUrl']?.toString() ?? '');
    final authorCtl =
        TextEditingController(text: item?['author']?.toString() ?? '');
    final stepsCtl = TextEditingController(
        text: AcademySkills.cleanSteps(item?['applicationSteps']).join('\n'));
    final levelsCtl = TextEditingController(
        text: AcademySkills.levelLines(item?['masteryLevels']));
    final projectsCtl = TextEditingController(
        text: AcademySkills.projectLines(item?['linkedProjects']));
    String levelValue = item?['level']?.toString() ?? '';
    String linkedSkill = item?['linkedSkillId']?.toString() ?? '';
    final entryCtl = TextEditingController(
        text: item?['entryRequirements']?.toString() ?? '');
    final tagsCtl = TextEditingController(
        text: AcademyTree.cleanTags(item?['tags']).join('، '));
    final titleEn = TextEditingController(
        text: AcademyTranslations.clean(item?['translations'])['en'] ?? '');
    final description =
        TextEditingController(text: item?['description']?.toString() ?? '');
    final body = TextEditingController(text: item?['body']?.toString() ?? '');
    final outcome =
        TextEditingController(text: item?['outcome']?.toString() ?? '');
    final source =
        TextEditingController(text: item?['sourceRef']?.toString() ?? '');
    final duration = TextEditingController(
        text: AcademyDuration.seconds(item ?? {'durationMinutes': 30})
            .toString());
    String? parentId = item?['parentId']?.toString() ??
        (parentChoices.isNotEmpty
            ? parentChoices.first['id'].toString()
            : null);
    String? fieldError;
    try {
      final draft = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogCtx) => DiscardChangesGuard(
            controllers: [
              title,
              instructorsCtl,
              startCtl,
              endCtl,
              deadlineCtl,
              capacityCtl,
              percentCtl,
              certCtl,
              finalCtl,
              unitPercentCtl,
              weekHoursCtl,
              weekPointsCtl,
              resourcesCtl,
              ownerCtl,
              teacherCtl,
              masteryCtl,
              activitiesCtl,
              assessmentCtl,
              videoCtl,
              authorCtl,
              stepsCtl,
              levelsCtl,
              projectsCtl,
              entryCtl,
              tagsCtl,
              titleEn,
              description,
              body,
              outcome,
              source,
              duration
            ],
            child: StatefulBuilder(
                builder: (dialogCtx, update) => AlertDialog(
                      title: Text(item == null
                          ? 'إنشاء ${AcademyCurriculum.titles[type]}'
                          : 'تحرير ${AcademyCurriculum.titles[type]}'),
                      content: SizedBox(
                          width: 600,
                          child: SingleChildScrollView(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                TextField(
                                    controller: titleEn,
                                    maxLength: 180,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'العنوان بالإنجليزية (اختياري)')),
                                TextField(
                                    controller: title,
                                    maxLength: 180,
                                    decoration: const InputDecoration(
                                        labelText: 'العنوان *')),
                                if (parentChoices.isNotEmpty)
                                  AcademySelectField<String>(
                                      label: type == 'lesson'
                                          ? 'التبعية: وحدة مباشرة أو أسبوع اختياري'
                                          : 'التبعية: ${AcademyCurriculum.titles[AcademyCurriculum.parentType[type]]}',
                                      icon: Icons.account_tree_outlined,
                                      value: parentId,
                                      options: {
                                        for (final p in parentChoices)
                                          p['id'].toString():
                                              '${AcademyCurriculum.titles[p['type']]} · ${p['title']}'
                                      },
                                      onChanged: (v) =>
                                          update(() => parentId = v)),
                                if (type == 'program') ...[
                                  TextField(
                                      controller: instructorsCtl,
                                      maxLength: 400,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'المدرّسون (أسماء مفصولة بفواصل، واحد على الأقل قبل النشر)')),
                                  AcademySelectField<String>(
                                      label: 'نمط تقديم البرنامج',
                                      icon: Icons.school_outlined,
                                      value: deliveryMode,
                                      options: AcademyProgram.deliveryModes,
                                      onChanged: (value) => update(() =>
                                          deliveryMode =
                                              value ?? 'self_paced')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: startCtl,
                                      decoration: InputDecoration(
                                          labelText:
                                              'تاريخ البداية YYYY-MM-DD (اختياري)',
                                          suffixIcon: IconButton(
                                              icon: const Icon(Icons
                                                  .calendar_today_outlined),
                                              tooltip: 'اختيار تاريخ البداية',
                                              onPressed: () async {
                                                final picked =
                                                    await showDatePicker(
                                                        context: dialogCtx,
                                                        initialDate:
                                                            DateTime.tryParse(
                                                                    startCtl
                                                                        .text) ??
                                                                DateTime.now(),
                                                        firstDate:
                                                            DateTime(1900),
                                                        lastDate: DateTime(
                                                            2200, 12, 31));
                                                if (picked != null) {
                                                  startCtl.text =
                                                      '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                                }
                                              }))),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: endCtl,
                                      decoration: InputDecoration(
                                          labelText:
                                              'تاريخ النهاية YYYY-MM-DD (اختياري)',
                                          suffixIcon: IconButton(
                                              icon: const Icon(Icons
                                                  .calendar_today_outlined),
                                              tooltip: 'اختيار تاريخ النهاية',
                                              onPressed: () async {
                                                final picked =
                                                    await showDatePicker(
                                                        context: dialogCtx,
                                                        initialDate: DateTime
                                                                .tryParse(endCtl
                                                                    .text) ??
                                                            DateTime.now(),
                                                        firstDate:
                                                            DateTime(1900),
                                                        lastDate: DateTime(
                                                            2200, 12, 31));
                                                if (picked != null) {
                                                  endCtl.text =
                                                      '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                                }
                                              }))),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: deadlineCtl,
                                      decoration: InputDecoration(
                                          labelText:
                                              'آخر موعد للالتحاق YYYY-MM-DD (اختياري، حتى نهاية البرنامج)',
                                          suffixIcon: IconButton(
                                              icon: const Icon(Icons
                                                  .calendar_today_outlined),
                                              tooltip:
                                                  'اختيار آخر موعد للالتحاق',
                                              onPressed: () async {
                                                final picked =
                                                    await showDatePicker(
                                                        context: dialogCtx,
                                                        initialDate:
                                                            DateTime.tryParse(
                                                                    deadlineCtl
                                                                        .text) ??
                                                                DateTime.now(),
                                                        firstDate:
                                                            DateTime(1900),
                                                        lastDate: DateTime(
                                                            2200, 12, 31));
                                                if (picked != null) {
                                                  deadlineCtl.text =
                                                      '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                                }
                                              }))),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: capacityCtl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'السعة المخططة للمقاعد (اختياري، دون تسجيل طلاب فعلي)')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: percentCtl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'نسبة الإتمام المطلوبة 1–100 (مطلوبة قبل النشر)')),
                                  TextField(
                                      controller: certCtl,
                                      maxLength:
                                          AcademyProgram.maxCertificateLength,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'عنوان الشهادة (اختياري، لا يصدر شهادة رسمية)')),
                                ],
                                if (type == 'field')
                                  TextField(
                                      controller: ownerCtl,
                                      maxLength: AcademyDomains.maxOwner,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'المالك العلمي (مطلوب قبل النشر)')),
                                if (type == 'course' || type == 'unit')
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: resourcesCtl,
                                      maxLines: 4,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'الموارد: سطر لكل مورد بصيغة العنوان | المرجع')),
                                if (type == 'week') ...[
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: weekHoursCtl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'الهدف الزمني بالساعات 0–100 (اختياري)')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: weekPointsCtl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'نقاط التحصيل 0–1000 (اختياري)')),
                                ],
                                if (type == 'unit') ...[
                                  TextField(
                                      controller: finalCtl,
                                      maxLength:
                                          AcademyUnits.maxAssessmentLength,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'اسم الاختبار الختامي (اختياري)')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: unitPercentCtl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'نسبة إكمال الوحدة 1–100 (اختياري)')),
                                ],
                                if (type == 'track')
                                  TextField(
                                      controller: entryCtl,
                                      maxLines: 3,
                                      maxLength: AcademyTrack.maxEntryLength,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'متطلبات الدخول للمسار (مطلوبة قبل النشر)')),
                                TextField(
                                    controller: tagsCtl,
                                    maxLength: 200,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'وسوم التصنيف المتقاطع (مفصولة بفواصل)')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.long)
                                    ],
                                    controller: description,
                                    maxLines: 2,
                                    decoration: const InputDecoration(
                                        labelText: 'الوصف / هدف الوحدة')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.long)
                                    ],
                                    controller: outcome,
                                    maxLines: 2,
                                    decoration: InputDecoration(
                                        labelText: type == 'skill'
                                            ? 'معيار إتقان المهارة'
                                            : 'مخرجات التعلم')),
                                if (type == 'lesson' || type == 'skill')
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: body,
                                      maxLines: 5,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'المحتوى التعليمي / أدلة الإنجاز')),
                                if (type == 'lesson') ...[
                                  TextField(
                                      controller: teacherCtl,
                                      maxLines: 3,
                                      maxLength:
                                          AcademyLessons.maxTeacherInstructions,
                                      decoration: const InputDecoration(
                                          labelText: 'تعليمات المعلم')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: masteryCtl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'علامة الإتقان 1–100 (مطلوبة قبل النشر)')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: activitiesCtl,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'الأنشطة: نشاط في كل سطر (حتى 10)')),
                                  TextField(
                                      controller: assessmentCtl,
                                      maxLength:
                                          AcademyLessons.maxAssessmentRef,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'معرّف التقييم المرتبط (اختياري)')),
                                  TextField(
                                      controller: videoCtl,
                                      maxLength: AcademyLessons.maxVideoUrl,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'رابط فيديو الدرس https (اختياري)')),
                                ],
                                if (AcademyLessons.metaTypes.contains(type))
                                  TextField(
                                      controller: authorCtl,
                                      maxLength: AcademyLessons.maxAuthor,
                                      decoration: const InputDecoration(
                                          labelText: 'المؤلف (اختياري)')),
                                if (AcademyLessons.metaTypes.contains(type))
                                  AcademySelectField<String>(
                                      label: 'المستوى',
                                      icon: Icons.stairs_outlined,
                                      value: AcademyLessons.levelLabels
                                              .containsKey(levelValue)
                                          ? levelValue
                                          : '',
                                      options: AcademyLessons.levelLabels,
                                      onChanged: (v) =>
                                          update(() => levelValue = v ?? '')),
                                if (type == 'skill') ...[
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: stepsCtl,
                                      maxLines: 4,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'أدلة التطبيق: خطوة في كل سطر (حتى 10)')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: levelsCtl,
                                      maxLines: 4,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'مستويات الإتقان: عنوان | نسبة في كل سطر، والأخير 100')),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: projectsCtl,
                                      maxLines: 3,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'المشاريع المرتبطة: معرّف | عنوان في كل سطر (حتى 10)')),
                                ],
                                if (type == 'lesson')
                                  AcademySelectField<String>(
                                      label: 'المهارة المرتبطة',
                                      icon: Icons.psychology_outlined,
                                      value: (linkedSkill.isEmpty ||
                                              nodes.any((n) =>
                                                  n['id'] == linkedSkill &&
                                                  n['type'] == 'skill'))
                                          ? linkedSkill
                                          : '',
                                      options: {
                                        '': 'بلا مهارة مرتبطة',
                                        for (final skill in nodes.where((n) =>
                                            n['type'] == 'skill' &&
                                            n['archived'] != true))
                                          skill['id'].toString():
                                              skill['title'].toString()
                                      },
                                      onChanged: (v) =>
                                          update(() => linkedSkill = v ?? '')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.long)
                                    ],
                                    controller: source,
                                    maxLines: 2,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'مرجع المصدر أو ترخيص المحتوى')),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.short)
                                    ],
                                    controller: duration,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'الوقت المتوقع بالثواني (1–86400)')),
                                if (fieldError != null)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Text(fieldError!,
                                          style: TextStyle(
                                              color: Theme.of(dialogCtx)
                                                  .colorScheme
                                                  .error))),
                              ]))),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(dialogCtx),
                            child: const Text('إلغاء')),
                        FilledButton(
                            onPressed: () {
                              final seconds =
                                  int.tryParse(duration.text.trim());
                              if (seconds == null ||
                                  seconds < 1 ||
                                  seconds > 86400 ||
                                  title.text.trim().isEmpty) {
                                update(() => fieldError =
                                    'أدخل عنواناً ومدة بالثواني (1–86400)');
                                return;
                              }
                              if (type == 'program' &&
                                  percentCtl.text.trim().isNotEmpty &&
                                  AcademyProgram.completionPercent(int.tryParse(
                                          percentCtl.text.trim())) ==
                                      null) {
                                update(() => fieldError =
                                    'نسبة الإتمام المطلوبة يجب أن تكون عدداً صحيحاً من 1 إلى 100');
                                return;
                              }
                              if (type == 'field') {
                                final dup = AcademyDomains.createConflict(nodes,
                                    title: title.text,
                                    parentId: parentId,
                                    exceptId: item?['id']?.toString());
                                if (dup != null) {
                                  update(() => fieldError =
                                      'يوجد مجال بالاسم نفسه تحت الأب نفسه: "${dup['title']}"');
                                  return;
                                }
                              }
                              final now = DateTime.now();
                              final edited = item == null
                                  ? AcademyCurriculum.create(
                                      id:
                                          'academy_${now.microsecondsSinceEpoch}_$tab',
                                      type: type,
                                      title: title.text,
                                      parentId: parentId,
                                      description: description.text,
                                      outcome: outcome.text,
                                      body: body.text,
                                      sourceRef: source.text,
                                      durationMinutes:
                                          AcademyDuration.legacyMinutes(
                                              seconds),
                                      durationSeconds: seconds,
                                      now: now)
                                  : <String, dynamic>{
                                      ...item,
                                      'title': title.text.trim(),
                                      'parentId': parentId,
                                      'description': description.text.trim(),
                                      'outcome': outcome.text.trim(),
                                      'body': body.text.trim(),
                                      'sourceRef': source.text.trim(),
                                      'durationMinutes':
                                          AcademyDuration.legacyMinutes(
                                              seconds),
                                      'durationSeconds': seconds,
                                      'updatedAt': now.toUtc().toIso8601String()
                                    };
                              final candidate = item == null
                                  ? edited
                                  : CurriculumRevisions.edit(item, edited);
                              final translations =
                                  AcademyTranslations.withEnglish(
                                      item?['translations'], titleEn.text);
                              final tags = AcademyTree.cleanTags(
                                  tagsCtl.text.split(RegExp(r'[,،]')));
                              final entry = type == 'track'
                                  ? entryCtl.text.trim()
                                  : candidate['entryRequirements'];
                              final resourceFields =
                                  (type == 'course' || type == 'unit')
                                      ? <String, dynamic>{
                                          'resources': AcademyResources.parse(
                                              resourcesCtl.text),
                                        }
                                      : const <String, dynamic>{};
                              final metaFields =
                                  AcademyLessons.metaTypes.contains(type)
                                      ? <String, dynamic>{
                                          'author': authorCtl.text.trim(),
                                          'level': levelValue,
                                          if (type == 'lesson')
                                            'linkedSkillId': linkedSkill.isEmpty
                                                ? null
                                                : linkedSkill,
                                        }
                                      : const <String, dynamic>{};
                              final skillFields = type == 'skill'
                                  ? <String, dynamic>{
                                      'applicationSteps': [
                                        for (final l
                                            in stepsCtl.text.split('\n'))
                                          if (l.trim().isNotEmpty) l.trim()
                                      ],
                                      'masteryLevels':
                                          AcademySkills.sortLevelRows(
                                              AcademySkills.parseLevelLines(
                                                  levelsCtl.text)),
                                      'linkedProjects':
                                          AcademySkills.parseProjectLines(
                                              projectsCtl.text),
                                    }
                                  : const <String, dynamic>{};
                              final lessonFields = type == 'lesson'
                                  ? <String, dynamic>{
                                      'teacherInstructions':
                                          teacherCtl.text.trim(),
                                      'masteryPercent':
                                          int.tryParse(masteryCtl.text.trim()),
                                      'activities': [
                                        for (final l
                                            in activitiesCtl.text.split('\n'))
                                          if (l.trim().isNotEmpty) l.trim()
                                      ],
                                      'linkedAssessmentId':
                                          assessmentCtl.text.trim(),
                                      'videoUrl': videoCtl.text.trim().isEmpty
                                          ? null
                                          : videoCtl.text.trim(),
                                    }
                                  : const <String, dynamic>{};
                              final fieldFields = type == 'field'
                                  ? <String, dynamic>{
                                      'scientificOwner':
                                          AcademyDomains.cleanOwner(
                                              ownerCtl.text),
                                    }
                                  : const <String, dynamic>{};
                              final weekFields = type == 'week'
                                  ? <String, dynamic>{
                                      'targetHours': int.tryParse(
                                          weekHoursCtl.text.trim()),
                                      'achievementPoints': int.tryParse(
                                          weekPointsCtl.text.trim()),
                                    }
                                  : const <String, dynamic>{};
                              final unitFields = type == 'unit'
                                  ? <String, dynamic>{
                                      'finalAssessment': finalCtl.text.trim(),
                                      'completionPercent': int.tryParse(
                                          unitPercentCtl.text.trim()),
                                    }
                                  : const <String, dynamic>{};
                              final programFields = type == 'program'
                                  ? <String, dynamic>{
                                      'instructors':
                                          AcademyProgram.cleanInstructors(
                                              instructorsCtl.text
                                                  .split(RegExp(r'[,،]'))),
                                      'startDate': startCtl.text.trim(),
                                      'endDate': endCtl.text.trim(),
                                      'deliveryMode': deliveryMode,
                                      'enrollmentDeadline':
                                          deadlineCtl.text.trim(),
                                      'seatCapacity': capacityCtl.text
                                              .trim()
                                              .isEmpty
                                          ? null
                                          : int.tryParse(
                                                  capacityCtl.text.trim()) ??
                                              0,
                                      'completionPercent':
                                          int.tryParse(percentCtl.text.trim()),
                                      'certificateTitle': certCtl.text.trim(),
                                    }
                                  : const <String, dynamic>{};
                              final ready = AcademyLessons.stampVersion(item, {
                                ...candidate,
                                'translations': translations,
                                'tags': tags,
                                'entryRequirements': entry,
                                ...programFields,
                                ...unitFields,
                                ...weekFields,
                                ...resourceFields,
                                ...fieldFields,
                                ...lessonFields,
                                ...metaFields,
                                ...skillFields
                              });
                              // Validate the actual form payload BEFORE closing the editor.
                              // Previously only the unmodified candidate was preflighted.
                              final proposed = [
                                for (final n in nodes)
                                  if (n['id'] == ready['id']) ready else n,
                                if (item == null) ready
                              ];
                              final issues = AcademyCurriculum.validateAll(
                                  proposed, links);
                              if (issues.isNotEmpty) {
                                update(() => fieldError = issues.first);
                                return;
                              }
                              Navigator.pop(dialogCtx, ready);
                            },
                            child: const Text('حفظ')),
                      ],
                    ))),
      );
      if (draft == null || !mounted) return;
      final next = [
        for (final n in nodes)
          if (n['id'] == draft['id']) draft else n,
        if (item == null) draft
      ];
      if (await _commit(next, links, reason: 'تحرير: ${draft['title']}')) {
        _notice('تم حفظ المسودة وإعادة المراجعة');
      }
    } finally {
      title.dispose();
      titleEn.dispose();
      tagsCtl.dispose();
      entryCtl.dispose();
      finalCtl.dispose();
      unitPercentCtl.dispose();
      weekHoursCtl.dispose();
      weekPointsCtl.dispose();
      resourcesCtl.dispose();
      ownerCtl.dispose();
      authorCtl.dispose();
      stepsCtl.dispose();
      levelsCtl.dispose();
      projectsCtl.dispose();
      teacherCtl.dispose();
      masteryCtl.dispose();
      activitiesCtl.dispose();
      assessmentCtl.dispose();
      videoCtl.dispose();
      instructorsCtl.dispose();
      startCtl.dispose();
      endCtl.dispose();
      deadlineCtl.dispose();
      capacityCtl.dispose();
      percentCtl.dispose();
      certCtl.dispose();
      description.dispose();
      body.dispose();
      outcome.dispose();
      source.dispose();
      duration.dispose();
    }
  }

  Future<void> _changeState(Map<String, dynamic> item, String state) async {
    if (!widget.canEdit || saving || readError != null) return;
    try {
      if (state == 'published') {
        final blockers = CurriculumPublication.issues(
            node: item, nodes: nodes, links: links);
        if (blockers.isNotEmpty) {
          await horizonShowDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                    title: const Text('لا يمكن نشر هذا المحتوى الآن'),
                    content: SizedBox(
                        width: 510,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              for (final reason in blockers)
                                ListTile(
                                    leading: const Icon(Icons.rule_outlined),
                                    title: Text(reason)),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('فهمت'))
                    ],
                  ));
          return;
        }
        final confirmed = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                  title: const Text('نشر المحتوى على هذا الجهاز؟'),
                  content: const Text('اجتاز فحص المصدر والعلاقات المحلية. '
                      'هذا ليس اعتماداً خادمياً أو مراجعة حقوق النشر من جهة مستقلة.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد النشر المحلي')),
                  ],
                ));
        if (confirmed != true || !mounted) return;
      }
      final changed = AcademyCurriculum.changeState(item, state,
          revision: revisions.length + 1);
      final next = [
        for (final n in nodes)
          if (n['id'] == item['id']) changed else n
      ];
      if (await _commit(next, links, reason: '${item['title']}: $state')) {
        _notice('تم تحديث الحالة: ${AcademyCurriculum.stateLabels[state]}');
      }
    } catch (e) {
      _notice('تعذر تغيير الحالة: ${describeError(e)}');
    }
  }

  /// Moves a unit up or down among its siblings; the order is saved through the checked path.
  Future<void> _shiftUnit(Map<String, dynamic> unit, int delta) async {
    if (!widget.canEdit || saving) return;
    try {
      final next = AcademyUnits.shift(nodes, unit['id'].toString(), delta);
      if (await _commit(next, links, reason: 'ترتيب وحدة: ${unit['title']}')) {
        _notice('تم تحديث ترتيب الوحدات');
      }
    } catch (e) {
      _notice(e is FormatException
          ? e.message
          : 'تعذر تغيير الترتيب: ${describeError(e)}');
    }
  }

  /// Moves a delayed week's unfinished lessons into the next week; the change is saved as a revision.
  Future<void> _redistributeWeek(Map<String, dynamic> week) async {
    if (!widget.canEdit || saving) return;
    final nextId = AcademyWeeks.nextWeekId(week['id'].toString(), nodes);
    if (nextId == null) {
      _notice('لا يوجد أسبوع تالٍ في هذه الوحدة لتوزيع الدروس عليه.');
      return;
    }
    try {
      final result = AcademyWeeks.redistribute(
          nodes: nodes,
          links: links,
          delayedWeekId: week['id'].toString(),
          nextWeekId: nextId);
      if (await _commit(result.nodes, result.links,
          reason: 'توزيع دروس متأخرة: ${week['title']}')) {
        _notice('تم نقل الدروس غير المنشورة إلى الأسبوع التالي');
      }
    } catch (e) {
      _notice(e is FormatException
          ? e.message
          : 'تعذر التوزيع: ${describeError(e)}');
    }
  }

  /// Copies a course and its subtree as a new draft. Progress does not carry over to the copy.
  Future<void> _copyCourse(Map<String, dynamic> course) async {
    if (!widget.canEdit || saving) return;
    try {
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final result = AcademyCourse.copyCourse(
          nodes: nodes,
          links: links,
          courseId: course['id'].toString(),
          idPrefix: 'copy_$stamp');
      if (await _commit(result.nodes, result.links,
          reason: 'نسخ دورة: ${course['title']}')) {
        _notice('تم إنشاء نسخة مسودة. التقدم لا ينتقل إلى النسخة.');
      }
    } catch (e) {
      _notice(e is FormatException
          ? e.message
          : 'تعذر نسخ الدورة: ${describeError(e)}');
    }
  }

  /// Moves an item under another valid parent. Cycles and published items are refused by the rules.
  Future<void> _move(Map<String, dynamic> item) async {
    if (!widget.canEdit || saving) return;
    final id = item['id'].toString();
    final byId = {for (final x in nodes) x['id'].toString(): x};
    final choices = _parents(item['type'].toString())
        .where((p) =>
            p['id'].toString() != item['parentId']?.toString() &&
            !AcademyTree.wouldCycle(id, p['id'].toString(), byId))
        .toList();
    if (choices.isEmpty) {
      _notice('لا يوجد أب آخر صالح لهذا العنصر.');
      return;
    }
    final picked = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) =>
            SimpleDialog(title: const Text('نقل إلى أب آخر'), children: [
              for (final p in choices)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, p['id'].toString()),
                    child: Text(p['title']?.toString() ?? ''))
            ]));
    if (picked == null || !mounted) return;
    try {
      final result = AcademyTree.move(
          nodes: nodes, links: links, nodeId: id, newParentId: picked);
      if (await _commit(result.nodes, result.links,
          reason: 'نقل: ${item['title']}')) {
        _notice('تم نقل العنصر');
      }
    } catch (e) {
      _notice(
          e is FormatException ? e.message : 'تعذر النقل: ${describeError(e)}');
    }
  }

  Future<void> _archive(Map<String, dynamic> item) async {
    if (!widget.canEdit || saving || readError != null) return;
    final toArchive = item['archived'] != true;
    if (toArchive) {
      final blockers = CurriculumPublication.archiveIssues(
          nodeId: item['id'].toString(), nodes: nodes, links: links);
      if (blockers.isNotEmpty) {
        _notice(blockers.join(' • '));
        return;
      }
    }
    final confirm = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(toArchive ? 'أرشفة العنصر؟' : 'استعادة العنصر؟'),
                content: const Text(
                    'ستبقى المعرفات والمحتويات والروابط محفوظة. لا يؤثر هذا على ملفات الدورات القديمة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (confirm != true || !mounted) return;
    final next = [
      for (final n in nodes)
        if (n['id'] == item['id'])
          {
            ...n,
            'archived': toArchive,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          }
        else
          n
    ];
    if (await _commit(next, links)) {
      _notice(toArchive ? 'تمت الأرشفة' : 'تمت الاستعادة');
    }
  }

  Future<void> _addLink() async {
    if (!widget.canEdit || saving) return;
    final candidates = nodes
        .where((n) =>
            {'lesson', 'skill'}.contains(n['type']) && n['archived'] != true)
        .toList();
    if (candidates.length < 2) {
      _notice('أنشئ درسين أو مهارتين على الأقل أولاً');
      return;
    }
    String before = candidates.first['id'].toString();
    String after = candidates[1]['id'].toString();
    final selection = await horizonShowDialog<(String, String)>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                  title: const Text('ربط متطلب تعليمي سابق'),
                  content: SizedBox(
                      width: 520,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'لا يُسمح بالروابط الدائرية أو تكرار العلاقة.'),
                        AcademySelectField<String>(
                            label: 'المتطلب السابق',
                            icon: Icons.arrow_back_rounded,
                            value: before,
                            options: {
                              for (final n in candidates)
                                n['id'].toString(): n['title'].toString()
                            },
                            onChanged: (v) =>
                                update(() => before = v ?? before)),
                        const SizedBox(height: 10),
                        AcademySelectField<String>(
                            label: 'الدرس الذي يعتمد عليه',
                            icon: Icons.arrow_forward_rounded,
                            value: after,
                            options: {
                              for (final n in candidates)
                                n['id'].toString(): n['title'].toString()
                            },
                            onChanged: (v) => update(() => after = v ?? after)),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, (before, after)),
                        child: const Text('إضافة الرابط'))
                  ],
                )));
    if (selection == null || !mounted) return;
    final blocked = CurriculumPublication.linkEditIssues(
        dependentId: selection.$2, nodes: nodes);
    if (blocked.isNotEmpty) {
      _notice(blocked.join(' • '));
      return;
    }
    final now = DateTime.now();
    final link = <String, dynamic>{
      'id': 'academy_link_${now.microsecondsSinceEpoch}',
      'beforeId': selection.$1,
      'afterId': selection.$2,
      'updatedAt': now.toUtc().toIso8601String(),
    };
    if (await _commit(nodes, [...links, link])) _notice('تم ربط المتطلب');
  }

  Future<void> _removeLink(Map<String, dynamic> link) async {
    if (!widget.canEdit || saving || readError != null) return;
    final blocked = CurriculumPublication.linkEditIssues(
        dependentId: link['afterId'].toString(), nodes: nodes);
    if (blocked.isNotEmpty) {
      _notice(blocked.join(' • '));
      return;
    }
    final ok = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('فصل رابط المتطلب؟'),
                content: const Text('لن تُحذف الدروس المرتبطة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('فصل الرابط'))
                ]));
    if (ok == true && mounted) {
      await _commit(nodes, links.where((e) => e['id'] != link['id']).toList());
    }
  }

  Future<void> _export() async {
    try {
      final exportNodes = widget.canEdit
          ? nodes
          : AcademyCurriculum.filter(nodes, editor: false);
      final ids = exportNodes.map((e) => e['id']).toSet();
      final exportLinks = links
          .where((link) =>
              ids.contains(link['beforeId']) && ids.contains(link['afterId']))
          .toList();
      final jsonText = AcademyCurriculum.exportBundle(exportNodes, exportLinks);
      await Clipboard.setData(ClipboardData(text: jsonText));
      _notice('تم نسخ منهج JSON كامل إلى الحافظة. احفظه في ملف خاص بك.');
    } catch (e) {
      _notice('تعذر التصدير: ${describeError(e)}');
    }
  }

  Future<void> _showDependencyGraph() async {
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('التبعيات بين العناصر'),
                content: SizedBox(
                    width: 720,
                    height: 460,
                    child: DependencyGraphView(nodes: nodes, links: links)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  /// Lets the user map CSV headers to fields, with a sample of the first rows.
  Future<Map<String, String>?> _mapCsvColumns(List<List<String>> rows) async {
    final headers = AcademyCsvImport.headersOf(rows);
    final sample = AcademyCsvImport.sampleOf(rows);
    final chosen = AcademyCsvImport.defaultMapping(headers);
    return horizonShowDialog<Map<String, String>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
              builder: (ctx, update) {
                final issues = AcademyCsvImport.mappingIssues(chosen);
                return AlertDialog(
                  title: const Text('ربط أعمدة CSV بالحقول'),
                  content: SizedBox(
                      width: MediaQuery.sizeOf(ctx).width < 710
                          ? MediaQuery.sizeOf(ctx).width - 88
                          : 620,
                      child: SingleChildScrollView(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            for (final h in headers)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: LayoutBuilder(builder: (ctx, bounds) {
                                  final compact = bounds.maxWidth < 440;
                                  final name = Text(
                                      h.isEmpty ? '(عمود بلا اسم)' : h,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis);
                                  final select = AcademySelectField<String>(
                                      label: 'الحقل المقابل',
                                      icon: Icons.table_chart_outlined,
                                      value: chosen[h] ?? '',
                                      options: {
                                        '': 'تجاهل',
                                        for (final f
                                            in AcademyCsvImport.fieldKeys)
                                          f: f
                                      },
                                      onChanged: (v) => update(() {
                                            if (v == null || v.isEmpty) {
                                              chosen.remove(h);
                                            } else {
                                              chosen[h] = v;
                                            }
                                          }));
                                  return compact
                                      ? Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                              name,
                                              const SizedBox(height: 7),
                                              select
                                            ])
                                      : Row(children: [
                                          Expanded(child: name),
                                          const SizedBox(width: 10),
                                          Expanded(child: select)
                                        ]);
                                }),
                              ),
                            const SizedBox(height: 12),
                            const Text('عينة من أول صفوف الملف:'),
                            for (final row in sample)
                              Text(row.join('  |  '),
                                  style: const TextStyle(fontSize: 12)),
                            if (issues.isNotEmpty)
                              Text(issues.join('، '),
                                  style: TextStyle(
                                      color: Theme.of(ctx).colorScheme.error)),
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: issues.isEmpty
                            ? () => Navigator.pop(
                                ctx, Map<String, String>.from(chosen))
                            : null,
                        child: const Text('متابعة إلى المعاينة'))
                  ],
                );
              },
            ));
  }

  Future<void> _importAuditHistory() async {
    try {
      final rows =
          widget.store.readRecords(CurriculumImportGovernance.auditKey);
      if (!mounted) return;
      await horizonShowDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
                  title: const Text('سجل الاستيرادات المحلية'),
                  content: SizedBox(
                      width: 640,
                      height: 390,
                      child: rows.isEmpty
                          ? const Center(
                              child: HorizonInlineEmpty(
                                  'لا توجد عمليات استيراد محلية'))
                          : ListView(children: [
                              for (final row in rows.reversed)
                                ListTile(
                                  leading: const Icon(Icons.history),
                                  title: Text(
                                      row['fileName']?.toString() ?? 'ملف'),
                                  subtitle: SelectableText(
                                      'التاريخ: ${row['at']}\nالمضافة: ${row['newNodes']} • المعدلة: ${row['updatedDrafts']} • روابط: ${row['newLinks']}\nبصمة SHA-256: ${row['sha256']}'),
                                )
                            ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('إغلاق'))
                  ]));
    } catch (e) {
      _notice('تعذر قراءة سجل الاستيراد المحلي: ${describeError(e)}');
    }
  }

  Future<void> _import() async {
    if (!widget.canEdit || saving) return;
    try {
      final selection = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['json', 'csv', 'xlsx'],
          withData: true);
      if (selection == null || selection.files.isEmpty) return;
      final file = selection.files.single;
      if (file.size > 4 * 1024 * 1024 || file.bytes == null) {
        throw const FormatException(
            'حجم الملف أكبر من المسموح أو بياناته غير متاحة');
      }
      final lowerName = file.name.toLowerCase();
      final isCsv = lowerName.endsWith('.csv');
      final isXlsx = lowerName.endsWith('.xlsx');
      var warnings = <String>[];
      final AcademyImport bundle;
      if (isCsv || isXlsx) {
        final List<List<String>> rows;
        if (isXlsx) {
          final sheets = AcademyXlsxReader.sheetNumbers(file.bytes!);
          if (sheets.isEmpty) {
            throw const FormatException('ملف Excel بلا أوراق');
          }
          var selected = sheets.first;
          if (sheets.length > 1) {
            if (!mounted) return;
            final chosen = await horizonShowDialog<int>(
                context: context,
                builder: (dialog) => SimpleDialog(
                        title: const Text('اختر ورقة المنهج'),
                        children: [
                          for (final sheet in sheets)
                            SimpleDialogOption(
                                onPressed: () => Navigator.pop(dialog, sheet),
                                child: Text('ورقة $sheet'))
                        ]));
            if (chosen == null || !mounted) return;
            selected = chosen;
          }
          rows = AcademyXlsxReader.readSheet(file.bytes!, selected);
        } else {
          rows = AcademyCsvImport.parseCsv(
              utf8.decode(file.bytes!, allowMalformed: false));
        }
        final mapping = await _mapCsvColumns(rows);
        if (mapping == null || !mounted) return;
        final parsed = AcademyCsvImport.fromRows(rows, mapping: mapping);
        warnings = parsed.warnings;
        bundle = AcademyImport(nodes: parsed.nodes, links: []);
      } else {
        bundle = AcademyCurriculum.readBundle(
            utf8.decode(file.bytes!, allowMalformed: false));
      }
      // A file is not an authorization token. Even a previously published
      // exported JSON file is quarantined as drafts for independent review.
      final incoming = CurriculumImportGovernance.quarantine(bundle);
      final current = AcademyImport(nodes: nodes, links: links);
      var policy = CurriculumImportPolicy.addOnly;
      var rejectWarnings = true;
      CurriculumImportPlan plan = CurriculumImportGovernance.plan(
          current: current, incoming: incoming, policy: policy);
      if (!mounted) return;
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => StatefulBuilder(
              builder: (dialog, update) => AlertDialog(
                    title:
                        const Text('استيراد المناهج — معاينة حاكمة قبل الحفظ'),
                    content: SizedBox(
                        width: 670,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text('الملف: ${file.name} (${file.size} بايت)'),
                              const Text(
                                  'محتوى الملف المستورد يتحول إلى مسودات محلية ولا يمنح نشرًا أو اعتمادًا مؤسسيًا.'),
                              const SizedBox(height: 8),
                              RadioGroup<CurriculumImportPolicy>(
                                  groupValue: policy,
                                  onChanged: (v) {
                                    if (v != null) {
                                      update(() {
                                        policy = v;
                                        plan = CurriculumImportGovernance.plan(
                                            current: current,
                                            incoming: incoming,
                                            policy: policy);
                                      });
                                    }
                                  },
                                  child: const Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        RadioListTile<CurriculumImportPolicy>(
                                            title: Text(
                                                'أضف الجديد فقط — احتفظ بالموجود'),
                                            value:
                                                CurriculumImportPolicy.addOnly),
                                        RadioListTile<CurriculumImportPolicy>(
                                            title: Text(
                                                'أوقف العملية عند أي تعارض'),
                                            value: CurriculumImportPolicy
                                                .failOnConflict),
                                        RadioListTile<CurriculumImportPolicy>(
                                            title: Text(
                                                'حدّث المسودات غير المنشورة المطابقة فقط'),
                                            subtitle: Text(
                                                'يُرفض تعديل أي منشور أو تغيير الهوية أو الأب. بدون حذف سجلات.'),
                                            value: CurriculumImportPolicy
                                                .updateDrafts),
                                      ])),
                              CheckboxListTile(
                                  value: rejectWarnings,
                                  onChanged: (v) =>
                                      update(() => rejectWarnings = v ?? true),
                                  title: const Text(
                                      'أوقف الاستيراد إذا كان في الملف صفوف أو أعمدة محذوفة/غير صالحة')),
                              const Divider(),
                              Text(
                                  'جديد: ${plan.newNodes} عنصر • ${plan.newLinks} رابط'),
                              Text(
                                  'مسودات ستُحدث: ${plan.updatedDrafts} • متجاوز: ${plan.skipped}'),
                              Text(
                                  'تعارضات: ${plan.conflicts.length} • مانع: ${plan.blockers.length} • تحذيرات: ${warnings.length}'),
                              if (plan.conflicts.isNotEmpty)
                                SelectableText(
                                    'التعارضات: ${plan.conflicts.take(10).join('، ')}'),
                              if (plan.blockers.isNotEmpty)
                                SelectableText(
                                    plan.blockers.take(10).join('\n'),
                                    style: TextStyle(
                                        color: Theme.of(dialog)
                                            .colorScheme
                                            .error)),
                              if (warnings.isNotEmpty)
                                SelectableText(
                                    'تحذيرات: ${warnings.take(10).join('، ')}'),
                              const Text(
                                  'التعديل النهائي يتحقق من رقم مراجعة المنهج الحالي، ويحفظ نسخة استعادة وسجلًا محليًا.'),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: plan.ready &&
                                  (!rejectWarnings || warnings.isEmpty)
                              ? () => Navigator.pop(dialog, true)
                              : null,
                          child: const Text('اعتماد الدمج المحلي'))
                    ],
                  )));
      if (accepted != true || !mounted) return;
      // Hash original source bytes so the operator can later locate which
      // exact input produced the run. This audit is LOCAL, not a cloud receipt.
      final hash = await Sha256().hash(file.bytes!);
      final sha =
          hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      final rawAudit = widget.store.read(CurriculumImportGovernance.auditKey);
      final oldAudit =
          widget.store.readRecords(CurriculumImportGovernance.auditKey);
      final fresh = CurriculumImportGovernance.plan(
          current: AcademyImport(nodes: nodes, links: links),
          incoming: incoming,
          policy: policy);
      if (!fresh.ready) throw FormatException(fresh.blockers.join(' • '));
      if (fresh.newNodes + fresh.newLinks + fresh.updatedDrafts == 0) {
        throw StateError('لم يُضف أو يُعدّل أي عنصر؛ لم تتغير البيانات');
      }
      if (rejectWarnings && warnings.isNotEmpty) {
        throw StateError('التحذيرات تتطلب إصلاحًا');
      }
      final runId = 'import:${DateTime.now().toUtc().microsecondsSinceEpoch}';
      final nextAudit = CurriculumImportGovernance.appendAudit(oldAudit, {
        'id': runId,
        'fileName': file.name,
        'fileSize': file.size,
        'sha256': sha,
        'format': isXlsx ? 'xlsx' : (isCsv ? 'csv' : 'json'),
        'policy': policy.name,
        'newNodes': fresh.newNodes,
        'newLinks': fresh.newLinks,
        'updatedDrafts': fresh.updatedDrafts,
        'skipped': fresh.skipped,
        'warnings': warnings.length,
        'conflicts': fresh.conflicts.length,
      });
      if (await _commit(fresh.result.nodes, fresh.result.links,
          reason:
              'استيراد محلي مؤسسي من ${file.name}: ${fresh.newNodes} جديد، ${fresh.updatedDrafts} مسودة معدلة',
          expectedUnchanged: {CurriculumImportGovernance.auditKey: rawAudit},
          extraUpdates: {CurriculumImportGovernance.auditKey: nextAudit})) {
        _notice(
            'تم حفظ ${fresh.newNodes} عنصر و${fresh.newLinks} رابط، وتحديث ${fresh.updatedDrafts} مسودة مع تسجيل العملية');
      }
    } catch (e) {
      _notice('لم يتم استيراد أي سجل: ${describeError(e)}');
    }
  }

  String _titleFor(String? id) {
    for (final n in nodes) {
      if (n['id'] == id) return n['title'].toString();
    }
    return 'غير محدد';
  }

  Widget _indicatorChip(String label, String key, String heading) =>
      HorizonInfoChip(
          label: Text(label),
          onPressed: () =>
              _showSources(heading, AcademyDomains.sources(key, nodes, links)));

  /// Shows the saved records behind an indicator. Read-only.
  Future<void> _showSources(
      String heading, List<Map<String, String>> rows) async {
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(heading),
                content: SizedBox(
                    width: 520,
                    child: rows.isEmpty
                        ? const HorizonInlineEmpty('لا توجد سجلات مطابقة الآن.')
                        : HorizonListView.children(shrinkWrap: true, children: [
                            for (final r in rows)
                              ListTile(
                                  title: Text(r['title']!.isEmpty
                                      ? r['id']!
                                      : r['title']!),
                                  subtitle: Text(r['id']!,
                                      style: const TextStyle(fontSize: 11)))
                          ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  /// Lists groups of fields with near-identical names; the oldest of each group is kept.
  Future<void> _mergeSimilar() async {
    if (!widget.canEdit || saving) return;
    final groups = AcademyDomains.duplicateGroups(nodes);
    if (groups.isEmpty) {
      _notice('لا توجد مجالات متشابهة الأسماء.');
      return;
    }
    final titleOf = {
      for (final n in nodes) n['id'].toString(): n['title']?.toString() ?? ''
    };
    final chosen = await horizonShowDialog<List<String>>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('دمج المجالات المتشابهة'),
                content: SizedBox(
                    width: 520,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          const Text(
                              'يُبقى أقدم عنصر في كل مجموعة، وتُنقل تحته التخصصات والروابط، ويُؤرشف الباقي. لا يُحذف شيء.'),
                          for (final g in groups)
                            ListTile(
                                title: Text(titleOf[g.first] ?? ''),
                                subtitle:
                                    Text('${g.length} عناصر متشابهة الاسم'),
                                trailing: FilledButton(
                                    onPressed: () => Navigator.pop(ctx, g),
                                    child: const Text('دمج'))),
                        ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
    if (chosen == null || !mounted) return;
    try {
      final result =
          AcademyDomains.mergeGroup(nodes: nodes, links: links, group: chosen);
      if (await _commit(result.nodes, result.links,
          reason: 'دمج مجال: ${titleOf[chosen.first]}')) {
        _notice(
            'تم دمج ${chosen.length - 1} مجال في "${titleOf[chosen.first]}"');
      }
    } catch (e) {
      _notice(
          e is FormatException ? e.message : 'تعذر الدمج: ${describeError(e)}');
    }
  }

  /// Bottom sheet that saves the display settings of the current section only.
  Future<void> _editSectionSettings() async {
    var draft = _sectionSettings;
    final type = AcademyCurriculum.types[tab];
    final title = AcademyCurriculum.titles[type] ?? type;
    final saved = await horizonShowBottomSheet<StudioSectionPrefs>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setSheet) => SafeArea(
                child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                        20, 4, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('إعدادات قسم: $title',
                              style: Theme.of(ctx).textTheme.titleLarge),
                          const SizedBox(height: 4),
                          const Text(
                              'تُحفظ لهذا القسم وحده، ولا تغيّر البيانات.'),
                          const SizedBox(height: 12),
                          AcademySelectField<String>(
                              label: 'الترتيب الافتراضي',
                              icon: Icons.sort_rounded,
                              value: draft.sort,
                              options: AcademyCurriculum.sortModes,
                              onChanged: (v) => setSheet(
                                  () => draft = draft.copyWith(sort: v))),
                          const SizedBox(height: 10),
                          AcademySelectField<String>(
                              label: 'الحالة الافتراضية',
                              icon: Icons.rule_rounded,
                              value: draft.state,
                              options: {
                                'all': 'كل الحالات',
                                for (final state in AcademyCurriculum.states)
                                  state: AcademyCurriculum.stateLabels[state]!
                              },
                              onChanged: (v) => setSheet(
                                  () => draft = draft.copyWith(state: v))),
                          const SizedBox(height: 10),
                          SegmentedButton<String>(
                              segments: [
                                for (final e
                                    in StudioSectionPrefs.densities.entries)
                                  ButtonSegment(
                                      value: e.key, label: Text(e.value))
                              ],
                              selected: {
                                draft.density
                              },
                              onSelectionChanged: (v) => setSheet(() =>
                                  draft = draft.copyWith(density: v.first))),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('فتح العناصر تلقائياً'),
                              value: draft.expandItems,
                              onChanged: (v) => setSheet(() =>
                                  draft = draft.copyWith(expandItems: v))),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('إظهار المؤرشف افتراضياً'),
                              value: draft.showArchived,
                              onChanged: (v) => setSheet(() =>
                                  draft = draft.copyWith(showArchived: v))),
                          const SizedBox(height: 8),
                          // Wraps on narrow phones instead of overflowing.
                          HorizonFlow(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton(
                                    onPressed: () => setSheet(() =>
                                        draft = StudioSectionPrefs.defaults),
                                    child: const Text('استعادة الافتراضي')),
                                FilledButton(
                                    onPressed: () => Navigator.pop(ctx, draft),
                                    child: const Text('حفظ')),
                              ]),
                        ])))));
    if (saved == null || !mounted) return;
    await _saveSectionSettings(saved);
  }

  Widget _overview(ThemeData theme) {
    final accessible = AcademyCurriculum.filter(nodes, editor: widget.canEdit);
    final counts = AcademyCurriculum.countByType(accessible);
    final published =
        accessible.where((e) => e['status'] == 'published').length;
    final visibleIds = accessible.map((e) => e['id'].toString()).toSet();
    final shownLinks = links
        .where((l) =>
            visibleIds.contains(l['beforeId']) &&
            visibleIds.contains(l['afterId']))
        .length;
    final maxCount = counts.values.fold<int>(1, (a, b) => b > a ? b : a);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      HorizonFlow(spacing: 8, runSpacing: 8, children: [
        HorizonInfoChip(
            avatar: const Icon(Icons.account_tree_outlined, size: 18),
            label: Text('عناصر: ${accessible.length}')),
        HorizonInfoChip(
            avatar: const Icon(Icons.public_outlined, size: 18),
            label: Text('منشور: $published')),
        HorizonInfoChip(
            avatar: const Icon(Icons.link_outlined, size: 18),
            label: Text('متطلبات: $shownLinks')),
      ]),
      const SizedBox(height: 10),
      Text('توزيع المنهج من البيانات المحفوظة',
          style: theme.textTheme.titleMedium),
      for (final kind in AcademyCurriculum.types)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              SizedBox(width: 88, child: Text(AcademyCurriculum.titles[kind]!)),
              Expanded(
                  child: LinearProgressIndicator(
                      value: counts[kind]! / maxCount,
                      minHeight: 8,
                      borderRadius: AcademyDesignMetrics.scaled(context, 8))),
              const SizedBox(width: 10),
              Text('${counts[kind]}'),
            ])),
      const SizedBox(height: 8),
      Builder(builder: (_) {
        final ind = AcademyDomains.indicators(nodes, links);
        // «مسارات منشورة» was listed twice (a plain chip and a tappable
        // one); only the tappable fact remains.
        return HorizonFlow(spacing: 8, runSpacing: 8, children: [
          HorizonInfoChip(
              label: Text('مراجعة مكتملة: ${ind['reviewedPercent']}%')),
          HorizonInfoChip(
              label: Text('مخرجات تعلم معرّفة: ${ind['outcomePercent']}%')),
          _indicatorChip(
              'غير مراجَع: ${AcademyDomains.sources('unreviewed', nodes, links).length}',
              'unreviewed',
              'العناصر غير المراجعة'),
          _indicatorChip(
              'بلا مخرجات تعلم: ${AcademyDomains.sources('noOutcome', nodes, links).length}',
              'noOutcome',
              'الدروس والمهارات بلا مخرجات'),
          _indicatorChip('مسارات منشورة: ${ind['publishedTracks']}',
              'publishedTracks', 'المسارات المنشورة'),
          _indicatorChip('عناصر بلا أب: ${ind['orphans']}', 'orphans',
              'العناصر التي فقدت أباها'),
          _indicatorChip('روابط دائرية: ${ind['circularLinks']}',
              'circularLinks', 'الروابط التي تغلق دورة'),
          HorizonInfoChip(
              label: Text(
                  'سجلات تقدم بلا عنصر: ${AcademyCourse.orphanProgress(nodes, lessonProgress).length}'),
              onPressed: () => _showSources('سجلات التقدم بلا عنصر', [
                    for (final id
                        in AcademyCourse.orphanProgress(nodes, lessonProgress))
                      {'id': id, 'title': 'درس غير موجود: $id'}
                  ])),
        ]);
      }),
      const SizedBox(height: 8),
      const Text(
          'المخطط يمثل عدد السجلات المتاحة لك؛ لا يدل بمفرده على جودة المنهج أو إتقان الطالب.'),
      OutlinedButton.icon(
          onPressed: () => _showDependencyGraph(),
          icon: const Icon(Icons.account_tree_outlined),
          label: const Text('عرض التبعيات')),
      if (AcademyDomains.duplicateGroups(nodes).isNotEmpty) ...[
        const SizedBox(height: 8),
        FilledButton.icon(
            onPressed: widget.canEdit && !saving ? _mergeSimilar : null,
            icon: const Icon(Icons.merge_type),
            label: const Text('دمج المجالات المتشابهة')),
      ],
    ]);
  }

  Widget _element(Map<String, dynamic> n, ThemeData theme) {
    final status = n['status']?.toString() ?? 'draft';
    final isArchived = n['archived'] == true;
    final parentTitle = n['parentId'] == null
        ? ''
        : ' • ${_titleFor(n['parentId']?.toString())}';
    final subtitleText = '${AcademyCurriculum.stateLabels[status] ?? status}'
        '${isArchived ? ' • مؤرشف' : ''}$parentTitle';
    final publishBlockers = widget.canEdit && status == 'approved'
        ? CurriculumPublication.issues(node: n, nodes: nodes, links: links)
        : const <String>[];
    final settings = _sectionSettings;
    return HorizonPanel(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          initiallyExpanded: settings.expandItems,
          tilePadding: settings.density == 'compact'
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 0)
              : null,
          leading: CircleAvatar(
              child: Icon(isArchived
                  ? Icons.inventory_2_outlined
                  : status == 'published'
                      ? Icons.verified_outlined
                      : Icons.menu_book_outlined)),
          title: Text(AcademyTranslations.displayTitle(n, displayLang),
              style: theme.textTheme.titleMedium),
          subtitle: Text(subtitleText),
          childrenPadding: const EdgeInsets.all(14),
          children: [
            if (widget.canEdit &&
                n['status'] != 'published' &&
                n['archived'] != true)
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                      onPressed: () => _move(n),
                      icon: const Icon(Icons.drive_file_move_outline),
                      label: const Text('نقل إلى أب آخر'))),
            HorizonListRow(
                title: const Text('المسار الكامل'),
                subtitle: Text(AcademyTree.pathTitles(n['id'].toString(), {
                  for (final x in nodes) x['id'].toString(): x
                }).join(' ‹ '))),
            if (n['type'] == 'track')
              HorizonListRow(
                  title: const Text('ملخص المسار'),
                  subtitle: Text(() {
                    final c = AcademyTrack.summary(n['id'].toString(), nodes);
                    return 'الوحدات: ${c['units']} • الدروس: ${c['lessons']} • المهارات: ${c['skills']} • المدة المحسوبة: ${AcademyDuration.format(c['seconds'] ?? ((c['minutes'] ?? 0) * 60))}\n'
                        'متطلبات الدخول: ${(n['entryRequirements']?.toString() ?? '').trim().isEmpty ? 'غير محددة' : n['entryRequirements']}';
                  }())),
            if (n['type'] == 'course' || n['type'] == 'unit')
              HorizonListRow(
                  title: const Text('الموارد'),
                  subtitle: Text(AcademyResources.clean(n['resources']).isEmpty
                      ? 'لا موارد بعد'
                      : AcademyResources.clean(n['resources'])
                          .map((r) => r['ref']!.isEmpty
                              ? r['title']!
                              : '${r['title']} — ${r['ref']}')
                          .join('\n'))),
            if (n['type'] == 'track')
              HorizonListRow(
                  title: const Text('الإصدار المنشور'),
                  subtitle: Text(n['publishedRevision'] == null
                      ? 'لم يُنشر بعد'
                      : 'الإصدار ${n['publishedRevision']}')),
            if (n['type'] == 'week') ...[
              HorizonListRow(
                  title: const Text('ساعات التعلم المحسوبة'),
                  subtitle: Text(
                      'ساعات من الدروس: ${(AcademyWeeks.seconds(n['id'].toString(), nodes) / 3600).toStringAsFixed(2)} • '
                      'الهدف: ${n['targetHours'] ?? 'غير محدد'} • النقاط: ${n['achievementPoints'] ?? 'غير محددة'}')),
              if (widget.canEdit)
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                        onPressed: saving ? null : () => _redistributeWeek(n),
                        icon: const Icon(Icons.schedule_send_outlined),
                        label: const Text(
                            'توزيع الدروس غير المنشورة على الأسبوع التالي'))),
            ],
            if (n['type'] == 'unit')
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: HorizonFlow(spacing: 6, children: [
                    OutlinedButton.icon(
                        onPressed: !widget.canEdit ||
                                saving ||
                                n['status'] == 'published'
                            ? null
                            : () => _shiftUnit(n, -1),
                        icon: const Icon(Icons.arrow_upward),
                        label: const Text('أعلى')),
                    OutlinedButton.icon(
                        onPressed: !widget.canEdit ||
                                saving ||
                                n['status'] == 'published'
                            ? null
                            : () => _shiftUnit(n, 1),
                        icon: const Icon(Icons.arrow_downward),
                        label: const Text('أسفل')),
                  ])),
            if (n['type'] == 'course') ...[
              HorizonListRow(
                  title: const Text('ملخص الدورة'),
                  subtitle: Text(() {
                    final c = AcademyTrack.summary(n['id'].toString(), nodes);
                    return 'الوحدات: ${c['units']} • الدروس: ${c['lessons']} • المهارات: ${c['skills']} • المدة المحسوبة: ${AcademyDuration.format(c['seconds'] ?? ((c['minutes'] ?? 0) * 60))}';
                  }())),
              if (widget.canEdit)
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    const AcademyCloudGovernanceScreen(
                                        initialType: 'course'))),
                        icon: const Icon(Icons.cloud_done_outlined),
                        label: const Text(
                            'تأليف واعتماد دورة مؤسسية (سجل خادمي مستقل)'))),
              if (widget.canEdit)
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                        onPressed: saving ? null : () => _copyCourse(n),
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('نسخ الدورة كمسودة'))),
            ],
            if (n['type'] == 'program') ...[
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  const AcademyProgramAdmissionsScreen())),
                      icon: const Icon(Icons.how_to_reg_outlined),
                      label: const Text('بوابة الالتحاق المؤسسي بالبرامج'))),
              if (widget.canEdit)
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    const AcademyCloudGovernanceScreen(
                                        initialType: 'program'))),
                        icon: const Icon(Icons.verified_user_outlined),
                        label: const Text(
                            'إدارة اعتماد البرنامج على الخادم (مستقل عن هذه النسخة المحلية)'))),
              HorizonListRow(
                  title: const Text('المدرّسون'),
                  subtitle: Text(
                      AcademyProgram.cleanInstructors(n['instructors']).isEmpty
                          ? 'غير محددين'
                          : AcademyProgram.cleanInstructors(n['instructors'])
                              .join('، '))),
              HorizonListRow(
                  title: const Text('خطة تقديم البرنامج'),
                  subtitle: Text(
                      'النمط: ${AcademyProgram.deliveryModes[n['deliveryMode']] ?? 'لم يحدد'} • '
                      'المقاعد المخططة: ${n['seatCapacity'] ?? 'غير محددة'}\n'
                      'البداية: ${n['startDate']?.toString().isNotEmpty == true ? n['startDate'] : 'غير محددة'} • '
                      'النهاية: ${n['endDate']?.toString().isNotEmpty == true ? n['endDate'] : 'غير محددة'} • '
                      'آخر موعد للالتحاق: ${n['enrollmentDeadline']?.toString().isNotEmpty == true ? n['enrollmentDeadline'] : 'غير محدد'}')),
              HorizonListRow(
                  title: const Text('المحتوى المخطط للبرنامج'),
                  subtitle: Text(() {
                    final summary =
                        AcademyProgram.outline(n['id'].toString(), nodes);
                    return 'الدورات: ${summary['courses']} • الوحدات: ${summary['units']} • '
                        'الدروس: ${summary['lessons']} • المدة: ${AcademyDuration.format(summary['seconds'] ?? 0)}';
                  }())),
              HorizonListRow(
                  title: const Text(
                      'تقدم البرنامج من الدروس المكتملة على هذا الجهاز'),
                  subtitle: Text(() {
                    final pr = AcademyProgram.progress(
                        n['id'].toString(), nodes, lessonProgress);
                    return 'مكتمل ${pr['completed']} من ${pr['lessons']} • ${pr['percent']}%\n'
                        '${AcademyProgram.certificateStatus(progress: pr, threshold: AcademyProgram.completionPercent(n['completionPercent']), certificateTitle: n['certificateTitle']?.toString() ?? '')}\nالتأهل المعروض محلي ولا يعد شهادة رسمية معتمدة.';
                  }())),
            ],
            if (AcademyTree.cleanTags(n['tags']).isNotEmpty)
              HorizonFlow(spacing: 6, children: [
                for (final t in AcademyTree.cleanTags(n['tags']))
                  HorizonInfoChip(label: Text(t))
              ]),
            if ((n['description']?.toString() ?? '').isNotEmpty)
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SelectableText(n['description'].toString())),
            if ((n['outcome']?.toString() ?? '').isNotEmpty)
              HorizonListRow(
                  title: const Text('مخرج التعلم / معيار الإتقان'),
                  subtitle: SelectableText(n['outcome'].toString())),
            if (n['type'] == 'lesson') ...[
              if (!previewLearner)
                HorizonListRow(
                    title: const Text('تعليمات المعلم'),
                    subtitle: Text(
                        n['teacherInstructions']?.toString() ?? 'لا توجد بعد')),
              HorizonListRow(
                  title: const Text('علامة الإتقان'),
                  subtitle: Text(n['masteryPercent'] == null
                      ? 'غير محددة'
                      : '${n['masteryPercent']}%')),
              HorizonListRow(
                  title: const Text('الأنشطة'),
                  subtitle: Text(
                      AcademyLessons.cleanActivities(n['activities']).isEmpty
                          ? 'لا أنشطة بعد'
                          : AcademyLessons.cleanActivities(n['activities'])
                              .join('\n'))),
              HorizonListRow(
                  title: const Text('التقييم المرتبط'),
                  subtitle: Text(
                      (n['linkedAssessmentId']?.toString().trim() ?? '').isEmpty
                          ? 'غير مرتبط'
                          : n['linkedAssessmentId'].toString())),
              HorizonListRow(
                  title: const Text('فيديو الدرس'),
                  subtitle: Text(AcademyLessons.cleanVideoUrl(n['videoUrl']) ??
                      'لا يوجد فيديو')),
              HorizonListRow(
                  title: const Text('نسخة المحتوى'),
                  subtitle: Text('${n['contentVersion'] ?? 1}')),
              HorizonListRow(
                  title: const Text('المهارة المرتبطة'),
                  subtitle: Text(n['linkedSkillId'] == null
                      ? 'بلا'
                      : (nodes
                              .where((s) => s['id'] == n['linkedSkillId'])
                              .map((s) => s['title'].toString())
                              .firstOrNull ??
                          'غير موجودة'))),
            ],
            if (AcademyLessons.metaTypes.contains(n['type']))
              HorizonListRow(
                  title: const Text('المؤلف والمستوى'),
                  subtitle: Text(
                      '${(n['author']?.toString() ?? '').isEmpty ? 'غير محدد' : n['author']} · ${AcademyLessons.levelLabel(n['level'])}')),
            if (n['type'] == 'skill') ...[
              HorizonListRow(
                  title: const Text('أدلة التطبيق'),
                  subtitle: Text(
                      AcademySkills.cleanSteps(n['applicationSteps']).isEmpty
                          ? 'لا أدلة بعد'
                          : AcademySkills.cleanSteps(n['applicationSteps'])
                              .join('\n'))),
              HorizonListRow(
                  title: const Text('مستويات الإتقان'),
                  subtitle: Text(
                      AcademySkills.levelLines(n['masteryLevels']).isEmpty
                          ? 'لم تُحدَّد بعد'
                          : AcademySkills.cleanLevels(n['masteryLevels'])
                              .map((l) => '${l['title']}: ${l['threshold']}%')
                              .join('\n'))),
              HorizonListRow(
                  title: const Text('الدروس التي تعلّم هذه المهارة'),
                  subtitle: Text(() {
                    final rows =
                        AcademySkills.linkedLessons(n['id'].toString(), nodes);
                    return rows.isEmpty
                        ? 'لا دروس مرتبطة بعد'
                        : rows.map((r) => r['title']).join('\n');
                  }())),
            ],
            if (n['type'] == 'skill')
              HorizonListRow(
                  title: const Text('المشاريع المرتبطة'),
                  subtitle: Text(() {
                    final linked =
                        AcademySkills.cleanProjects(n['linkedProjects']);
                    if (linked.isEmpty) return 'لا مشاريع بعد';
                    final lines = [
                      for (final p in linked) '${p['title']} (${p['id']})'
                    ];
                    final known = projectIds;
                    final missing = known == null
                        ? const <String>[]
                        : AcademySkills.unknownProjects(
                            n['linkedProjects'], known);
                    if (missing.isNotEmpty) {
                      lines.add('غير موجودة في مشاريعك: ${missing.join('، ')}');
                    }
                    return lines.join('\n');
                  }())),
            if (n['type'] == 'lesson' || n['type'] == 'skill') ...[
              HorizonListRow(
                  title: const Text('المتطلبات السابقة'),
                  subtitle: Text(() {
                    final d = AcademySkills.dependencies(
                        n['id'].toString(), links, nodes);
                    return d.requires.isEmpty
                        ? 'لا متطلبات'
                        : d.requires.join('\n');
                  }())),
              HorizonListRow(
                  title: const Text('يفتح بعده'),
                  subtitle: Text(() {
                    final d = AcademySkills.dependencies(
                        n['id'].toString(), links, nodes);
                    return d.unlocks.isEmpty
                        ? 'لا شيء بعده'
                        : d.unlocks.join('\n');
                  }())),
            ],
            if ((n['body']?.toString() ?? '').isNotEmpty)
              HorizonListRow(
                  title: const Text('المحتوى'),
                  subtitle: SelectableText(n['body'].toString())),
            if ((n['sourceRef']?.toString() ?? '').isNotEmpty)
              HorizonListRow(
                  title: const Text('المصدر'),
                  subtitle: SelectableText(n['sourceRef'].toString())),
            if (n['type'] == 'lesson' &&
                status == 'published' &&
                !isArchived &&
                AcademyCurriculum.isVisible(n['id'].toString(), nodes))
              HorizonListRow(
                  leading: const Icon(Icons.school_outlined),
                  title: const Text('تقدم دراسة هذا الدرس'),
                  subtitle: const Text(
                      'حالة إنجاز شخصية محفوظة على هذا الجهاز؛ ليست درجة إتقان.'),
                  trailing: SizedBox(
                      width: 195,
                      child: AcademySelectField<int>(
                        label: 'التقدم',
                        icon: Icons.task_alt_outlined,
                        value: lessonProgress
                                .where((r) => r['id'] == n['id'])
                                .firstOrNull?['status'] as int? ??
                            0,
                        options: {
                          for (var i = 0;
                              i < LessonProgress.statuses.length;
                              i++)
                            i: LessonProgress.statuses[i]
                        },
                        enabled: !saving,
                        onChanged: (v) {
                          if (v != null) {
                            _updateLessonProgress(n['id'].toString(), v);
                          }
                        },
                      ))),
            if (n['type'] == 'lesson' &&
                AcademyCurriculum.isVisible(n['id'].toString(), nodes))
              FilledButton.icon(
                  icon: const Icon(Icons.chrome_reader_mode_outlined),
                  label: const Text('فتح الدرس والملاحظات'),
                  onPressed: () async {
                    await Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => LessonReadingScreen(
                                store: widget.store,
                                lessonId: n['id'].toString(),
                                canManageAttachments: widget.canEdit)));
                    if (mounted) setState(_load);
                  }),
            Row(children: [
              const Icon(Icons.timer_outlined, size: 17),
              Text(
                  ' ${AcademyDuration.format(AcademyDuration.seconds(n))} مخططة'),
            ]),
            if (widget.canEdit && status == 'approved')
              HorizonPanel(
                  padding: EdgeInsets.zero,
                  variant: HorizonPanelVariant.filled,
                  child: HorizonListRow(
                      leading: Icon(publishBlockers.isEmpty
                          ? Icons.verified_outlined
                          : Icons.report_problem_outlined),
                      title: const Text('جاهزية النشر المحلي'),
                      subtitle: Text(publishBlockers.isEmpty
                          ? 'استوفى شروط فحص المحتوى والتبعيات المحلي'
                          : publishBlockers.join(' • ')))),
            if (widget.canEdit)
              Wrap(spacing: 6, runSpacing: 4, children: [
                OutlinedButton.icon(
                    onPressed: saving ? null : () => _edit(n),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('تعديل')),
                OutlinedButton.icon(
                    onPressed: saving ? null : () => _archive(n),
                    icon: Icon(
                        isArchived ? Icons.restore : Icons.archive_outlined),
                    label: Text(isArchived ? 'استعادة' : 'أرشفة')),
                if (!isArchived)
                  PopupMenuButton<String>(
                      constraints: const BoxConstraints(
                          minWidth: 210, maxWidth: 350, maxHeight: 430),
                      position: PopupMenuPosition.under,
                      tooltip: 'دورة مراجعة المحتوى',
                      onSelected: (s) => _changeState(n, s),
                      itemBuilder: (_) => [
                            for (final s in AcademyCurriculum.states)
                              if (AcademyCurriculum.allowedTransitions[status]
                                      ?.contains(s) ==
                                  true)
                                AcademyPremiumMenu.action<String>(
                                    s,
                                    AcademyCurriculum.stateLabels[s]!,
                                    Icons.rule_rounded)
                          ],
                      child: const Chip(
                          avatar: Icon(Icons.rule_outlined),
                          label: Text('تغيير حالة المراجعة'))),
              ]),
          ],
        ));
  }

  Widget _linksView() {
    final shownLinks = widget.canEdit
        ? links
        : links
            .where((l) =>
                AcademyCurriculum.isVisible(
                    l['beforeId']?.toString() ?? '', nodes) &&
                AcademyCurriculum.isVisible(
                    l['afterId']?.toString() ?? '', nodes))
            .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HorizonPanel(
          padding: EdgeInsets.zero,
          variant: HorizonPanelVariant.filled,
          child: const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                  'المتطلبات السابقة تربط درساً أو مهارة بما يجب تعلمه قبلها.\n'
                  'يُرفض التكرار والارتباط الدائري، ولا تتغير حالة إكمال الدرس آلياً.'))),
      if (widget.canEdit)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                  'الروابط المعروضة هنا محلية. سياسات القفل المؤسسية مستقلة '
                  'ولا تصبح نافذة قبل اعتمادها عبر Firebase.'),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          final courses = nodes
                              .where((n) =>
                                  n['type'] == 'course' &&
                                  n['archived'] != true)
                              .toList();
                          if (courses.isEmpty) {
                            _notice('أنشئ دورة قبل فتح الإدارة المؤسسية');
                            return;
                          }
                          String selected = courses.first['id'].toString();
                          final id = await horizonShowDialog<String>(
                              context: context,
                              builder: (dialog) => StatefulBuilder(
                                  builder: (dialog, update) => AlertDialog(
                                          title: const Text(
                                              'اختر الدورة المنشورة على الخادم'),
                                          content:
                                              AcademyDropdownFormField<String>(
                                                  initialValue: selected,
                                                  isExpanded: true,
                                                  items: [
                                                    for (final row in courses)
                                                      DropdownMenuItem(
                                                          value: row['id']
                                                              .toString(),
                                                          child: Text(
                                                              row['title']
                                                                  .toString()))
                                                  ],
                                                  onChanged: (value) => update(
                                                      () => selected =
                                                          value ?? selected)),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(dialog),
                                                child: const Text('إلغاء')),
                                            FilledButton(
                                                onPressed: () => Navigator.pop(
                                                    dialog, selected),
                                                child: const Text('فتح المركز'))
                                          ])));
                          if (id == null || !mounted) return;
                          final selectedCourse =
                              courses.firstWhere((r) => r['id'] == id);
                          bool descendant(String lessonId) {
                            final byId = {
                              for (final n in nodes) n['id'].toString(): n
                            };
                            var current = byId[lessonId], depth = 0;
                            while (current != null && depth++ < 15) {
                              if (current['id'] == id) return true;
                              final parent = current['parentId'];
                              current = parent == null
                                  ? null
                                  : byId[parent.toString()];
                            }
                            return false;
                          }

                          final localLessonIds = {
                            for (final n in nodes)
                              if (n['type'] == 'lesson' &&
                                  descendant(n['id'].toString()))
                                n['id'].toString()
                          };
                          final imported = [
                            for (final l in links)
                              if (localLessonIds.contains(l['beforeId']) &&
                                  localLessonIds.contains(l['afterId']))
                                Map<String, dynamic>.from(l)
                          ];
                          await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => AcademyPrerequisitesScreen(
                                  courseId: id,
                                  courseTitle:
                                      selectedCourse['title'].toString(),
                                  legacyLinks: imported)));
                        },
                  icon: const Icon(Icons.account_tree_outlined),
                  label: const Text('مركز التحكم المؤسسي بالمتطلبات السابقة')),
            ])),
      if (widget.canEdit)
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
                onPressed: saving ? null : _addLink,
                icon: const Icon(Icons.add_link),
                label: const Text('رابط متطلب جديد'))),
      if (shownLinks.isEmpty)
        const HorizonListRow(title: Text('لا توجد متطلبات سابقة مسجلة')),
      for (final item in shownLinks)
        HorizonListRow(
            leading: const Icon(Icons.account_tree_outlined),
            title: Text(_titleFor(item['beforeId']?.toString())),
            subtitle:
                Text('مطلوب قبل: ${_titleFor(item['afterId']?.toString())}'),
            trailing: widget.canEdit
                ? IconButton(
                    tooltip: 'فصل الرابط',
                    icon: const Icon(Icons.link_off_outlined),
                    onPressed: () => _removeLink(item))
                : null),
    ]);
  }

  Widget _importView() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const HorizonPanel(
            padding: EdgeInsets.zero,
            variant: HorizonPanelVariant.filled,
            child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('استيراد منهج مؤسسي بصيغة JSON الخاصة بالاستوديو.\n'
                    'كل سجل يحتفظ بمعرّفه وتبعيته؛ الاستيراد يضيف الجديد فقط، '
                    'ولا يستبدل السجلات الموجودة أو الملفات الشخصية.'))),
        HorizonFlow(spacing: 10, runSpacing: 8, children: [
          OutlinedButton.icon(
              onPressed: _export,
              icon: const Icon(Icons.copy_all_outlined),
              label: const Text('نسخ نسخة المنهج JSON')),
          if (widget.canEdit)
            FilledButton.icon(
                onPressed: saving ? null : _import,
                icon: const Icon(Icons.file_upload_outlined),
                label: const Text('استيراد ملف ومراجعة الدمج')),
        ]),
        const SizedBox(height: 14),
        if (widget.canEdit)
          HorizonFlow(spacing: 10, runSpacing: 8, children: [
            OutlinedButton.icon(
                icon: const Icon(Icons.sync_outlined),
                label: const Text('مزامنة المناهج واستعادة النسخ السحابية'),
                onPressed: saving
                    ? null
                    : () async {
                        await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => CurriculumWorkspaceSyncScreen(
                                    store: widget.store)));
                        if (mounted) setState(_load);
                      }),
            OutlinedButton.icon(
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('مركز الاستيراد المؤسسي بموافقة مستقلة'),
                onPressed: saving
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => CurriculumImportCenterScreen(
                            local: AcademyImport(nodes: nodes, links: links),
                            store: widget.store)))),
            OutlinedButton.icon(
                icon: const Icon(Icons.history_outlined),
                label: const Text('سجل الاستيرادات المحلية'),
                onPressed: saving ? null : _importAuditHistory),
          ]),
        const SizedBox(height: 14),
        const Text(
            'الاستيراد المحلي يؤلف مسودات على هذا الجهاز. الاستيراد المؤسسي يتم عبر Firebase بموافقة مستقلة، ويُنشئ مسودات فقط دون نشر. يجب الاحتفاظ بنسخة احتياطية قبل التغييرات الكبيرة.'),
      ]);

  Future<void> _history() async {
    if (!widget.canEdit || saving || readError != null) return;
    final selected = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إصدارات المنهج — معاينة قبل الاستعادة'),
                content: SizedBox(
                    width: 660,
                    height: 400,
                    child: revisions.isEmpty
                        ? const Center(
                            child: HorizonInlineEmpty('لا توجد إصدارات محفوظة بعد'))
                        : HorizonListView.children(children: [
                            for (final row in revisions.reversed)
                              HorizonListRow(
                                  title: Text(row['reason'].toString()),
                                  subtitle: Text(row['at'].toString()),
                                  trailing: TextButton(
                                      onPressed: () => Navigator.pop(ctx, row),
                                      child: const Text('مقارنة')))
                          ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
    if (selected == null || !mounted) return;
    try {
      // Read all references again before presenting the preview. Preserve
      // their exact serialized values as optimistic concurrency guards.
      final dependencyKeys = [
        LessonProgress.key,
        LessonReading.key,
        LessonAttachments.key,
        KnowledgeStudio.key,
        ObjectiveQuiz.questionsKey,
        ObjectiveQuiz.attemptsKey,
      ];
      final originalRaw = <String, String?>{
        for (final key in dependencyKeys) key: widget.store.read(key),
      };
      if (widget.store.read(AcademyCurriculum.nodesKey) != rawNodes ||
          widget.store.read(AcademyCurriculum.linksKey) != rawLinks ||
          widget.store.read(CurriculumRevisions.key) != rawRevisions) {
        throw StateError(
            'تغير المنهج أو سجل نسخه أثناء فتح الشاشة؛ حدّث البيانات أولاً');
      }
      final references = {
        for (final key in dependencyKeys) key: widget.store.readRecords(key),
      };
      for (final pair in [
        (
          LessonProgress.validate(references[LessonProgress.key]!),
          'تقدم الدروس'
        ),
        (
          LessonReading.validate(references[LessonReading.key]!),
          'ملاحظات القراءة'
        ),
        (
          LessonAttachments.validate(references[LessonAttachments.key]!),
          'المرفقات'
        ),
        (
          KnowledgeStudio.validate(references[KnowledgeStudio.key]!),
          'الملخصات'
        ),
      ]) {
        if (pair.$1.isNotEmpty) {
          throw FormatException('${pair.$2}: ${pair.$1.first}');
        }
      }
      ExtendedBackupValidation.validate(
          ObjectiveQuiz.attemptsKey, references[ObjectiveQuiz.attemptsKey]!);
      for (final question in references[ObjectiveQuiz.questionsKey]!) {
        final issue = ObjectiveQuiz.validate(question);
        if (issue != null) throw FormatException('بنك الأسئلة: $issue');
      }
      final candidate = CurriculumRevisions.restore(selected);
      final preview = CurriculumRestoreGuard.preview(
        currentNodes: nodes,
        currentLinks: links,
        target: candidate,
        progress: references[LessonProgress.key]!,
        reading: references[LessonReading.key]!,
        attachments: references[LessonAttachments.key]!,
        summaries: references[KnowledgeStudio.key]!,
        questions: references[ObjectiveQuiz.questionsKey]!,
        attempts: references[ObjectiveQuiz.attemptsKey]!,
      );
      if (!mounted) return;
      final approval = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text(preview.canRestore
                      ? 'تأكيد استعادة إصدار المنهج'
                      : 'الاستعادة محظورة لحماية بيانات التعلم'),
                  content: SizedBox(
                      width: 650,
                      child: SingleChildScrollView(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                            Text(
                                'ستُضاف ${preview.addedIds.length} عقدة، وتُزال '
                                '${preview.removedIds.length}، وتتغير ${preview.changedIds.length}.\n'
                                'روابط المتطلبات: ${preview.addedLinkIds.length} إضافة، '
                                '${preview.removedLinkIds.length} إزالة، '
                                '${preview.changedLinkIds.length} تعديل.'),
                            if (preview.removedIds.isNotEmpty)
                              Text(
                                  'معرّفات العناصر التي ستُزال: ${preview.removedIds.take(12).join('، ')}'),
                            if (preview.blockers.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text('أسباب المنع:',
                                  style: TextStyle(
                                      color: Theme.of(ctx).colorScheme.error,
                                      fontWeight: FontWeight.bold)),
                              for (final issue in preview.blockers)
                                Text('• $issue'),
                            ],
                            if (preview.warnings.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const Text('تنبيهات تستدعي المراجعة:'),
                              for (final issue in preview.warnings)
                                Text('• $issue'),
                            ],
                            const SizedBox(height: 12),
                            const Text(
                                'ستُحفظ الحالة الحالية في سجل الإصدارات أولاً. '
                                'لن تُحذف درجات الطالب أو ملاحظاته. هذا فحص محلي، '
                                'وليس اعتماداً مؤسسياً أو صلاحية خادم.'),
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: preview.canRestore && preview.hasChanges
                            ? () => Navigator.pop(ctx, true)
                            : null,
                        child: const Text('تأكيد الاستعادة')),
                  ]));
      if (approval == true && mounted) {
        final done = await _commit(candidate.nodes, candidate.links,
            reason: 'استعادة إصدار ${selected['id']} بعد مقارنة التبعيات',
            expectedUnchanged: originalRaw);
        if (done) {
          _notice(
              'استُعيد المنهج مع حفظ نسخة الحالة السابقة وحماية مراجع التعلم');
        }
      }
    } catch (e) {
      _notice(
          'تعذّر معاينة الاستعادة بأمان؛ لم تتغير البيانات: ${describeError(e)}');
    }
  }

  Widget _trackGovernance() {
    final tracks = nodes
        .where((n) => n['type'] == 'track' && n['archived'] != true)
        .toList();
    final needingWork = tracks
        .where((n) => AcademyTrack.publishIssues(n, nodes).isNotEmpty)
        .toList();
    final publishedLocally =
        tracks.where((n) => n['status'] == 'published').length;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('إدارة المسارات التعليمية',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 6),
              const Text(
                  'ملخص بناء المسارات وملاحظات الجاهزية من المنهج المحلي فقط؛ الاعتماد الخادمي مستقل ولا يثبت درجات أو إنجازات الطلاب.'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Chip(label: Text('المسارات المحلية: ${tracks.length}')),
                Chip(label: Text('منشورة محليًا: $publishedLocally')),
                Chip(label: Text('تحتاج استكمالًا: ${needingWork.length}')),
                if (widget.canEdit)
                  OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  const AcademyCloudGovernanceScreen(
                                      initialType: 'track'))),
                      icon: const Icon(Icons.cloud_done_outlined),
                      label: const Text('تأليف واعتماد المسارات خادميًا')),
              ]),
              for (final track in tracks.take(8))
                Builder(builder: (context) {
                  final id = track['id'].toString();
                  final summary = AcademyTrack.summary(id, nodes);
                  final issues = AcademyTrack.publishIssues(track, nodes);
                  return ListTile(
                    dense: true,
                    title: Text(track['title']?.toString() ?? id),
                    subtitle: Text(
                        'دروس محلية: ${summary['lessons']} • مهارات: ${summary['skills']} • '
                        'زمن الدروس: ${summary['minutes']} دقيقة\n'
                        '${issues.isEmpty ? 'متطلبات النشر المحلي مستوفاة' : issues.join(' • ')}'),
                    isThreeLine: true,
                    leading: Icon(issues.isEmpty
                        ? Icons.check_circle_outline
                        : Icons.info_outline),
                  );
                }),
              if (tracks.length > 8)
                Text(
                    'تظهر أول 8 مسارات من ${tracks.length}؛ القائمة الكاملة أدناه.'),
            ])));
  }

  Widget _domainPortfolio() {
    final report = AcademyDomainPortfolio.summarize(nodes);
    final governance = AcademyDomainGovernance.summary(nodes);
    final evidenceRows =
        AcademyLearningAnalytics.fieldRows(nodes, lessonProgress);
    final evidence = {for (final row in evidenceRows) row['id'] as String: row};
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('محفظة المجالات التعليمية',
                    style: Theme.of(context).textTheme.titleLarge),
                OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => DomainOperationsScreen(
                              store: widget.store, canEdit: widget.canEdit)));
                      if (mounted) setState(_load);
                    },
                    icon: const Icon(Icons.tune),
                    label: const Text('مركز تشغيل المجالات')),
                OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) =>
                                const AcademyCloudGovernanceScreen())),
                    icon: const Icon(Icons.cloud_outlined),
                    label: const Text('الموافقات السحابية')),
                OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => const AcademyCloudGovernanceScreen(
                                initialType: 'department'))),
                    icon: const Icon(Icons.account_tree_outlined),
                    label: const Text('إدارة الأقسام التعليمية خادميًا')),
                OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => AcademyDepartmentsScreen(
                              store: widget.store, canEdit: widget.canEdit)));
                      if (mounted) setState(_load);
                    },
                    icon: const Icon(Icons.edit_note_outlined),
                    label:
                        const Text('استوديو الأقسام التعليمية المحلي الكامل')),
                OutlinedButton.icon(
                    onPressed: () =>
                        _showOfficialEvidence(specializations: false),
                    icon: const Icon(Icons.verified_user_outlined),
                    label: const Text('عرض أدلة التقييم والإنجاز الخادمية')),
                if (widget.canEdit)
                  OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  const AcademyOfficialResultsScreen())),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('إعداد واعتماد نتائج الطلاب وتصحيحها')),
                const SizedBox(height: 6),
                const Text(
                    'إحصاءات من بيانات المنهج المحفوظة؛ النشر لا يعني إثبات الإتقان.'),
                const Text(
                    'النشاط أدناه من انتقالات تقدم الدروس المحفوظة على هذا الملف المحلي فقط؛ لا يمثل نتائج طلاب المؤسسة أو تحققًا خارجيًا.'),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Chip(label: Text('المجالات: ${report.length}')),
                  Chip(
                      label: Text(
                          'تحتاج مراجعة: ${governance['requiringAttention']}')),
                  Chip(
                      label: Text(
                          'مخاطر عالية: ${AcademyDomainOperations.reviewQueue(nodes, severity: 'high').length}')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: AcademyDomainOperations.reviewQueueJson(
                                nodes)));
                        _notice(
                            'نُسخت قائمة مراجعة المجالات مرتبة حسب المخاطر');
                      },
                      icon: const Icon(Icons.rule_folder_outlined),
                      label: const Text('قائمة مراجعة المخاطر')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: AcademyDomainGovernance.jsonExport(nodes)));
                        _notice('نُسخ تقرير حوكمة المجالات المحلي');
                      },
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('تدقيق المجالات')),
                  Chip(
                      label: Text(
                          'الدروس: ${report.fold<int>(0, (n, r) => n + (r['lessons'] as int))}')),
                  Chip(
                      label: Text(
                          'المهارات: ${report.fold<int>(0, (n, r) => n + (r['skills'] as int))}')),
                  Chip(
                      label: Text(
                          'أحداث تقدم: ${evidenceRows.fold<int>(0, (n, r) => n + (r['activityEvents'] as int))}')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: jsonEncode({
                          'source': LessonProgress.key,
                          'scope': 'local_profile',
                          'verifiedExternally': false,
                          'fields': evidenceRows,
                        })));
                        _notice('نُسخت أدلة النشاط المحلي لكل مجال');
                      },
                      icon: const Icon(Icons.query_stats_outlined),
                      label: const Text('تصدير أدلة النشاط')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: AcademyDomainPortfolio.csv(report)));
                        _notice('نُسخ تقرير المجالات بصيغة CSV');
                      },
                      icon: const Icon(Icons.table_view_outlined),
                      label: const Text('نسخ CSV')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: AcademyDomainPortfolio.jsonExport(report)));
                        _notice('نُسخ تقرير المجالات بصيغة JSON');
                      },
                      icon: const Icon(Icons.data_object),
                      label: const Text('نسخ JSON')),
                ]),
                if (report.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text('لا توجد مجالات مسجلة بعد.')),
                if (AcademyDomainOperations.reviewQueue(nodes, severity: 'high')
                    .isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                          'الأولوية للمجالات عالية المخاطر؛ التقارير محلية ولا تمنح موافقة نشر.',
                          style: Theme.of(context).textTheme.bodySmall)),
                for (final row in report)
                  ListTile(
                    leading: Icon(row['archived'] == true
                        ? Icons.archive_outlined
                        : Icons.category_outlined),
                    title: Text(row['title'].toString()),
                    isThreeLine: true,
                    subtitle: Text(
                        'عناصر نشطة: ${row['active']} • منشورة: ${row['published']} • دروس: ${row['lessons']} • مهارات: ${row['skills']}\n'
                        'نشاط محلي: ${evidence[row['id']]?['activityEvents'] ?? 0} انتقال • إكمال مسجل: ${evidence[row['id']]?['completed'] ?? 0} • بلا حدث تاريخي: ${evidence[row['id']]?['legacyCompletions'] ?? 0}'),
                    trailing: row['withoutOutcome'] == 0
                        ? const Icon(Icons.check_circle_outline,
                            color: Colors.green)
                        : Tooltip(
                            message: 'دروس أو مهارات بلا مخرجات تعلم',
                            child: Chip(
                                label:
                                    Text('نواقص: ${row['withoutOutcome']}'))),
                  ),
              ],
            )));
  }

  Future<void> _specializationImportDialog() async {
    if (!widget.canEdit || readError != null) return;
    final controller = TextEditingController();
    Map<String, dynamic>? preview;
    String? sourceName;
    String? expectedNodes;
    String? expectedLinks;
    String? expectedRevisions;
    try {
      await showDialog<void>(
          context: context,
          builder: (dialogContext) => DiscardChangesGuard(
              controllers: [controller],
              child: StatefulBuilder(
                  builder: (dialogContext, update) => AlertDialog(
                        title:
                            const Text('استيراد التخصصات — JSON / CSV / Excel'),
                        content: SizedBox(
                            width: 600,
                            child: SingleChildScrollView(
                                child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                    'الأعمدة الإلزامية للجدول: id وtitle وparentId. تحفظ التخصصات الجديدة كمسودات فقط.'),
                                OutlinedButton.icon(
                                    onPressed: () async {
                                      try {
                                        final file = await FilePicker.platform
                                            .pickFiles(
                                                type: FileType.custom,
                                                allowedExtensions: [
                                                  'json',
                                                  'csv',
                                                  'xlsx'
                                                ],
                                                withData: true);
                                        if (file == null ||
                                            !dialogContext.mounted) {
                                          return;
                                        }
                                        final picked = file.files.single;
                                        final bytes = picked.bytes;
                                        if (bytes == null) {
                                          throw StateError(
                                              'لم تتوفر بيانات الملف للمعاينة');
                                        }
                                        final normalized =
                                            AcademySpecializationImportFormats
                                                .normalize(picked.name, bytes);
                                        update(() {
                                          controller.text = normalized;
                                          sourceName = picked.name;
                                          preview = null;
                                          expectedNodes = null;
                                        });
                                      } catch (error) {
                                        _notice(
                                            'تعذر قراءة الملف: ${describeError(error)}');
                                      }
                                    },
                                    icon: const Icon(Icons.attach_file),
                                    label: const Text(
                                        'اختيار ملف JSON أو CSV أو XLSX')),
                                if (sourceName != null)
                                  Text('المصدر: $sourceName'),
                                TextField(
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(
                                          TextLimits.long)
                                    ],
                                    controller: controller,
                                    maxLines: 8,
                                    onChanged: (_) => update(() {
                                          preview = null;
                                          expectedNodes = null;
                                        }),
                                    decoration: const InputDecoration(
                                        labelText:
                                            'البيانات الموحدة قبل المعاينة',
                                        border: OutlineInputBorder())),
                                if (preview != null) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                      'مقبول: ${(preview!['accepted'] as List).length} • مرفوض: ${(preview!['rejected'] as List).length} • مشكلات: ${(preview!['issues'] as List).length}'),
                                  // Icons, not '✗': the bundled Arabic font
                                  // has no such glyph.
                                  for (final row
                                      in (preview!['accepted'] as List).take(5))
                                    _previewLine(
                                        context,
                                        Icons.check_circle_outline,
                                        '${row['id']} — ${row['title']}'),
                                  for (final row
                                      in (preview!['rejected'] as List).take(5))
                                    _previewLine(context, Icons.cancel_outlined,
                                        '${row['reason']} (${row['index'] ?? '—'})',
                                        error: true),
                                  for (final issue
                                      in (preview!['issues'] as List).take(5))
                                    _previewLine(context,
                                        Icons.warning_amber_outlined, '$issue',
                                        error: true),
                                  const Text(
                                      'المعاينة بلا كتابة. يتوقف الاستيراد بالكامل إن وجدت أي مشكلة.'),
                                ],
                              ],
                            ))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(dialogContext),
                              child: const Text('إلغاء')),
                          OutlinedButton(
                              onPressed: () {
                                try {
                                  final n = widget.store
                                      .readRecords(AcademyCurriculum.nodesKey);
                                  final l = widget.store
                                      .readRecords(AcademyCurriculum.linksKey);
                                  final plan =
                                      AcademySpecializationImportService
                                          .prepare(controller.text, n, l);
                                  update(() {
                                    preview = plan;
                                    expectedNodes = widget.store
                                        .read(AcademyCurriculum.nodesKey);
                                    expectedLinks = widget.store
                                        .read(AcademyCurriculum.linksKey);
                                    expectedRevisions = widget.store
                                        .read(CurriculumRevisions.key);
                                  });
                                } catch (error) {
                                  _notice(
                                      'تعذرت المعاينة: ${describeError(error)}');
                                }
                              },
                              child: const Text('معاينة وتحليل التعارضات')),
                          FilledButton(
                              onPressed: preview?['ready'] == true
                                  ? () async {
                                      try {
                                        final count =
                                            await AcademySpecializationImportService
                                                .commit(widget.store,
                                                    controller.text,
                                                    canEdit: widget.canEdit,
                                                    expectedNodesRaw:
                                                        expectedNodes,
                                                    expectedLinksRaw:
                                                        expectedLinks,
                                                    expectedRevisionsRaw:
                                                        expectedRevisions);
                                        if (!mounted ||
                                            !dialogContext.mounted) {
                                          return;
                                        }
                                        Navigator.pop(dialogContext);
                                        setState(_load);
                                        _notice(
                                            'استُورد $count تخصصًا كمسودات محلية مع إصدار سابق قابل للاستعادة.');
                                      } catch (error) {
                                        _notice(
                                            'لم يتم الاستيراد: ${describeError(error)}');
                                      }
                                    }
                                  : null,
                              child: const Text('تأكيد الحفظ بعد المعاينة')),
                        ],
                      ))));
    } finally {
      controller.dispose();
    }
  }

  Widget _specializationGovernance() {
    final report = AcademyDualGovernance.export(nodes);
    final specializations = AcademyDualGovernance.rows(nodes)
        .where((r) => r['kind'] == 'discipline')
        .toList();
    final evidenceRows =
        AcademyLearningAnalytics.specializationRows(nodes, lessonProgress);
    final evidence = {for (final row in evidenceRows) row['id'] as String: row};
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('حوكمة المجالات والتخصصات',
                    style: Theme.of(context).textTheme.titleLarge),
                const Text(
                    'تقرير محلي للقراءة فقط؛ لا يمنح اعتمادًا أو صلاحية نشر على الخادم.'),
                const Text(
                    'مؤشرات النشاط مستندة إلى سجل انتقالات الدروس في الملف المحلي، وليست إنجازات طلاب موثّقة خارجيًا.'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Chip(label: Text('التخصصات: ${specializations.length}')),
                  OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  const AcademyCloudGovernanceScreen(
                                      initialType: 'department'))),
                      icon: const Icon(Icons.account_tree_outlined),
                      label: const Text('الأقسام التعليمية وتبعيات التخصصات')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => AcademyDepartmentsScreen(
                                    store: widget.store,
                                    canEdit: widget.canEdit)));
                        if (mounted) setState(_load);
                      },
                      icon: const Icon(Icons.account_tree_rounded),
                      label: const Text('المحرر المحلي للأقسام وربط التخصصات')),
                  OutlinedButton.icon(
                      onPressed: () =>
                          _showOfficialEvidence(specializations: true),
                      icon: const Icon(Icons.verified_user_outlined),
                      label: const Text('عرض الإنجازات المعتمدة خادميًا')),
                  if (widget.canEdit)
                    OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    const AcademyOfficialResultsScreen())),
                        icon: const Icon(Icons.fact_check_outlined),
                        label: const Text('إدارة أدلة التخصصات ونتائجها')),
                  if (widget.canEdit)
                    OutlinedButton.icon(
                        onPressed: _specializationImportDialog,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('استيراد JSON / CSV / XLSX')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: jsonEncode({
                          'source': LessonProgress.key,
                          'scope': 'local_profile',
                          'verifiedExternally': false,
                          'specializations': evidenceRows,
                        })));
                        _notice('نُسخت أدلة النشاط المحلي للتخصصات');
                      },
                      icon: const Icon(Icons.query_stats_outlined),
                      label: const Text('تصدير أدلة النشاط')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: AcademySpecializationImportService.exportCsv(
                                nodes)));
                        _notice('نُسخ CSV للتخصصات');
                      },
                      icon: const Icon(Icons.table_chart_outlined),
                      label: const Text('تصدير CSV')),
                  Chip(
                      label: Text(
                          'سجلات تحتاج متابعة: ${report['requiringAttention']}')),
                  Chip(label: Text('مخاطر عالية: ${report['high']}')),
                  OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: AcademyDualGovernance.jsonExport(nodes)));
                        _notice('نُسخ تقرير المجالات والتخصصات JSON');
                      },
                      icon: const Icon(Icons.copy_all_outlined),
                      label: const Text('تصدير تقرير مشترك')),
                ]),
                if (specializations.isEmpty)
                  const HorizonInlineEmpty('لا توجد تخصصات مسجلة.'),
                for (final row in specializations)
                  ListTile(
                    leading: Icon(row['severity'] == 'ok'
                        ? Icons.verified_outlined
                        : Icons.warning_amber_outlined),
                    title: Text('${row['title']}'),
                    isThreeLine: true,
                    subtitle: Text(
                        'المجال: ${row['fieldId']} • المسارات: ${row['trackCount']} • ملاحظات: ${(row['issues'] as List).length}\n'
                        'دروس: ${evidence[row['id']]?['lessons'] ?? 0} • قيد الدراسة: ${evidence[row['id']]?['started'] ?? 0} • إكمال مسجل: ${evidence[row['id']]?['completed'] ?? 0} • أحداث: ${evidence[row['id']]?['activityEvents'] ?? 0}'),
                    trailing: IconButton(
                        tooltip: 'معاينة تأثير الأرشفة',
                        icon: const Icon(Icons.account_tree_outlined),
                        onPressed: () {
                          final preview = AcademyDualGovernance.archivePreview(
                              nodes, '${row['id']}');
                          final descendants =
                              (preview['descendants'] as List).join('، ');
                          _notice(preview['allowed'] == true
                              ? 'لا توجد عناصر تابعة نشطة'
                              : 'لا تؤرشف قبل معالجة العناصر التابعة: $descendants');
                        }),
                  ),
              ],
            )));
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    final theme = Theme.of(context);
    final type = tab < AcademyCurriculum.types.length
        ? AcademyCurriculum.types[tab]
        : null;
    // Tracks have no level or duration of their own, so the generic filter would drop
    // every track under those filters. On the track tab they are applied through
    // AcademyTrack.filter instead, and the result is intersected with the generic list.
    final isTrackTab = type == 'track';
    final baseVisible = type == null
        ? <Map<String, dynamic>>[]
        : AcademyCurriculum.sortItems(
            AcademyCurriculum.filter(nodes,
                type: type,
                query: search,
                status: filterState,
                includeArchived: showArchived && !previewLearner,
                editor: widget.canEdit && !previewLearner,
                language: languageFilter,
                fieldId: fieldFilter,
                duration: isTrackTab ? 'all' : durationFilter,
                author: authorFilter,
                level: isTrackTab ? 'all' : levelFilter,
                skillId: skillFilter),
            sortMode);
    final trackIds =
        isTrackTab && (levelFilter != 'all' || durationFilter != 'all')
            ? AcademyTrack.matchingIds(nodes,
                level: levelFilter == 'all' ? null : levelFilter,
                band: durationFilter == 'all' ? null : durationFilter)
            : null;
    final visible = trackIds == null
        ? baseVisible
        : [
            for (final n in baseVisible)
              if (trackIds.contains(n['id'].toString())) n
          ];
    return Scaffold(
      appBar: AcademyAppBar(
          title: const Text('استوديو الأكاديمية والمناهج'),
          actions: [
            IconButton(
                tooltip: 'مساري التعليمي والدروس المتاحة',
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) =>
                            CurriculumLearningPathScreen(store: widget.store))),
                icon: const Icon(Icons.route_outlined)),
            if (widget.canEdit)
              IconButton(
                  tooltip: 'تقرير جودة المناهج وتغطية التعلم',
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => CurriculumQualityScreen(
                              store: widget.store, canEdit: widget.canEdit))),
                  icon: const Icon(Icons.analytics_outlined)),
            if (widget.canEdit)
              IconButton(
                  tooltip: 'إصدارات المنهج',
                  onPressed: saving ? null : _history,
                  icon: const Icon(Icons.history)),
            if (type != null)
              IconButton(
                  tooltip: 'إعدادات هذا القسم',
                  onPressed: () => _editSectionSettings(),
                  icon: const Icon(Icons.tune)),
            IconButton(
                tooltip: 'إعادة تحميل البيانات',
                onPressed: saving ? null : () => setState(_load),
                icon: const Icon(Icons.refresh_outlined)),
            IconButton(
                tooltip: 'تصدير JSON',
                onPressed: _export,
                icon: const Icon(Icons.ios_share_outlined)),
          ]),
      floatingActionButton: autoHideFab(
          widget.canEdit && type != null && readError == null
              ? FloatingActionButton.extended(
                  onPressed: saving ? null : () => _edit(),
                  icon: const Icon(Icons.add),
                  label: Text('إضافة ${AcademyCurriculum.titles[type]}'))
              : null),
      body: HorizonListView
          .children(padding: const EdgeInsets.all(16), children: [
        ReferenceHeroDeck(
          title: 'بناء المعرفة من مجال إلى مهارة',
          subtitle:
              'مناهج مترابطة • متطلبات سابقة • مراجعة ونشر محلي • تقارير فعلية',
          icon: Icons.school_outlined,
          actions: [
            ReferenceQuickAction(
                label: 'مساري التعليمي',
                icon: Icons.route_outlined,
                selected: true,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) =>
                        CurriculumLearningPathScreen(store: widget.store)))),
            if (widget.canEdit)
              ReferenceQuickAction(
                  label: 'تقرير جودة المناهج',
                  icon: Icons.analytics_outlined,
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => CurriculumQualityScreen(
                              store: widget.store, canEdit: widget.canEdit)))),
            if (widget.canEdit)
              ReferenceQuickAction(
                  label: 'الإصدارات والاستعادة',
                  icon: Icons.history_rounded,
                  onTap: saving ? null : _history),
          ],
        ),
        const SizedBox(height: 10),
        if (readError != null)
          HorizonNotice(
              icon: Icons.error_outline,
              title: readError!,
              body: 'حمايةً للبيانات، التعديل متوقف حتى معالجة السجلات.',
              isError: true),
        if (!widget.canEdit)
          const HorizonNotice(
              icon: Icons.visibility_outlined,
              title: 'وضع القراءة',
              body:
                  'تظهر العناصر المنشورة فقط. إدارة المناهج تتطلب صلاحية الإدارة.'),
        _overview(theme),
        if (tab == 0 && readError == null) ...[
          const SizedBox(height: 12),
          _domainPortfolio(),
        ],
        if (tab == 1 && readError == null) ...[
          const SizedBox(height: 12),
          _specializationGovernance(),
        ],
        if (tab == 2 && readError == null) ...[
          const SizedBox(height: 12),
          _trackGovernance(),
        ],
        if (tab == 3 && readError == null) ...[
          const SizedBox(height: 12),
          const HorizonHero(
              title: 'برامج الأكاديمية المؤسسية',
              subtitle: 'من إعداد وصف البرنامج واعتماده إلى دليل البرامج '
                  'والالتحاق ومتابعة الطلاب وفق صلاحيات المؤسسة.',
              icon: Icons.workspace_premium_outlined),
          const SizedBox(height: 12),
          HorizonPanel(
            variant: HorizonPanelVariant.outlined,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('مركز تشغيل البرامج',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              const Text(
                  'برامج المنهج المحلي مسودات منفصلة عن البرامج المنشورة '
                  'على الخادم. اعتمد وصف البرنامج أولًا، ثم استخدم دليل '
                  'الالتحاق للطلبات والمقاعد والمتابعة. لا تحدث مزامنة '
                  'تلقائية أو حجز مقاعد من النموذج المحلي.'),
              const SizedBox(height: 14),
              HorizonFlow(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                const AcademyProgramAdmissionsScreen())),
                    icon: const Icon(Icons.school_outlined),
                    label: const Text('الدليل الفاخر للبرامج والالتحاق')),
                if (widget.canEdit)
                  OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  const AcademyCloudGovernanceScreen(
                                      initialType: 'program'))),
                      icon: const Icon(Icons.verified_outlined),
                      label: const Text('إنشاء البرنامج واعتماد وصفه السحابي')),
                if (widget.canEdit)
                  OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  const AcademyCloudGovernanceScreen(
                                      initialType: 'course'))),
                      icon: const Icon(Icons.menu_book_outlined),
                      label: const Text('إدارة دورات البرامج المنشورة')),
              ]),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        AcademySelectField<int>(
          key: ValueKey('curriculum-unit-$tab'),
          label: 'الوحدة التخصصية',
          icon: Icons.account_tree_outlined,
          value: tab,
          options: {
            for (var i = 0; i < 11; i++)
              i: i < 9
                  ? AcademyCurriculum.titles[AcademyCurriculum.types[i]]!
                  : i == 9
                      ? 'المتطلبات السابقة'
                      : 'استيراد المناهج'
          },
          onChanged: (v) => setState(() {
            tab = v ?? 0;
            search = '';
            fieldFilter = 'all';
            durationFilter = 'all';
            authorFilter = '';
            levelFilter = 'all';
            skillFilter = 'all';
            _applyPrefs();
          }),
        ),
        const SizedBox(height: 12),
        if (type != null) ...[
          Wrap(spacing: 8, children: [
            ChoiceChip(
                label: const Text('العربية'),
                selected: displayLang == 'ar',
                onSelected: (_) => setState(() => displayLang = 'ar')),
            ChoiceChip(
                label: const Text('English'),
                selected: displayLang == 'en',
                onSelected: (_) => setState(() => displayLang = 'en')),
          ]),
          const SizedBox(height: 8),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              onChanged: (v) => setState(() => search = v),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'بحث في العناوين والمحتوى ومخرجات التعلم')),
          const SizedBox(height: 8),
          Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _curriculumFilter(
                    label: 'الحالة',
                    icon: Icons.rule_rounded,
                    value: filterState,
                    options: {
                      'all': 'كل الحالات',
                      for (final state in AcademyCurriculum.states)
                        state: AcademyCurriculum.stateLabels[state]!
                    },
                    onChanged: (v) => setState(() => filterState = v ?? 'all')),
                _curriculumFilter(
                    label: 'اللغة',
                    icon: Icons.translate_rounded,
                    value: languageFilter,
                    options: const {
                      'all': 'كل اللغات',
                      'translated': 'لها ترجمة إنجليزية',
                      'untranslated': 'بلا ترجمة إنجليزية'
                    },
                    onChanged: (v) =>
                        setState(() => languageFilter = v ?? 'all')),
                _curriculumFilter(
                    label: 'المجال',
                    icon: Icons.category_outlined,
                    value: (fieldFilter == 'all' ||
                            nodes.any((n) => n['id'] == fieldFilter))
                        ? fieldFilter
                        : 'all',
                    options: {
                      'all': 'كل المجالات',
                      for (final f in nodes.where(
                          (n) => n['type'] == 'field' && n['archived'] != true))
                        f['id'].toString(): f['title'].toString()
                    },
                    onChanged: (v) => setState(() => fieldFilter = v ?? 'all')),
                _curriculumFilter(
                    label: 'المدة',
                    icon: Icons.timer_outlined,
                    value: durationFilter,
                    options: const {
                      'all': 'كل المدد',
                      'short': 'حتى 15 دقيقة',
                      'medium': '16 إلى 45 دقيقة',
                      'long': 'أكثر من 45 دقيقة'
                    },
                    onChanged: (v) =>
                        setState(() => durationFilter = v ?? 'all')),
                SizedBox(
                    width: 190,
                    child: TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.short)
                        ],
                        onChanged: (v) => setState(() => authorFilter = v),
                        decoration: const InputDecoration(
                            labelText: 'المؤلف',
                            prefixIcon: Icon(Icons.person_search_outlined)))),
                _curriculumFilter(
                    label: 'المستوى',
                    icon: Icons.stairs_outlined,
                    value: levelFilter,
                    options: const {
                      'all': 'كل المستويات',
                      'beginner': 'مبتدئ',
                      'intermediate': 'متوسط',
                      'advanced': 'متقدم'
                    },
                    onChanged: (v) => setState(() => levelFilter = v ?? 'all')),
                _curriculumFilter(
                    label: 'المهارة',
                    icon: Icons.psychology_outlined,
                    value: (skillFilter == 'all' ||
                            nodes.any((n) => n['id'] == skillFilter))
                        ? skillFilter
                        : 'all',
                    options: {
                      'all': 'كل المهارات',
                      for (final skill in nodes.where(
                          (n) => n['type'] == 'skill' && n['archived'] != true))
                        skill['id'].toString(): skill['title'].toString()
                    },
                    onChanged: (v) => setState(() => skillFilter = v ?? 'all')),
                _curriculumFilter(
                    label: 'الترتيب',
                    icon: Icons.sort_rounded,
                    value: sortMode,
                    options: AcademyCurriculum.sortModes,
                    onChanged: (v) => setState(() => sortMode = v ?? 'order')),
                if (widget.canEdit)
                  FilterChip(
                      label: const Text('معاينة كالمتعلم'),
                      selected: previewLearner,
                      onSelected: (v) => setState(() => previewLearner = v)),
                if (widget.canEdit)
                  FilterChip(
                      label: const Text('إظهار المؤرشف'),
                      selected: showArchived,
                      onSelected: (v) => setState(() => showArchived = v)),
                Chip(label: Text('النتائج: ${visible.length}')),
              ]),
          if (visible.isEmpty)
            HorizonListRow(
                leading: const Icon(Icons.auto_stories_outlined),
                title: Text(widget.canEdit
                    ? 'لا توجد عناصر مطابقة'
                    : 'لا توجد عناصر منشورة'),
                subtitle: Text(widget.canEdit
                    ? 'ابدأ بالمجالات، ثم التخصصات، ثم المسارات وبقية المستويات.'
                    : 'لم يُعتمد محتوى للنشر في هذه الوحدة بعد.')),
          for (var i = 0; i < visible.length; i++)
            HorizonStaggerIn(
                key: ValueKey(visible[i]['id']),
                index: i,
                prefs: motionPrefs,
                child: _element(visible[i], theme)),
        ] else if (tab == 9)
          _linksView()
        else
          _importView(),
        const SizedBox(height: 90),
      ]),
    );
  }
}

Widget _previewLine(BuildContext context, IconData icon, String text,
    {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 18, color: error ? scheme.error : scheme.primary),
      const SizedBox(width: 6),
      Expanded(child: Text(text)),
    ]),
  );
}
