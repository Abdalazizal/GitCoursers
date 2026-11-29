"""Read-only source and delivery checks; NOT a Dart compiler or device test."""
from pathlib import Path
from collections import Counter
import csv
import re

root = Path(__file__).resolve().parent.parent
checks = []
def check(name, condition):
    checks.append((name, bool(condition)))
    print(('PASS' if condition else 'FAIL') + ': ' + name)

screen_pairs = {
  '01_home_mobile_reference.png': 'lib/features/home/home_screen.dart',
  '02_student_mobile_reference.png': 'lib/features/home/learner_dashboard_screen.dart',
  '03_admin_dashboard_reference.png': 'lib/features/enterprise/enterprise_workbench_screen.dart',
  '04_academy_curriculum_reference.png': 'lib/features/academy/curriculum_studio_screen.dart',
  '05_learning_room_reference.png': 'lib/features/workspace/media_studio.dart',
  '06_summaries_studio_reference.png': 'lib/features/knowledge/knowledge_studio_screen.dart',
  '07_laboratories_reference.png': 'lib/features/labs/lab_workspace_screen.dart',
  '08_exams_dashboard_reference.png': 'lib/features/workspace/assessment_insights_screen.dart',
  '09_library_reference.png': 'lib/features/library/library_studio_screen.dart',
  '10_ai_assistant_reference.png': 'lib/features/home/home_coach_screen.dart',
}
for ref, screen in screen_pairs.items():
    check(f'reference/source {ref}', (root/'docs/design/reference_images'/ref).is_file() and (root/screen).is_file())

imports = []
for source in (root/'lib').rglob('*.dart'):
    for link in re.findall(r"^import\s+'(\.{1,2}/[^']+)';", source.read_text(encoding='utf-8'), re.M):
        if not (source.parent/link).resolve().is_file(): imports.append((str(source.relative_to(root)),link))
check('all relative library imports resolve', not imports)
if imports: print('Unresolved imports:', imports[:15])

application = (root/'lib/app/app.dart').read_text()
check('MaterialApp has only one builder declaration', application.count('builder: (context, child) {') == 1)
check('Arabic RTL remains enforced', 'TextDirection.rtl' in application)
check('correct version', 'version: 3.94.0+94' in (root/'pubspec.yaml').read_text())

home = (root/'lib/features/home/home_screen.dart').read_text()
check('desktop search opens real command palette', 'ابحث عن درس أو موضوع أو اختبار' in home and 'onTap: () => _showGlobalSearch(sections)' in home)

lib = (root/'lib/features/library/library_studio_screen.dart').read_text()
check('library layout preference is persisted', "visual_library_list_v394" in lib and "widget.store.write(_layoutKey" in lib)
check('library content layout is width and text scale aware', 'HorizonResponsiveDesign.content' in lib and 'MediaQuery.textScalerOf(context)' in lib)

video = (root/'lib/features/academy/lesson_video_panel.dart').read_text()
check('video control offers screen, speed and seeking', all(word in video for word in ['_FullScreenLessonPlayer', 'setPlaybackSpeed', 'seekTo(', 'VideoProgressIndicator']))
check('video controller not recreated in fullscreen', video.count('VideoPlayerController.networkUrl(') == 1)

editor = (root/'lib/features/knowledge/knowledge_editor_dialog.dart').read_text()
check('knowledge toolbar uses the existing MarkdownEdit actions', 'MarkdownEdit.actions.entries' in editor and 'onPressed: preview || closing || choicePending' in editor)

spec = (root/'lib/app/responsive_design.dart').read_text()
check('shared responsive contract exists', all(w in spec for w in ['static int metrics', 'static int actions','static int content','static int analytics', 'static bool split']))
check('new widget tests included', (root/'test/v394_responsive_ui_test.dart').is_file())
appearance = (root/'lib/app/appearance.dart').read_text()
check('light and dark surfaces derive from configured palette',
  'rawBg.computeLuminance()' in appearance and 'rawSurface.computeLuminance()' in appearance)


print(f'CHECKS {sum(bool(ok) for _,ok in checks)}/{len(checks)}')
raise SystemExit(0 if all(ok for _,ok in checks) else 1)
