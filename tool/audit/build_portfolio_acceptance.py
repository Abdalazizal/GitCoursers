"""Phase 8: builds assets/data/portfolio_acceptance_first50.json and checks every
reference: implementation files exist, each test name appears verbatim as a
string literal in its file. Run from anywhere; exits 1 on any miss.

    python3 tool/audit/build_portfolio_acceptance.py
"""
import json, re, os, sys
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
os.chdir(ROOT)
req = json.load(open('assets/data/enterprise_requirements.json', encoding='utf-8'))
by_id = {r['id']: r for r in req}

def acceptance(rid):
    m = re.search(r'\*\*القبول القابل لإعادة الاختبار:\*\*\s*\*\*(.+?)\*\*', by_id[rid]['description'])
    return m.group(1).strip()

P = 'test/portfolio/'
def T(f, *names): return [(f, n) for n in names]
HOME = 'lib/features/home/home_module_screen.dart'
CUR = 'lib/features/academy/curriculum_studio_screen.dart'
KS = 'lib/features/knowledge/knowledge_studio_screen.dart'
LAB = 'lib/features/labs/lab_workspace_screen.dart'
TABS = 'lib/features/labs/lab_practice_tabs.dart'
QUIZ = 'lib/features/assessments/objective_quiz_screen.dart'
M = {}
def add(rid, impl, tests, note=''):
    M[rid] = dict(impl=impl, tests=tests, note=note)

# ---------------- section 01
add('section_01_item_01', ['lib/features/home/learner_dashboard_screen.dart', 'lib/core/home/home_hub.dart'],
  T('test/learner_dashboard_live_update_test.dart', 'task counts update live after the task is completed',
    'the dashboard shows the same counts after being closed and reopened',
    'a corrupt plan record shows a recovery message and is not overwritten',
    'a missing plan record opens without an error message'))
add('section_01_item_02', [HOME, 'lib/core/home/home_hub.dart'],
  T('test/home_metric_evidence_edges_test.dart', 'an empty source shows 0 / 0 and no percentage instead of a fake score',
    'an unreadable lesson graph makes the lessons metric unavailable') +
  T('test/home_phase01_metrics_test.dart', 'provenance is explicit; completion is not objective mastery',
    'a corrupt source is never displayed as trustworthy zero'))
add('section_01_item_03', [HOME, 'lib/core/academy/curriculum_skill_evidence.dart', 'lib/core/learning/lesson_progress.dart'],
  T('test/home_phase01_metrics_test.dart', 'provenance is explicit; completion is not objective mastery') +
  T('test/academy_reading_revisions_test.dart', 'prerequisites include transitive unmet lessons and never invent skill mastery',
    'checkpoint preserves notes and validates paragraph boundaries without awarding completion') +
  T('test/curriculum_skill_evidence_v375_test.dart', 'legacy and inconsistent attempts cannot assert skill completion'))
add('section_01_item_04', [HOME, 'lib/core/home/home_hub.dart'],
  T('test/home_plan_calendar_sync_test.dart', 'completion updates linked calendar but not unrelated sessions',
    'rescheduling preserves calendar hour and custom edits') +
  T('test/v404_calendar_reminders_test.dart', 'Reminder times are deterministic, ordered, and cancel when archived'),
  'أوقات التذكير محسوبة ومختبرة آليًا؛ وصول إشعار النظام الفعلي إلى الهاتف لم يُختبر آليًا.')
add('section_01_item_05', [HOME, 'lib/core/home/home_urgency.dart', 'lib/core/home/urgent_priority_engine.dart'],
  T('test/home_urgent_postpone_test.dart', 'postpones an overdue task keeping its ID and recording the reason',
    'a second postponement keeps the original date as postponedFrom',
    'invalid postponements are rejected without changing the source') +
  T('test/home_urgent_tasks_edges_test.dart', 'a non-boolean done value stays visible as unfinished, so an overdue task is never hidden'))
add('section_01_item_06', [HOME, 'lib/core/home/home_hub.dart', 'lib/core/home/home_activity_reference.dart'],
  T(P+'s01_home_acceptance_test.dart', 'a focus session carries both its practice start and its record time',
    'an event without a known practice time does not invent one',
    'a practice time after the record time is dropped as invalid',
    'the focus event opens its original session through the practice time'),
  'وقت الممارسة معروف لجلسات التركيز؛ المهام لا تحمل وقت ممارسة فلا يُختلق لها.')
add('section_01_item_07', [HOME, 'lib/core/home/home_recommendation_actions.dart', 'lib/core/home/home_recommendation_controls.dart'],
  T('test/home_recommendation_actions_test.dart', 'each suggestion type names its evidence',
    'accepting a lesson adds one linked task for today with its source',
    'accepting refuses a lesson that already has an unfinished task') +
  T('test/home_recommendation_controls_phase01_test.dart', 'dismissal lasts one day and never mutates a learning record'))
add('section_01_item_08', [HOME, 'lib/core/home/home_launch_shortcut.dart', 'lib/core/home/home_shortcut_context.dart'],
  T(P+'s01_home_acceptance_test.dart', 'the launcher can start only its four known actions',
    'a launcher shortcut that cannot run says why',
    'a launcher shortcut that can run opens its action',
    'in the list an unavailable shortcut is disabled with its reason and an available one opens') +
  T('test/home_launch_shortcut_test.dart', 'unknown, non-string and non-launchable values are refused') +
  T('test/v544_shortcut_advanced_test.dart', 'workflow rejects arbitrary code-like ids'),
  'الاختصارات إجراءات الطالب نفسه؛ لا توجد صلاحيات أدوار أخرى داخل هذا النظام.')
# ---------------- section 02
add('section_02_item_01', [CUR, 'lib/core/academy/academy_domains.dart', 'lib/core/academy/academy_curriculum.dart'],
  T('test/academy_domains_owner_test.dart', 'a new field with the same normalised title under the same parent is refused') +
  T('test/academy_departments_v598_test.dart', 'department transfer refuses duplicate codes within the same field',
    'department identity collisions under same field reject, not across fields') +
  T('test/academy_curriculum_test.dart', 'يرفض التبعية الخاطئة والمعرّفات المكررة والمفقودة'))
add('section_02_item_02', [CUR, 'lib/core/academy/academy_tree.dart', 'lib/core/academy/academy_domains.dart'],
  T(P+'s02_curriculum_acceptance_test.dart', 'moving a discipline keeps its courses, lessons, prerequisites and learner progress linked',
    'a published branch is not moved, so its learners are never re-parented') +
  T('test/academy_tree_test.dart', 'moving an item above one of its ancestors is refused as a cycle') +
  T('test/academy_domains_test.dart', 'merging keeps the oldest field, moves children and archives the rest'))
add('section_02_item_03', [CUR, 'lib/core/academy/academy_track.dart'],
  T('test/academy_track_test.dart', 'a track needs entry requirements and at least one lesson before publishing',
    'publication of a track reports the missing entry requirements') +
  T('test/academy_track_hierarchy_edges_test.dart', 'a track cannot be published while its discipline is still a draft'))
add('section_02_item_04', [CUR, 'lib/core/academy/academy_program.dart'],
  T('test/academy_program_edges_test.dart', 'progress rounds down, ignores archived lessons, and a program with no lessons shows zero',
    'reaching the threshold exactly qualifies, and a blank title is reported first'))
add('section_02_item_05', [CUR, 'lib/core/academy/academy_course.dart', 'lib/core/academy/lesson_reading.dart'],
  T('test/academy_reading_revisions_test.dart', 'published edits rejected and approved edits return to draft preserving identity') +
  T('test/academy_course_test.dart', 'progress rows for an existing lesson are not orphaned, but a missing lesson is reported',
    'archiving a lesson keeps its progress record valid') +
  T('test/curriculum_restore_guard_v382_test.dart', 'منع حذف درس مع تقدم دراسة مرتبط به'))
add('section_02_item_06', [CUR, 'lib/core/academy/academy_units.dart'],
  T('test/academy_units_test.dart', 'a moved unit keeps its position and its lessons links',
    'moving a unit up renumbers its siblings and keeps the others in order'))
add('section_02_item_07', [CUR, 'lib/core/academy/academy_weeks.dart'],
  T('test/academy_weeks_test.dart', 'weeks are optional: a unit with lessons directly under it stays valid',
    'a delayed week hands its unfinished lessons to the next week, keeping their IDs'))
add('section_02_item_08', ['lib/features/academy/lesson_reading_screen.dart', 'lib/core/academy/lesson_reading.dart', 'lib/core/learning/lesson_progress.dart'],
  T('test/lesson_progress_test.dart', 'progress update preserves unrelated records') +
  T('test/lesson_reading_widget_test.dart', 'reader stores a sourced note and checkpoint without awarding progress; withdrawal hides content') +
  T('test/position_and_prerequisite_editing_test.dart', 'is saved for a lesson in progress without changing updatedAt or the percentage'))
add('section_02_item_09', [CUR, 'lib/core/academy/curriculum_skill_evidence.dart'],
  T('test/curriculum_skill_evidence_v375_test.dart', 'two questions cannot pass; three of four is below 80 percent',
    'unpublished skill cannot be unblocked by a locally graded attempt') +
  T('test/media_viewing_history_v378_test.dart', 'replays increase observed time; position is not declared completion'))
add('section_02_item_10', [CUR, 'lib/core/academy/academy_curriculum.dart', 'lib/core/academy/curriculum_prerequisite_governance.dart'],
  T('test/academy_prerequisite_links_edges_test.dart', 'a three step loop is a cycle; a chain is not',
    'the same pair under another id is a duplicate; the reverse pair is a cycle') +
  T('test/academy_curriculum_test.dart', 'روابط المتطلبات تمنع التكرار والدورات الدائرية'))
add('section_02_item_11', [CUR, 'lib/core/academy/curriculum_import_governance.dart', 'lib/core/academy/academy_csv_import.dart', 'lib/core/academy/curriculum_restore_guard.dart'],
  T('test/curriculum_import_governance_v657_test.dart', 'add-only never overwrites existing ID') +
  T('test/academy_csv_import_test.dart', 'imported rows are always drafts, even when the file says published',
    'bad rows are skipped with a warning naming the line, and the good rows stay') +
  T('test/curriculum_restore_guard_v382_test.dart', 'يرفض نسخة منهج غير سليمة قبل السماح بإجرائها'))
# ---------------- section 03
add('section_03_item_01', ['lib/features/workspace/media_studio.dart', 'lib/features/academy/lesson_video_panel.dart', 'lib/core/academy/media_viewing_history.dart'],
  T('test/media_resume_position_test.dart', 'a saved position in the middle of the file is resumed exactly',
    'a missing record, another file or an invalid identity starts from the beginning'),
  'يُستأنف الموضع عند اختيار الملف المحلي المطابق نفسه؛ بايتات الوسائط لا تُحفظ في التطبيق.')
add('section_03_item_02', ['lib/features/workspace/media_studio.dart', 'lib/features/academy/audio_lesson_screen.dart', 'lib/core/academy/audio_listening.dart'],
  T('test/audio_listening_test.dart', 'supported formats are case-insensitive; others get a clear message',
    'saving the position records completion only when the end is reached, and keeps the first completion time') +
  T('test/audio_listening_edges_test.dart', 'an unknown duration stores the position but gives no percent and no completion'),
  'مدخل المحفظة يفتح استوديو الوسائط؛ مشغل صوت الدرس يُفتح من شاشة قراءة الدرس.')
add('section_03_item_03', ['lib/features/library/local_files_screen.dart', 'lib/core/content/book_file_importer.dart'],
  T(P+'s03_media_offline_acceptance_test.dart', 'a PDF with a text layer gives its text with honest warnings',
    'an image-only PDF is refused with the OCR explanation, no fake text'),
  'التطبيق لا يجري OCR؛ الملف المصور يُرفض استخراج نصه مع ذكر السبب.')
add('section_03_item_04', ['lib/features/academy/lesson_presentation_screen.dart', 'lib/core/academy/presentation_activities.dart'],
  T(P+'s03_media_offline_acceptance_test.dart', 'activities come only from published questions of a linked skill',
    'viewing and answering are separate; the first answer is the result',
    'a new lesson version starts a new record and keeps the old one',
    'on screen: answering a slide activity is stored apart from viewing, and lesson progress is untouched'))
add('section_03_item_05', ['lib/features/academy/lesson_attachments_hub_screen.dart', 'lib/features/academy/lesson_attachments_screen.dart', 'lib/core/academy/lesson_attachments.dart'],
  T(P+'s03_learning_hall_acceptance_test.dart', 'an attachment without a declared licence is refused to learners',
    'a blocked attachment is refused to learners and exported by no one',
    'archived attachments and replaced versions are refused to learners',
    'the portfolio entry lists each lesson with how many attachments learners can open',
    'a learner sees why a blocked or unlicensed file is closed and gets no open button for it',
    'an editor declares the licence and blocks a file; the records change accordingly'),
  'منع التصدير يخفي زر الحفظ فقط؛ لا يمنع تصوير الشاشة وليس حماية تقنية من النسخ (ليس DRM).')
add('section_03_item_06', ['lib/features/academy/media_viewing_history_screen.dart', 'lib/features/academy/lesson_video_panel.dart', 'lib/core/academy/media_viewing_history.dart'],
  T('test/learning_hall_v661_test.dart', 'seek and pause do not accrue viewing time',
    'playing interval is bounded by actual elapsed wall time') +
  T('test/media_player_watch_edges_test.dart', 'no movement, backward movement, a pause or zero elapsed time earns nothing') +
  T('test/learning_hall_v662_test.dart', 'PDF chapter position, bookmarks and notes do not alter lesson status'),
  'مشغل فيديو الدرس يتوقف عند انتقال التطبيق إلى الخلفية، فلا يُحتسب وقت خلفي.')
add('section_03_item_07', ['lib/features/academy/learning_hall_screen.dart', 'lib/features/academy/lesson_reading_screen.dart', 'lib/core/academy/lesson_summary_bridge.dart'],
  T('test/lesson_summary_links_v374_test.dart', 'source anchor round-trips to lesson ID, version and paragraph') +
  T('test/lesson_notes_lifecycle_v376_test.dart', 'add, revise, archive, restore preserve source and stable identity'))
add('section_03_item_08', ['lib/features/academy/offline_study_screen.dart', 'lib/core/academy/offline_study_packs.dart'],
  T(P+'s03_media_offline_acceptance_test.dart', 'the offline screen lists what works offline and what needs a connection',
    'the export says how many attachments a pack leaves out') +
  T('test/offline_study_packs_v377_test.dart', 'published local lesson and attachment survive a portable round-trip'))
# ---------------- section 04
add('section_04_item_01', [KS, 'lib/core/knowledge/knowledge_studio.dart', 'lib/core/academy/lesson_summary_bridge.dart'],
  T('test/lesson_summary_links_v374_test.dart', 'only active summaries attached to the same lesson are returned') +
  T('test/lesson_summary_bridge_v373_test.dart', 'الاقتباس يحتفظ بمعرّف المصدر ونسخته والفقرة دون تعديل المصدر') +
  T('test/knowledge_studio_test.dart', 'النسخة الاحتياطية تتحقق من محتوى الملخصات الجديدة'))
add('section_04_item_02', [KS, 'lib/core/knowledge/knowledge_export.dart', 'lib/core/knowledge/markdown_preview.dart'],
  T('test/knowledge_export_test.dart', 'the Word package holds the required parts and the Arabic text survives unzipping',
    'the Word body escapes markup and marks paragraphs right-to-left',
    'control characters are removed so the Word body stays valid XML'))
add('section_04_item_03', [KS, 'lib/core/knowledge/knowledge_templates.dart'],
  T('test/knowledge_templates_spec_test.dart', 'applying a template to a summary keeps the whole existing text',
    'applying a template to an empty summary gives just the template'))
add('section_04_item_04', [KS, 'lib/core/knowledge/code_snippets.dart'],
  T('test/code_snippets_spec_test.dart', 'safe copy removes invisible characters and turns Windows line breaks into plain ones',
    'dart code gets keyword, string and comment tokens'),
  'المقتطفات تُعرض وتُلوّن نصًا فقط؛ لا يوجد مسار تنفيذ للكود داخل الاستوديو.')
add('section_04_item_05', [KS, 'lib/core/knowledge/knowledge_tags.dart'],
  T(P+'s04_knowledge_acceptance_test.dart', 'merging a tag keeps the summary linked to its lesson and paragraph') +
  T('test/knowledge_tags_test.dart', 'a merge changes only the summaries it touches: their update time moves, versions do not'))
add('section_04_item_06', [KS, 'lib/core/knowledge/knowledge_folders.dart'],
  T('test/knowledge_folders_test.dart', 'moving keeps the summary searchable globally and creates no version',
    'renaming a folder rewrites it and every folder below it, not its siblings') +
  T('test/knowledge_studio_test.dart', 'البحث العربي والمجلد والأرشفة تعمل معاً'))
add('section_04_item_07', [KS, 'lib/core/knowledge/knowledge_search.dart'],
  T('test/knowledge_account_scope_test.dart', 'all nine knowledge keys are isolated from legacy and other accounts',
    'guest namespace cannot collide with account named guest'),
  'البحث يجري على سجلات الحساب المفتوح على الجهاز فقط.')
add('section_04_item_08', [KS, 'lib/core/knowledge/knowledge_share.dart', 'lib/core/knowledge/knowledge_studio.dart'],
  T('test/knowledge_lifecycle_test.dart', 'a skipped step, the same state, an unknown state and an archived summary are refused',
    'the full path draft, saved, review, shared, saved is accepted step by step') +
  T('test/knowledge_share_test.dart', 'the JSON copy is read-only, omits the internal id, and applies the same redaction') +
  T('backend/test/knowledge_collaboration.test.cjs', 'outsider denied', 'recipient read only'),
  'نسخة العرض محلية ولا تُرسل لأي جهة؛ المشاركة مع شخص آخر تمر بنافذة «مشاركة نسخة مستقلة» بمستلم محدد وتحقق الخادم.')
add('section_04_item_09', [KS, 'lib/core/knowledge/knowledge_versions.dart'],
  T('test/knowledge_studio_test.dart', 'تحرير واستعادة الإصدار القديم دون إتلاف الحالي') +
  T('test/knowledge_versions_test.dart', 'timeline lists every version newest first, with the current one flagged'))
add('section_04_item_10', [KS, 'lib/core/knowledge/knowledge_export.dart'],
  T('test/knowledge_export_test.dart', 'the Word package holds the required parts and the Arabic text survives unzipping',
    'bundled Markdown keeps the order and separates the summaries'))
# ---------------- section 05
S5 = P+'s05_labs_acceptance_test.dart'
add('section_05_item_01', [LAB, 'lib/features/labs/python_trace_screen.dart', 'lib/core/labs/py_trace.dart', 'lib/core/labs/code_solutions.dart'],
  T(S5, 'the tracer never imports a module and stops an endless loop',
    'a saved solution is validated, kept, and never deleted while active',
    'no lab module can reach the host: no files, sockets or processes'),
  'التنفيذ محاكاة داخل التطبيق (متتبع بايثون تعليمي)؛ لا يوجد خادم تنفيذ.')
add('section_05_item_02', ['lib/features/labs/network_link_lab_screen.dart', 'lib/core/labs/network_topology.dart', 'lib/core/labs/network_link_model.dart'],
  T(S5, 'invalid addresses are refused and delivery follows the topology', 'no lab module can reach the host: no files, sockets or processes'))
add('section_05_item_03', [LAB, 'lib/core/labs/terminal_simulator.dart'],
  T(S5, 'host paths and unknown commands are refused; the budget is enforced', 'no lab module can reach the host: no files, sockets or processes'))
add('section_05_item_04', [LAB, TABS, 'lib/core/labs/lab_challenges.dart'],
  T(S5, 'an authored challenge keeps its lesson, skill and rubric',
    'the self-check explains what is open and never claims a pass',
    'section_05_item_04 + _06: a challenge written on screen takes a fingerprinted submission and refuses a second one while pending'))
add('section_05_item_05', [LAB, TABS, 'lib/core/labs/lab_practice.dart'],
  T(S5, 'a plan without a lesson, a skill or a success criterion is refused',
    'every execution carries the plan lesson and skill to the log',
    'without lessons and skills no plan can be created',
    'a plan created on screen is tied to a lesson and skill, and its execution is logged with them'))
add('section_05_item_06', [LAB, TABS, 'lib/core/labs/lab_workflow.dart'],
  T(S5, 'the fingerprint proves the time and content and detects tampering',
    'the receipt proves the submission without the solution or the file',
    'resubmission: refused while pending, versioned after a revision'),
  'البصمة SHA-256 محلية وتثبت سلامة المحتوى ووقت التسجيل على الجهاز، وليست ختمًا زمنيًا من جهة خارجية.')
add('section_05_item_07', [LAB, TABS, 'lib/core/labs/submission_review.dart'],
  T(S5, 'lost points need a reason and a partial score needs next steps',
    'a correction keeps the earlier evaluation and is explained',
    'section_05_item_07: rubric grading on screen needs a named reviewer and a reason for each lost point; a correction keeps the first evaluation'),
  'التقييم والتصحيح يتطلبان مراجعًا مسمى؛ التصحيح يضيف نسخة ولا يمحو الأولى.')
add('section_05_item_08', [LAB, TABS, 'lib/core/labs/lab_practice.dart'],
  T(S5, 'duplicates are refused and a retry must point at a failure',
    'failures are never dropped when the log is full',
    'the CSV export keeps every column and neutralises formulas'))
# ---------------- section 06
S6 = P+'s06_exams_acceptance_test.dart'
add('section_06_item_01', [QUIZ, 'lib/core/assessments/question_governance.dart', 'lib/core/assessments/objective_quiz.dart'],
  T(S6, 'a question without an explanation can be neither submitted nor published',
    'publishing needs a named reviewer; only published questions reach quizzes'))
add('section_06_item_02', [QUIZ, 'lib/core/assessments/quiz_session.dart'],
  T(S6, 'answers are saved and an interrupted attempt resumes within the policy window',
    'the daily attempt limit blocks a new graded attempt',
    'closing the quiz mid-attempt and reopening it resumes the saved answers'))
add('section_06_item_03', ['lib/features/assessments/academy_exam_desk_screen.dart', 'lib/features/assessments/exam_question_bank_screen.dart'],
  T('backend/test/academy_exam_question_bank.test.cjs', 'student, unaffiliated and disabled staff and a changed app account cannot access bank content') +
  T('backend/test/academy_exam_objective_key.test.cjs', 'key access enforces campus, department, current authentication, revision and the independent reviewer role') +
  T('backend/test/academy_exam_directory.test.cjs', 'an approved exam in a different department or track cannot leak through a valid cohort query') +
  T('test/academy_exam_desk_screen_test.dart', 'staff do not see the student completion card'),
  'الحجب يُفرض في الخادم (Cloud Functions وقواعد Firestore)؛ أدلته اختبارات Node للخادم.')
add('section_06_item_04', [QUIZ, 'lib/core/assessments/quiz_practice.dart'],
  T(S6, 'each attempt records why its questions were chosen and re-checks it',
    'balanced selection takes turns between subjects and levels',
    'a random attempt saved from the screen explains and re-checks its selection'))
add('section_06_item_05', [QUIZ, 'lib/core/assessments/quiz_practice.dart'],
  T(S6, 'an answer keeps the level recorded at grading after the level changes',
    'attempts saved before levels were recorded fall back to the bank, and say so',
    'a level is suggested only after five answers and never applied by itself'))

# ---------------- verify + write
first50 = [r['id'] for r in req[:50]]
problems = []
if sorted(M) != sorted(first50):
    problems.append(f'ids differ: missing={set(first50)-set(M)} extra={set(M)-set(first50)}')
def literal_in(src, name):
    for q in ("'", '"'):
        esc = name.replace('\\', '\\\\').replace(q, '\\' + q) if q in name else name
        if q + esc + q in src: return True
    return False
systems = []
for rid in first50:
    e = M[rid]
    for f in e['impl']:
        if not os.path.isfile(f): problems.append(f'{rid}: missing impl {f}')
    tests = []
    for f, n in e['tests']:
        if not os.path.isfile(f):
            problems.append(f'{rid}: missing test file {f}'); continue
        if not literal_in(open(f, encoding='utf-8').read(), n):
            problems.append(f'{rid}: name not found in {f}: {n}')
        tests.append({'file': f, 'name': n, 'runner': 'node' if f.endswith('.cjs') else 'flutter'})
    if len(tests) < 1: problems.append(f'{rid}: no tests')
    systems.append({'id': rid, 'title': by_id[rid]['title'], 'acceptance': acceptance(rid),
                    'implementation': e['impl'], 'tests': tests, 'limits': e['note']})
if problems:
    print('\n'.join(problems)); sys.exit(1)
doc = {
  'schema': 1,
  'scope': 'أول 50 نظامًا في المحفظة (section_01_item_01 حتى section_06_item_05)',
  'source': 'assets/data/enterprise_requirements.json',
  'evidence': 'لكل نظام سطر القبول القابل لإعادة الاختبار، وملفات التنفيذ، واختبارات آلية بأسمائها الحرفية. '
              'اختبار test/portfolio/acceptance_registry_test.dart يتحقق من وجود كل ملف وكل اسم.',
  'limits': 'الأدلة اختبارات Unit وWidget (Flutter) واختبارات خادم (Node). لم تُشغّل لكل نظام اختبارات Integration '
            'على جهاز Android أو متصفح حقيقي، ولا تغني عن قبول بشري مؤسسي.',
  'systems': systems,
}
with open('assets/data/portfolio_acceptance_first50.json', 'w', encoding='utf-8') as o:
    json.dump(doc, o, ensure_ascii=False, indent=1); o.write('\n')

# What phase 8 changed in each system (the rest needed no code change and
# were tied to evidence already in the repository).
CHANGED = {
  'section_01_item_06': 'يُسجل وقت بدء الممارسة لجلسات التركيز ويُعرض الفرق بينه وبين وقت التسجيل؛ كان كل نشاط يظهر «غير موثق».',
  'section_01_item_08': 'إصلاح النقر المعكوس في قائمة «اختصاراتي» (الاختصار المتاح لم يكن يفتح)، وسبب التعذر يظهر دائمًا.',
  'section_02_item_02': 'اختبار قبول جديد: نقل فرع لا يغيّر الدورات ولا المتطلبات ولا تقدم الطلاب.',
  'section_03_item_03': 'اختبار قبول جديد للتمييز بين PDF النصي والمصور.',
  'section_03_item_04': 'نشاط لكل شريحة من أسئلة منشورة لمهارة مرتبطة بالدرس، ونتيجته تُحفظ منفصلة عن المشاهدة.',
  'section_03_item_05': 'ترخيص وحجب بسبب ووصف وسماح بالتصدير ونسخ للمرفقات؛ ومدخل المحفظة صار يفتح مرفقات الدروس بدل مكتبة الملفات العامة.',
  'section_03_item_08': 'قائمة صريحة لما يعمل دون اتصال وما يحتاجه، وعدد المرفقات المستبعدة من الحزمة.',
  'section_04_item_05': 'اختبار قبول جديد: دمج الوسم لا يقطع ارتباط الملخص بالدرس.',
  'section_05_item_01': 'اختبارات قبول جديدة للعزل وحفظ الحلول.',
  'section_05_item_02': 'اختبار قبول جديد للعناوين والطوبولوجيا.',
  'section_05_item_03': 'اختبار قبول جديد لحدود الطرفية.',
  'section_05_item_04': 'تحديات يكتبها المعلم مرتبطة بدرس ومهارة ومعايير تقييم (كانت عينة ثابتة).',
  'section_05_item_05': 'خطط تدريب مرتبطة بالدرس والمهارة، وكل تنفيذ يُسجل بهما (كانت عينة ثابتة).',
  'section_05_item_06': 'بصمة SHA-256 وإيصال لا يحمل الحل، ورفض تسليم ثانٍ أثناء الانتظار، ونسخ بعد المراجعة.',
  'section_05_item_07': 'تقييم بمعايير وسبب لكل نقطة مفقودة وخطوات تحسين ومراجع مسمى، والتصحيح نسخة جديدة.',
  'section_05_item_08': 'سجل لا يُسقط محاولات الفشل ويمنع التكرار ويحفظ البيئة والمدخلات والخطأ، وتصدير CSV آمن.',
  'section_06_item_01': 'دورة مراجعة ونشر للسؤال بمراجع مسمى، والتفسير شرط للنشر.',
  'section_06_item_02': 'حفظ المحاولة الجارية واستئنافها بعد الإغلاق ضمن نافذة السياسة.',
  'section_06_item_04': 'اختيار عشوائي قابل للإعادة يُسجل سببه مع كل محاولة.',
  'section_06_item_05': 'لقطة مستوى السؤال عند التصحيح، فلا تتغير المحاولات القديمة.',
}
import csv
os.makedirs('docs/execution', exist_ok=True)
with open('docs/execution/PORTFOLIO_FIRST50_ACCEPTANCE.csv', 'w', encoding='utf-8-sig', newline='') as o:
    w = csv.writer(o)
    w.writerow(['المعرّف', 'النظام', 'سطر القبول', 'اختبارات Flutter', 'اختبارات الخادم',
                'ملفات الاختبار', 'ملفات التنفيذ', 'تغيير المرحلة 8', 'حدود الدليل'])
    for e in systems:
        files = sorted({t['file'] for t in e['tests']})
        w.writerow([e['id'], e['title'], e['acceptance'],
                    sum(t['runner'] == 'flutter' for t in e['tests']),
                    sum(t['runner'] == 'node' for t in e['tests']),
                    ' ; '.join(files), ' ; '.join(e['implementation']),
                    CHANGED.get(e['id'], 'لم يحتج تغييرًا في الكود؛ رُبط بأدلته الموجودة.'),
                    e['limits']])
print('ok', len(systems), 'systems,', sum(len(s['tests']) for s in systems), 'test references')
