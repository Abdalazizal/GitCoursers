import '../catalog/section_view_preferences.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import '../academy/media_viewing_history.dart';
import '../home/home_resume.dart';
import '../academy/offline_study_packs.dart';
import '../academy/lesson_reading.dart';
import '../academy/lesson_attachments.dart';
import '../enterprise/requirement_tracker.dart';
import '../learning/review_policy.dart';
import '../enterprise/enterprise_draft_contract.dart';
import '../academy/curriculum_revisions.dart';
import '../academy/academy_curriculum.dart';
import '../knowledge/knowledge_studio.dart';
import '../knowledge/knowledge_editor_drafts.dart';
import '../knowledge/knowledge_templates.dart';
import '../calendar/academic_calendar.dart';
import '../library/library_catalog.dart';
import '../projects/project_tracker.dart';
import '../labs/science_models.dart';
import '../assessments/objective_quiz.dart';
import '../labs/network_link_model.dart';

/// Validates optional newer collections before a portable or cloud restore.
/// This does not claim to authenticate a backup; trusted inputs still require
/// normal account authorization and user confirmation.
class ExtendedBackupValidation {
  static void validate(String key, List<Map<String, dynamic>> records) {
    if (key == SectionViewPreferences.key) {
      final issues = SectionViewPreferences.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == DashboardVisualPrefs.key) {
      final issues = DashboardVisualPrefs.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == HomeResume.key) {
      final issues = HomeResume.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == MediaViewingHistory.key) {
      final issues = MediaViewingHistory.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == ReviewPolicy.key) {
      final errors = ReviewPolicy.validate(records);
      if (errors.isNotEmpty) throw FormatException(errors.first);
    } else if (key.startsWith('enterprise_drafts_v1_section_')) {
      for (final row in records) {
        if (row['title'] is! String ||
            (row['title'] as String).trim().isEmpty ||
            row['revision'] is! int ||
            (row['revision'] as int) < 1 ||
            row['status'] is! String ||
            !EnterpriseDraftContract.states.contains(row['status']) ||
            row['values'] is! Map ||
            row['history'] is! List ||
            DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null) {
          throw const FormatException(
              'مسودة مؤسسية غير صالحة في النسخة الاحتياطية');
        }
      }
    } else if (key.startsWith('enterprise_field_settings_v1_section_')) {
      final ids = <String>{};
      for (final row in records) {
        final id = row['id'];
        if (id is! String ||
            id.isEmpty ||
            !ids.add(id) ||
            row['label'] is! String ||
            (row['label'] as String).trim().isEmpty ||
            (row['label'] as String).length > 90 ||
            row['visible'] is! bool ||
            row['required'] is! bool ||
            row['order'] is! int ||
            (row['order'] as int) < 0 ||
            row['required'] == true && row['visible'] == false ||
            !const [8, 12, 16, 20, 24, 32].contains(row['cornerRadius']) ||
            row['fillColor'] is! String ||
            ((row['fillColor'] as String).isNotEmpty &&
                !RegExp(r'^[0-9a-fA-F]{6}$')
                    .hasMatch(row['fillColor'] as String))) {
          throw const FormatException('تخصيص حقول مؤسسي غير صالح');
        }
      }
    } else if (key == RequirementTracker.key) {
      for (final row in records) {
        if (!RegExp(r'^section_\d\d_item_\d\d$')
                .hasMatch(row['id']?.toString() ?? '') ||
            RequirementTracker.validate(row, {row['id'].toString()})
                .isNotEmpty) {
          throw const FormatException('دليل تتبع متطلب غير صالح');
        }
      }
    } else if (key == OfflineStudyPacks.key) {
      OfflineStudyPacks.validateLibrary(records);
    } else if (key == LessonAttachments.key) {
      final issues = LessonAttachments.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == LessonReading.key) {
      final issues = LessonReading.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == CurriculumRevisions.key) {
      CurriculumRevisions.validate(records);
    } else if (key == ProjectTracker.projectsKey) {
      final issues = ProjectTracker.validateProjects(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == ProjectTracker.tasksKey) {
      final issues = ProjectTracker.validateTasks(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == LibraryCatalog.itemsKey) {
      final issues = LibraryCatalog.validateItems(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == LibraryCatalog.annotationsKey) {
      final issues = LibraryCatalog.validateAnnotations(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == KnowledgeStudio.key) {
      final issues = KnowledgeStudio.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == KnowledgeEditorDrafts.key) {
      final issues = KnowledgeEditorDrafts.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == KnowledgeTemplates.key) {
      final issues = KnowledgeTemplates.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == AcademicCalendar.key) {
      final issues = AcademicCalendar.validate(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == AcademyCurriculum.nodesKey) {
      final issues = AcademyCurriculum.validateNodes(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == AcademyCurriculum.linksKey) {
      for (final row in records) {
        if (row['id'] is! String ||
            (row['id'] as String).isEmpty ||
            row['beforeId'] is! String ||
            row['afterId'] is! String) {
          throw const FormatException('رابط متطلب ناقص البيانات');
        }
      }
    } else if (key == ScienceModels.key) {
      final issues = ScienceModels.validateExperiments(records);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    } else if (key == ObjectiveQuiz.questionsKey) {
      for (final question in records) {
        final error = ObjectiveQuiz.validate(question);
        if (error != null) throw FormatException('بنك الأسئلة: $error');
        if (question['archived'] != null && question['archived'] is! bool) {
          throw const FormatException('قيمة أرشفة السؤال غير صالحة');
        }
      }
    } else if (key == ObjectiveQuiz.attemptsKey) {
      for (final attempt in records) {
        final total = attempt['total'];
        final correct = attempt['correct'];
        final percent = attempt['percent'];
        // Legacy attempts have no per-question evidence. New attempts must
        // contain a complete, nonduplicated snapshot before restore.
        final evidence = attempt['questionEvidence'];
        if (evidence != null) {
          if (evidence is! List ||
              evidence.length != total ||
              evidence.length > 2000) {
            throw const FormatException('دليل أسئلة الاختبار ناقص أو كبير');
          }
          final evidenceIds = <String>{};
          var evidenceCorrect = 0;
          for (final row in evidence) {
            if (row is! Map ||
                row['questionId'] is! String ||
                (row['questionId'] as String).isEmpty ||
                !evidenceIds.add(row['questionId'] as String) ||
                row['correct'] is! bool ||
                row['skillId'] is! String ||
                row['skillVersion'] is! String ||
                row['questionVersion'] is! String) {
              throw const FormatException('دليل اختبار موضوعي غير صالح');
            }
            if (row['correct'] == true) evidenceCorrect++;
            if ((row['skillId'] as String).isNotEmpty &&
                (DateTime.tryParse(row['skillVersion'] as String) == null ||
                    DateTime.tryParse(row['questionVersion'] as String) ==
                        null)) {
              throw const FormatException('نسخة مهارة أو سؤال غير صالحة');
            }
          }
          if (evidenceCorrect != correct) {
            throw const FormatException('درجة المحاولة لا تطابق دليل الأسئلة');
          }
        }
        if (attempt['grading'] != 'objective_auto' ||
            total is! int ||
            total <= 0 ||
            correct is! int ||
            correct < 0 ||
            correct > total ||
            percent is! int ||
            percent != (100 * correct / total).round() ||
            DateTime.tryParse(attempt['completedAt']?.toString() ?? '') ==
                null ||
            attempt['missed'] is! List ||
            (attempt['missed'] as List).length != total - correct ||
            attempt['bySubject'] is! Map) {
          throw const FormatException('نتيجة اختبار موضوعي غير صالحة');
        }
      }
    } else if (key == 'network_link_scenarios_v1') {
      for (final item in records) {
        final bandwidth = item['bandwidthMbps'];
        final distance = item['distanceKm'];
        final processing = item['processingMs'];
        final packet = item['packetBytes'];
        if (bandwidth is! num ||
            distance is! num ||
            processing is! num ||
            packet is! int) {
          throw const FormatException('قيم تجربة الشبكات غير صالحة');
        }
        final expected = NetworkLinkModel.calculate(
            bandwidthMbps: bandwidth.toDouble(),
            distanceKm: distance.toDouble(),
            packetBytes: packet,
            processingMs: processing.toDouble());
        final stored = item['totalMs'];
        if (stored is! num ||
            !stored.isFinite ||
            (stored - expected.totalMs).abs() > 0.000001) {
          throw const FormatException('نتيجة تجربة الشبكات غير متسقة');
        }
      }
    }
  }
}
