#!/usr/bin/env python3
"""Builds the master execution prompt (Arabic, plain text) for SHCA.

One file that maps the whole project for the model that will execute it:
the brief and rules, the technologies, the design system, the shared
components and shell, the shared foundations, a card for every one of the
270 systems: the 134 base systems (assets/data/sections_seed.json) and the
136 extension systems (assets/data/enterprise_extension_catalog.json); each
card joins the official row, the current screen and the written target spec
from master_systems_[a-e].py), sample data, verified numbers, remaining work,
commentary, and an appendix describing every screen.

Three further sources complete the map:
  - master_design_ar.py / master_design_ext_ar.py: 14 screen archetypes and a
    specific design line (archetype, primary action, components, states) for
    every system;
  - backend_exports.cjs + master_backend_ar.py: every exported Cloud Function,
    loaded from backend/functions in Node, with an Arabic description, its
    trigger, its module's collections and actions, and its Flutter callers;
  - master_data_model.py: every firestore.rules path with its access and the
    fields the rules check and the server writes and queries.
The run fails if a system has no design line or a function no description.

Everything that can drift — colours, designs, sections, routes, components,
every screen with its titles, tabs, fields, actions, dialogs, data and test
results — is read from the repository at generation time, never typed by
hand. The fixed parts are the brief, the rules and the explanations.

    python3 tool/docs/build_master_prompt.py

Output: docs/prompts/SHCA_MASTER_EXECUTION_PROMPT_AR.txt
"""
import collections
import datetime
import json
import os
import re
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT_DIR = os.path.join(ROOT, 'docs', 'prompts')
OUT = os.path.join(OUT_DIR, 'SHCA_MASTER_EXECUTION_PROMPT_AR.txt')
AR = re.compile(r'[؀-ۿ]')


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT, text=True).strip()


def files(prefix):
    return [f for f in git('ls-files', prefix).split() if f.endswith('.dart')]


def read(path):
    return open(os.path.join(ROOT, path), encoding='utf-8').read()


def hexc(v):
    return '#' + format(v & 0xFFFFFF, '06X')


def uniq(items, limit=None):
    seen, out = set(), []
    for i in items:
        i = re.sub(r'\$\{[^}]*\}|\$\w+', '…', i).replace('\\n', ' ').strip()
        if not i or i in seen or not AR.search(i):
            continue
        seen.add(i)
        out.append(i)
    return out if limit is None else out[:limit]


def join(items, empty='—'):
    return '، '.join(f'«{i}»' for i in items) if items else empty


STR = r"'((?:[^'\\\n]|\\.)*)'"


# --------------------------------------------------------------- sources
pubspec = read('pubspec.yaml')
VERSION = re.search(r'^version:\s*(\S+)', pubspec, re.M).group(1)
PACKAGE = re.search(r'^name:\s*(\S+)', pubspec, re.M).group(1)
COMMIT = git('rev-parse', '--short', 'HEAD')
TODAY = datetime.date.today().isoformat()
appearance = read('lib/app/appearance.dart')
tokens = read('lib/app/design_tokens.dart')
seed = json.load(open(os.path.join(ROOT, 'assets/data/sections_seed.json'),
                      encoding='utf-8'))['sections']
BASE_COUNT = sum(len(s.get('children', [])) for s in seed)
BASE_SECTIONS = len(seed)
# The app merges the extension catalog into the stored catalog on first run
# (SectionRepository + EnterpriseCatalogExpansion), so the real menu is both.
extension = json.load(open(os.path.join(ROOT, 'assets/data/enterprise_extension_catalog.json'),
                           encoding='utf-8'))['sections']
ext_child = {c['id']: c for s in extension for c in s['children']}
seed = seed + extension
links_src = read('lib/features/home/home_section_links.dart')
visuals = read('lib/core/catalog/catalog_visuals.dart')

# Named designs: 'name': { 'seed': 0x…, … }
designs = []
block = appearance[appearance.index('static const designs'):]
block = block[:block.index('\n  };')]
for m in re.finditer(r"'([^']+)':\s*\{([^}]*)\}", block):
    vals = dict((k, int(v, 16)) for k, v in
                re.findall(r"'(\w+)':\s*0x([0-9A-Fa-f]{8})", m.group(2)))
    designs.append((m.group(1), vals))
palettes = re.findall(r"'([^']+)':\s*0x([0-9A-Fa-f]{8})",
                      appearance[appearance.index('static const palettes'):
                                 appearance.index('};', appearance.index('static const palettes'))])

# Child → dedicated screen links (comment = Arabic entry name).
links = dict(re.findall(r"'(section_\d+_item_\d+)':\s*\n?\s*LinkedScreen\.(\w+)",
                        links_src))
linked_targets = {
    'appearance': 'AppearanceScreen (محرر المظهر والألوان)',
    'libraryStorage': 'LibraryStudioScreen — تبويب إدارة التخزين',
    'workspaceBackup': 'StudyWorkspace — يفتح حوار النسخ الاحتياطي',
    'workspaceRestore': 'StudyWorkspace — يفتح حوار الاستعادة',
    'workspaceSync': 'StudyWorkspace — المزامنة السحابية',
    'notifications': 'NotificationCenter — تبويب التنبيهات',
    'notificationChannels': 'NotificationCenter — تبويب قنوات الإرسال',
    'studyPlanner': 'StudyPlannerScreen (مخطط الدراسة)',
    'activityLog': 'HomeModuleScreen(section_01_item_06) سجل النشاط وسلسلة الأيام',
    'knowledgeMap': 'LearningGraphScreen (خريطة المعرفة والمسارات)',
    'mySecurity': 'FoundationMySecurityScreen داخل CloudRequired (حساب سحابي)',
    'recognition': 'AcademyRecognitionScreen داخل InstitutionScoped',
    'participationWallet': 'AcademyParticipationWalletScreen داخل InstitutionScoped',
    'institutionExams': 'AcademyExamDeskScreen داخل CloudRequired',
    'quizRandom': 'ObjectiveQuizScreen — وضع الأسئلة العشوائية',
    'quizDifficulty': 'ObjectiveQuizScreen — وضع مستويات الصعوبة',
    'quizMistakes': 'ObjectiveQuizScreen — وضع تحليل الأخطاء',
    'quizRetry': 'ObjectiveQuizScreen — وضع إعادة المحاولة',
    'projectTeams': 'ProjectTrackerScreen — الفرق',
    'projectSubmissions': 'ProjectTrackerScreen — ملفات التسليم',
    'projectPeerReview': 'ProjectTrackerScreen — مراجعة الأقران',
    'projectSupervisorReview': 'ProjectTrackerScreen — تقييم المشرف',
    'projectShowcase': 'ProjectTrackerScreen — معرض الأعمال',
    'appLockFingerprint': 'AppLockScreen — البصمة',
    'appLockFace': 'AppLockScreen — الوجه',
    'preferences': 'PreferencesHubScreen (كل التفضيلات)',
    'community': 'CommunityHubScreen (تركيز حسب المدخل)',
    'assistant': 'AssistantHubScreen (تركيز حسب المدخل)',
    'appLanguage': 'AppInfoScreen — تبويب اللغة',
    'appSupport': 'AppInfoScreen — تبويب الدعم',
    'appAbout': 'AppInfoScreen — حول التطبيق',
    'certificates': 'AcademyCompletionCertificateScreen داخل InstitutionScoped',
}


def route(sec, child):
    """Mirror of HomeScreen._openChild: which screen a menu entry opens."""
    idx = int(child.split('_')[-1])
    if child == 'section_19_item_04':
        return 'SpacedReviewScreen (المراجعة المتباعدة)'
    if child in {f'section_21_item_0{i}' for i in (2, 3, 4, 5, 6, 8)}:
        return 'ScienceLabScreen (مختبر المحاكاة العلمية)'
    if child in ext_child:
        return ('EnterpriseWorkbenchScreen (مسار مؤسسي عام: حقول وعمليات وسجلات، ومستوى التسليم الحالي '
                + ext_child[child].get('deliveryLevel', '') + ')')
    if sec == 'section_01' and child == 'section_01_item_01':
        return 'LearnerDashboardScreen (لوحة الطالب)'
    if child in ('section_03_item_01', 'section_03_item_02'):
        return 'MediaStudio (استوديو الوسائط)'
    if child == 'section_03_item_08':
        return 'OfflineStudyScreen (الدراسة دون اتصال)'
    if child == 'section_03_item_03':
        return 'LocalFilesScreen(pdfOnly) (ملفات PDF المحلية)'
    if child == 'section_03_item_05':
        return 'LessonAttachmentsHubScreen (مرفقات الدروس)'
    if child == 'section_03_item_04':
        return 'LessonPresentationScreen (عرض الدرس)'
    if sec == 'section_01' and 2 <= idx <= 8:
        return f'HomeModuleScreen(moduleId: {child})'
    if child == 'section_03_item_06':
        return 'MediaViewingHistoryScreen (سجل المشاهدة)'
    if child == 'section_03_item_07':
        return 'LearningHallScreen (قاعة التعلم)'
    if sec == 'section_09':
        tab = 'قنوات الإرسال' if links.get(child) == 'notificationChannels' else 'التنبيهات'
        return f'NotificationCenter — تبويب {tab}'
    if sec == 'section_02' and 1 <= idx <= 11:
        return f'CurriculumStudioScreen — التبويب {idx}'
    if sec == 'section_05' and child in {f'section_05_item_0{i}' for i in (1, 3, 4, 5, 6, 7, 8)}:
        tab = {1: 0, 3: 1, 5: 2, 4: 3, 6: 3, 7: 4, 8: 5}[idx]
        return f'LabWorkspaceScreen — التبويب {tab + 1}'
    if child == 'section_05_item_02':
        return 'NetworkLinkLabScreen (مختبر ربط الشبكات)'
    if sec == 'section_06' and idx in (1, 2, 6):
        return 'ObjectiveQuizScreen' + (' — يبدأ ببنك الأسئلة' if idx == 1 else '')
    if sec == 'section_04' and 1 <= idx <= 10:
        return f'KnowledgeStudioScreen — التبويب {idx}'
    if sec == 'section_13' and idx in (1, 2, 7):
        return f'ProjectTrackerScreen — التبويب {({7: 6, 2: 1}.get(idx, 0)) + 1}'
    if sec == 'section_07' and 1 <= idx <= 9:
        return f'LibraryStudioScreen — التبويب {idx}'
    if sec == 'section_08' and 1 <= idx <= 10:
        return f'AcademicCalendarScreen — التبويب {idx}'
    if child in links:
        return linked_targets.get(links[child], links[child])
    return 'SectionContentScreen (قالب السجلات العام)'


# ------------------------------------------------------------ data keys
key_of = {}
for f in files('lib'):
    src = read(f)
    classes = [(m.start(), m.group(1)) for m in re.finditer(r'\bclass (\w+)', src)]
    for m in re.finditer(r"static const (\w*[kK]ey) =\s*'([^']+)'", src):
        owner = [c for p, c in classes if p < m.start()]
        if owner:
            key_of[(owner[-1], m.group(1))] = m.group(2)

# ------------------------------------------------------------- screens
SCREEN_RE = re.compile(r'class (\w+(?:Screen|Center|Studio|Console|Workspace|Dashboard))'
                       r'\s+extends\s+(StatefulWidget|StatelessWidget)\s*\{')
NOT_SCREENS = {'ComponentStudio'}
screens = []
for f in files('lib/features') + files('lib/app'):
    src = read(f)
    for m in SCREEN_RE.finditer(src):
        name = m.group(1)
        if name.startswith('_') or name in NOT_SCREENS:
            continue
        screens.append((name, f, m.start()))
names = {s[0] for s in screens}


def doc_before(src, pos):
    lines = src[:pos].rstrip('\n').split('\n')
    doc = []
    for line in reversed(lines):
        t = line.strip()
        if t.startswith('///'):
            doc.append(t[3:].strip())
        elif t.startswith('@') or t == '':
            if doc:
                break
            continue
        else:
            break
    return ' '.join(reversed(doc)).strip()


def params(src, name, pos):
    m = re.search(r'\b' + name + r'\(\s*\{([^}]*)\}', src[pos:pos + 4000])
    if not m:
        return []
    out = []
    for p in re.finditer(r'(required\s+)?this\.(\w+)', m.group(1)):
        out.append(p.group(2) + (' (مطلوب)' if p.group(1) else ''))
    return out


def grab(src, pattern, flags=re.S):
    return [m.group(m.lastindex) for m in re.finditer(pattern, src, flags)]


TEXT = r"(?:const\s+)?Text\(\s*" + STR
BUTTON = (r"(?:Filled|Outlined|Text|Elevated)Button(?:\.\w+)?\((?:(?!Button\().){0,700}?"
          r"(?:label|child):\s*" + TEXT)
smoke = json.load(open(os.path.join(ROOT, 'docs/execution/screen_smoke.json'), encoding='utf-8'))
interaction = json.load(open(os.path.join(ROOT, 'docs/execution/screen_interaction.json'),
                             encoding='utf-8'))
MODES = [('phone_light_large_text', 'هاتف 360 بنص 130%'), ('tablet_dark', 'لوحي داكن'),
         ('phone_a11y', 'إتاحة'), ('phone_large_components', 'مكونات كبيرة')]
CLOUD_FN = re.compile(r"'((?:academy|foundation|portfolio|enterprise|institution|community|staff|knowledge)[A-Z]\w+)(?<!Id)(?<!Ids)'")

file_info = {}
for f in sorted({s[1] for s in screens}):
    src = read(f)
    info = {
        'lines': src.count('\n') + 1,
        'appbar': uniq(grab(src, r"(?:AcademyAppBar|AppBar|SliverAppBar\.\w+|SliverAppBar)\((?:(?!AppBar\().){0,500}?title:\s*" + TEXT)),
        'tabs': uniq(grab(src, r"Tab\((?:[^()]|\([^()]*\)){0,120}?text:\s*" + STR)
                     + grab(src, r"NavigationDestination\((?:(?!NavigationDestination\().){0,200}?label:\s*" + STR)
                     + grab(src, r"ButtonSegment(?:<[^>]*>)?\((?:(?!ButtonSegment).){0,250}?label:\s*" + TEXT)),
        'titles': uniq(grab(src, r"\b(?:title|heading|header|sectionTitle):\s*" + STR)
                       + grab(src, r"_(?:section|header|heading|panel|group)\(\s*" + STR)),
        'fields': uniq(grab(src, r"\b(?:labelText|label):\s*" + STR)
                       + grab(src, r"hintText:\s*" + STR)),
        'buttons': uniq(grab(src, BUTTON)),
        'tooltips': uniq(grab(src, r"tooltip:\s*" + STR)),
        'dialogs': uniq(grab(src, r"AlertDialog\((?:(?!AlertDialog\().){0,300}?title:\s*(?:Row\((?:(?!\)\s*,\s*content).){0,300}?)?" + TEXT)),
        'menus': uniq(grab(src, r"(?:PopupMenuItem|MenuItemButton|CheckedPopupMenuItem)(?:<[^>]*>)?\((?:(?!PopupMenuItem|MenuItemButton).){0,300}?(?:child|title):\s*(?:Row\((?:(?!\)\)).){0,200}?)?" + TEXT)),
        'chips': uniq(grab(src, r"(?:FilterChip|ChoiceChip|ActionChip|InputChip)\((?:(?!Chip\().){0,200}?label:\s*" + TEXT)),
        'empty': uniq(grab(src, r"(?:HorizonEmptyState|AcademyEmptyState|EmptyState\w*)\((?:(?!EmptyState).){0,300}?(?:title|message):\s*" + STR)),
        'local': sorted({key_of[(c, k)] for c, k in re.findall(r'\b([A-Z]\w+)\.(\w*[kK]ey)\b', src) if (c, k) in key_of}
                        | set(re.findall(r"'([a-z][a-z0-9_]*_v\d+)'", src))),
        'collections': sorted(set(re.findall(r"\.collection\(\s*'([^']+)'", src))),
        'functions': sorted(set(CLOUD_FN.findall(src))),
        'cloud_gate': bool(re.search(r'\b(CloudRequired|InstitutionScoped)\(', src)),
        'firebase': bool(re.search(r'cloud_firestore|firebase_auth|cloud_functions|SessionBoundCallable', src)),
        'opens': sorted({n for n in names if re.search(r'(?<![\w.])' + n + r'\(', src)
                         and not re.search(r'class ' + n + r'\b', src)}),
        'guard': src.count('DiscardChangesGuard('),
        'busy': len(re.findall(r'busy\s*\?\s*null', src)),
        'snacks': len(re.findall(r'SnackBar\(', src)),
        'confirm': len(re.findall(r'showDialog|horizonShowDialog', src)),
    }
    file_info[f] = info

opened_by = collections.defaultdict(set)
for f, info in file_info.items():
    owners = [s[0] for s in screens if s[1] == f]
    for target in info['opens']:
        for o in owners:
            opened_by[target].add(o)
for f in files('lib'):
    if f in file_info:
        continue
    src = read(f)
    for n in names:
        if re.search(r'(?<![\w.])' + n + r'\(', src) and not re.search(r'class ' + n + r'\b', src):
            opened_by[n].add(os.path.basename(f))

menu_route = collections.defaultdict(list)
for s in seed:
    for c in s.get('children', []):
        r = route(s['id'], c['id'])
        menu_route[r.split(' ')[0].split('(')[0]].append(f"{s['title']} ← {c['title']}")

# --------------------------------------------------------- components
components = []
for f in files('lib/app/widgets'):
    src = read(f)
    items = []
    for m in re.finditer(r'\n(?:abstract\s+|final\s+|base\s+)*class (\w+)[^{]*\{', src):
        n = m.group(1)
        if n.startswith('_'):
            continue
        items.append((n, doc_before(src, m.start() + 1), params(src, n, m.start())))
    for m in re.finditer(r'\n(Future<[^>]+>|Widget|void|Color) (horizon\w+|show\w+|academy\w+)\(', src):
        items.append((m.group(2) + '()', doc_before(src, m.start() + 1), []))
    components.append((f, items))


# ------------------------------------------------------- per-system data
import csv
import sys
sys.path.insert(0, os.path.dirname(__file__))
from master_systems_a import SECTIONS as SA, SYSTEMS as YA  # noqa: E402
from master_systems_b import SECTIONS as SB, SYSTEMS as YB  # noqa: E402
from master_systems_c import SECTIONS as SC, SYSTEMS as YC  # noqa: E402
from master_systems_d import SECTIONS as SD, SYSTEMS as YD  # noqa: E402
from master_systems_e import SECTIONS as SE, SYSTEMS as YE  # noqa: E402

SPEC_SECTIONS = {**SA, **SB, **SC, **SD, **SE}
SPEC = {**YA, **YB, **YC, **YD, **YE}
from master_design_ar import ARCHETYPES, DESIGN as DESIGN_BASE  # noqa: E402
from master_design_ext_ar import DESIGN_EXT  # noqa: E402
from master_backend_ar import MODULE_AR, FN_AR  # noqa: E402
import master_data_model  # noqa: E402
DESIGN = {**DESIGN_BASE, **DESIGN_EXT}
matrix = {row['معرّف الفرعي']: row for row in csv.DictReader(
    open(os.path.join(ROOT, 'docs/Smart_Horizons_134_Modules_Matrix_AR.csv'), encoding='utf-8-sig'))}
first50 = {row['المعرّف']: row for row in csv.DictReader(
    open(os.path.join(ROOT, 'docs/execution/PORTFOLIO_FIRST50_ACCEPTANCE.csv'), encoding='utf-8-sig'))}
all_children = [c['id'] for s in seed for c in s.get('children', [])]
missing = [c for c in all_children if c not in SPEC or (c not in matrix and c not in ext_child)]
extra = sorted(set(SPEC) - set(all_children))
if extra:
    raise SystemExit('specs for unknown systems: ' + ', '.join(extra))
if missing:
    raise SystemExit('systems without a written spec or matrix row: ' + ', '.join(missing))
no_design = [c for c in all_children if c not in DESIGN or DESIGN[c][0] not in ARCHETYPES]
if no_design or set(DESIGN) - set(all_children):
    raise SystemExit('design lines missing or unknown: '
                     + ', '.join(no_design + sorted(set(DESIGN) - set(all_children))))

# Every exported Cloud Function, read by loading the backend in Node.
exports = json.loads(subprocess.run(
    ['node', os.path.join(ROOT, 'tool', 'docs', 'backend_exports.cjs')],
    cwd=ROOT, capture_output=True, text=True, check=True).stdout)
undescribed = sorted(set(exports) - set(FN_AR)) + sorted(
    {v['module'] for v in exports.values()} - set(MODULE_AR))
if undescribed or set(FN_AR) - set(exports):
    raise SystemExit('backend functions or modules without a description (or stale ones): '
                     + ', '.join(undescribed + sorted(set(FN_AR) - set(exports))))
export_kinds = collections.Counter(v['kind'] for v in exports.values())
screen_file = {s[0]: s[1] for s in screens}

DEP_PURPOSE = {
    'flutter_localizations': 'العربية واتجاه RTL وتنسيقات التاريخ',
    'crypto': 'بصمات SHA-256 للتسليمات والنسخ',
    'cryptography': 'تشفير AES-256-GCM وPBKDF2 للنسخ الاحتياطي الاختياري',
    'firebase_core': 'تهيئة Firebase (اختيارية)',
    'firebase_app_check': 'حماية الخادم من العملاء غير الأصليين',
    'firebase_auth': 'الحسابات وتسجيل الدخول',
    'cloud_firestore': 'قاعدة البيانات السحابية',
    'cloud_functions': 'دوال الخادم (Callables)',
    'firebase_storage': 'ملفات السحابة',
    'firebase_messaging': 'الإشعارات الفورية',
    'url_launcher': 'فتح الروابط الخارجية بأمان',
    'hive': 'التخزين المحلي', 'hive_flutter': 'التخزين المحلي في Flutter',
    'file_picker': 'اختيار الملفات', 'http': 'طلبات الشبكة',
    'path_provider': 'مسارات الملفات على الجهاز',
    'flutter_secure_storage': 'تخزين آمن للرموز',
    'archive': 'ZIP للنسخ الاحتياطي والتصدير (ويصلح لتوليد DOCX)',
    'video_player': 'مشغل الفيديو', 'web': 'واجهات الويب',
    'just_audio': 'مشغل الصوت',
    'flutter_local_notifications': 'تذكيرات الهاتف المحلية', 'timezone': 'المناطق الزمنية للتذكيرات',
    'printing': 'PDF والطباعة', 'qr': 'رموز QR للتحقق من الشهادات',
    'syncfusion_flutter_pdf': 'قراءة PDF واستخراج نصه', 'highlighting': 'تلوين الأكواد',
    'local_auth': 'البصمة والوجه', 'video_player_win': 'الفيديو على ويندوز',
    'just_audio_windows': 'الصوت على ويندوز',
}
deps = re.findall(r'^  ([a-z_]+):\s*[\^\d]', pubspec[pubspec.index('dependencies:'):pubspec.index('dev_dependencies:')], re.M)
backend_files = [f for f in git('ls-files', 'backend/functions').split() if f.endswith('.cjs')]
rules = read('firestore.rules')
rule_collections = sorted(set(re.findall(r'match /([a-zA-Z_]+)/', rules)) - {'databases'})
flutter_tests = [f for f in git('ls-files', 'test').split() if f.endswith('_test.dart')]
backend_tests = [f for f in git('ls-files', 'backend/test', 'backend/emulator-tests').split()
                 if f.endswith('.cjs') or f.endswith('.js')]
lib_files = files('lib')
lib_lines = sum(read(f).count('\n') for f in lib_files)

# Who calls each Cloud Function: Dart files that name it as a string literal.
screens_in_file = collections.defaultdict(list)
for _name, _file, _pos in screens:
    screens_in_file[_file].append(_name)
fn_callers = collections.defaultdict(set)
file_fns = collections.defaultdict(set)
for f in lib_files:
    for lit in set(re.findall(r"'([a-z][A-Za-z0-9]+)'", read(f))):
        if lit in exports:
            fn_callers[lit].add(f)
            file_fns[f].add(lit)


def caller_names(fn):
    out = []
    for f in sorted(fn_callers.get(fn, ())):
        out += screens_in_file.get(f) or [f.replace('lib/', '', 1)]
    return list(dict.fromkeys(out))


def count_ar(n, one, two, few, many):
    """Arabic number agreement: 1 دالة واحدة، 2 دالتان، 3-10 دوال، 11+ دالة."""
    if n == 1:
        return one
    if n == 2:
        return two
    return f'{n} {few if 3 <= n % 100 <= 10 else many}'


def fns_ar(n):
    return count_ar(n, 'دالة واحدة', 'دالتان', 'دوال', 'دالة')


BACKEND = os.path.join(ROOT, 'backend', 'functions')


def module_family(mod):
    """The module plus its own _logic/_transaction/... files."""
    if '/' in mod:
        d = os.path.dirname(mod)
        return [os.path.join(d, f) for f in sorted(os.listdir(os.path.join(BACKEND, d))) if f.endswith('.cjs')]
    stem = re.sub(r'(_callable)?\.cjs$', '', mod)
    return sorted(f for f in os.listdir(BACKEND) if f.endswith('.cjs') and not f.endswith('.test.cjs')
                  and (f == mod or f.startswith(stem + '_') or f.startswith(stem + '.')))


module_info = {}
for mod in sorted({v['module'] for v in exports.values()}):
    fam = [mod] if mod == 'index.cjs' else module_family(mod)
    cols, acts = set(), set()
    for f in fam:
        t = read(os.path.join('backend', 'functions', f))
        cols |= set(re.findall(r"collection(?:Group)?\(\s*['\"]([\w-]+)['\"]", t))
        acts |= set(re.findall(r"action\s*[!=]==?\s*'([\w-]+)'", t))
        for g in re.findall(r"\[((?:\s*'[\w-]+'\s*,?)+)\]\s*\.includes\(\s*(?:[\w.?]*\.)?action\)", t):
            acts |= set(re.findall(r"'([\w-]+)'", g))
        for g in re.findall(r"ACTIONS\s*=\s*(?:new Set\()?\[([^\]]*)\]", t):
            acts |= set(re.findall(r"'([\w-]+)'", g))
    module_info[mod] = {'files': fam, 'collections': sorted(cols - {'institutions', 'users'}),
                        'actions': sorted(acts - {'string'})}

data_rows, data_server_only = master_data_model.build(ROOT, read, lib_files)


def screen_of(route_text):
    m = re.match(r'(\w+)', route_text)
    return m.group(1) if m else None


# ------------------------------------------------------------- writing
out = []
w = out.append
HR = '=' * 78
SUB = '-' * 78


def section(title):
    w('')
    w(HR)
    w(title)
    w(HR)


n_sys = len(all_children)
w(HR)
w('البرومبت التنفيذي الشامل لمشروع «أكاديمية الآفاق الذكية الشاملة» (SHCA)')
w('خارطة كاملة للنموذج المنفِّذ: كل نظام، وجوانبه، ووظائفه، وتصميمه، وتقنياته، وأمثلته، واختباراته')
w(f'الإصدار {VERSION} • مولَّد من الكود عند الإيداع {COMMIT} بتاريخ {TODAY}')
w(HR)
w(f'''
محتويات الملف
  الجزء 0   البرومبت الرئيسي: المهمة، والتنفيذ الواحد، والقيود، وطريقة العمل، وتعريف «مكتمل»
  الجزء 1   هوية المنتج وأرقامه
  الجزء 2   التقنيات والمعمارية
  الجزء 3   نظام التصميم الموحّد بكل قيمه، وأنماط الشاشات الأربعة عشر
  الجزء 4   المكوّنات المشتركة
  الجزء 5   هيكل التطبيق والتنقل
  الجزء 6   الأساسات المشتركة: البيانات، والأمان، والمساعد، وأنماط الاستخدام
  الجزء 7   خارطة الأنظمة نظامًا نظامًا: {len(seed)} قسمًا و{n_sys} نظامًا
  الجزء 8   بيانات المثال الموحدة للتجربة والاختبار
  الجزء 9   التحقق الحالي (أرقام مُشغَّلة فعلًا)
  الجزء 10  العمل المعروف المتبقي
  الجزء 11  تعقيبات وإضافات
  الملحق أ  كل الشاشات ({len(screens)} شاشة) بعناوينها وحقولها وأزرارها وبياناتها ونتائج اختبارها
  الملحق ب  كل دوال الخادم ({len(exports)} دالة) واحدة واحدة: النوع، والتشغيل، والوظيفة، ومن يستدعيها
  الملحق ج  نموذج البيانات السحابي: كل مسار في القواعد بصلاحياته وحقوله

كيف تستخدمه
• أعطِ النموذج الجزء 0 كاملًا، وقل له إن الملف كله موجود في المستودع في
  docs/prompts/SHCA_MASTER_EXECUTION_PROMPT_AR.txt، فيقرأ كل جزء عند الوصول إليه.
• كل لون ورقم واسم شاشة وملف ومفتاح بيانات في هذا الملف مأخوذ من الكود مباشرة.
  و«الوظائف المطلوبة» و«البرامج المرجعية» و«المثال» لكل نظام مواصفات مكتوبة للتنفيذ.
• بعد أي تعديل في المشروع أعد توليد الملف:  python3 tool/docs/build_master_prompt.py
''')

section('الجزء 0) البرومبت الرئيسي')
w(f'''
أنت مهندس Flutter وFirebase أول، ومصمم واجهات، ومهندس جودة. تعمل على تطبيق قائم وكبير اسمه
«أكاديمية الآفاق الذكية الشاملة SHCA»:
• المستودع: abdalazizal/gitcoursers
• الفرع: claude/project-review-functions-7t1oak
التطبيق منصة تعلّم عربية كاملة من اليمين إلى اليسار. يعمل على الجهاز أولًا (Hive)، ويتصل
اختياريًا بـ Firebase (المصادقة وFirestore ودوال الخادم) للحسابات المؤسسية. صاحب المشروع يستخدمه
لنفسه، ويريده مساعدًا ذكيًا ينجز من خلاله كل مهامه الدراسية من كل النواحي.

المهمة
أكمل المشروع كله ليطابق هذه الخارطة: {len(seed)} قسمًا رئيسيًا، فيها {n_sys} نظامًا فرعيًا، والأساسات
المشتركة، ونظام التصميم، وكل الشاشات. كل نظام يعمل فعلًا من الواجهة إلى التخزين، ومختبر.

التنفيذ الواحد (إلزامي)
1. نفّذ المشروع في تنفيذ واحد متصل. لا تقسمه إلى إصدارات أو مراحل تتوقف بعدها وتنتظر، ولا
   تسلّم نظامًا نصف منجز ثم تنتقل.
2. الترتيب:
   أ. الأساسات المشتركة (الجزء 6)، لأن كل الأنظمة تعتمد عليها.
   ب. ثم الأنظمة بالترتيب: section_01_item_01 ← … ← section_32_item_08.
   ج. ثم التحقق الشامل.
   د. ثم بناء حزمة أندرويد واحدة نهائية.
   هـ. ثم تقرير واحد.
3. لكل نظام، نفّذ هذه الدورة كاملة، ولا تنتقل إلى النظام التالي قبل أن تكتمل:
   أ. اقرأ بطاقة النظام في الجزء 7، ثم الشاشة الحالية وملفاتها. الملحق أ يصف عناصرها الموجودة،
      والملحق ب دوال الخادم، والملحق ج نموذج البيانات السحابي.
   ب. قارن الموجود بقائمة «الوظائف المطلوبة» و«الخصائص والتحكم»، وسجّل الفرق.
   ج. ابنِ الناقص على الكود القائم:
      – لا تعيد كتابة ما يعمل.
      – لا تستبدل شاشة بنسخة جديدة من الصفر.
      – لا تحذف وظيفة موجودة.
   د. خذ النمط الوظيفي من «البرامج المرجعية»، لا شكلها ولا اسمها ولا علامتها التجارية. والشكل
      دائمًا من نظام التصميم الموحد.
   هـ. حوّل «المثال» إلى اختبار آلي يمر، وأضف اختبارات «معيار القبول».
   و. شغّل التحليل والاختبارات المتعلقة بالنظام، ثم أصلح ما فشل. ممنوع تعطيل الاختبار أو تخطيه.
   ز. سجّل في docs/execution/EXECUTION_STATE.md سطرًا للنظام: ما أُنجز، والملفات، والاختبارات،
      وما لم يمكن إنجازه وسببه.
   ح. أودِع التغيير (commit) برسالة واضحة، وادفعه إلى الفرع.
4. الإيداعات بعد كل نظام إجبارية لحماية العمل، وليست إصدارات. وإن انقطع سياقك، فاقرأ
   EXECUTION_STATE.md وأكمل من أول نظام غير مكتمل، دون إعادة ما اكتمل.

القيود الإلزامية (كما وضعها صاحب المشروع، دون تعديل)
• لا تضع المفاتيح السرية أو كلمات المرور داخل الكود.
• لا تعطّل قواعد الأمان أو الصلاحيات بهدف تجاوز الأخطاء أو تسريع التطوير.
• لا تنفّذ أي ترحيل مدمّر للبيانات دون نسخة استعادة واختبار مناسب.
• لا تحذف الاختبارات، ولا تعطّل قواعد التحليل البرمجي لإخفاء المشكلات.
• يُمنع الرجوع إلى أي إصدار سابق، أو استبدال المشروع بنسخة قديمة، أو إعادة تنفيذه من الصفر.
• اجعل الإجراءات المؤثرة على الدرجات والصلاحيات والبيانات الحساسة خاضعة لمراجعة بشرية مناسبة.
• لا تصف المحتوى بأنه محمي بتقنية DRM إذا كان التنفيذ مجرد إخفاء رابط أو منع زر تنزيل.
• لا تدّعِ اكتمال وظيفة لم تُنفَّذ، ولا نجاح اختبار لم يُشغَّل.
• لا تُدخل هذه الملفات إلى git:
  – config/firebase*.json، عدا ملف المثال.
  – google-services.json
  – key.properties
  – *.jks
• منصة التسليم: أندرويد للهاتف الحديث فقط (arm64-v8a، الحد الأدنى SDK 24). لا تبنِ بقية
  المنصات، ولا تكسر ملفاتها الموجودة.

ما يحتاج قرار صاحب المشروع أو مفاتيحه (ابنِه «جاهزًا للتفعيل»، وقل ذلك صراحة):
• الإرسال عبر البريد وواتساب: يحتاج حساب مزوّد ومفاتيح في Secret Manager على الخادم.
• العقل السحابي للمساعد: يحتاج مفتاحًا على الخادم، وله تكلفة. والنواة المحلية تعمل دونه.
• توقيع الإصدار: يحتاج key.properties وملف المفتاح عند صاحب المشروع. وبدونهما يُوقَّع بمفتاح
  التصحيح للتجربة فقط.
• الدفع والرسوم: لا تبدأ فيهما. القرار لم يُتخذ بعد.

قواعد التصميم والكود
1. الألوان والمسافات والزوايا:
   – خذ الألوان من Theme.of(context).colorScheme ومن HorizonThemeExtension.
   – خذ المسافات والزوايا من DesignTokens.
   – لا تكتب Color(0x…) ثابتًا داخل الشاشات.
2. المكوّنات المشتركة (الجزء 4) بدل البدائل المحلية:
   – AcademyAppBar للشريط العلوي.
   – AcademySelectField للقوائم المنسدلة.
   – AcademyDateField للتاريخ.
   – AcademyFileTransfer للملفات بدل لصق JSON.
   – DiscardChangesGuard للحوارات التي فيها حقول.
   – horizon_surfaces للّوحات والبطاقات.
3. الكتابة إلى التخزين:
   – دائمًا بدفعة محمية: writeRecordsBatch مع expectedRaw.
   – الخطة الدراسية عبر HomePlanCoordinator.commit فقط.
4. السلوك:
   – كل زر ينفّذ عملًا يتعطّل أثناء التنفيذ.
   – كل حذف أو استبدال يُسبق بتأكيد.
   – كل خطأ يُعرض بالعربية عبر describeError، ويذكر أن البيانات لم تتغيّر إن كان ذلك صحيحًا.
5. النصوص والإتاحة:
   – كل النصوص عربية، والأرقام والتواريخ بالعربية.
   – لكل زر أيقونة تلميح.
   – لكل عنوان قسم Semantics(header: true).
6. الحزم:
   – لا تضف حزمة جديدة إلا لحاجة لا تغطيها الحزم الحالية (الجزء 2).
   – واذكر سبب أي حزمة تضيفها في التقرير.
7. الخادم:
   – الدوال الجديدة في backend/functions، وتُستدعى عبر SessionBoundCallable.
   – قواعد Firestore وStorage تُوسَّع ولا تُخفَّف.
   – واختباراتها في backend/emulator-tests.

تعريف «مكتمل» لكل نظام
☐ كل بند في «الوظائف المطلوبة» يعمل من الواجهة، أو مسجّل في EXECUTION_STATE.md مع سبب عدم إمكانه.
☐ «المثال» اختبار آلي يمر، و«معيار القبول» مختبر.
☐ الشاشة تُبنى دون خطأ في الأوضاع الأربعة:
   – هاتف بنص 130%.
   – لوحي داكن.
   – إعدادات الإتاحة.
   – مكونات كبيرة.
☐ تباين النص 4.5:1، و3:1 للنص الكبير، في الوضعين.
☐ هدف اللمس 48×48 لكل عنصر مفعّل.
☐ لا فيضان في النص العربي الطويل.
☐ حالة فراغ، وحالة خطأ، وحالة تحميل، لكل قائمة.
☐ flutter analyze نظيف للملفات التي لمستها.

الأوامر
  export PATH=/opt/flutter-sdk/flutter/bin:$PATH
  flutter analyze
  dart format --set-exit-if-changed lib test
  flutter test                                   (لا تشغّله مع flutter build في الوقت نفسه)
  flutter test test/v6207_screen_smoke_test.dart
  flutter test test/v6207_screen_interaction_test.dart
  flutter test test/contrast_audit_test.dart
  flutter test test/screen_menus_test.dart
  cd backend && npm test                         (اختبارات الخادم)
  flutter build apk --release --split-per-abi --target-platform android-arm64
  python3 tool/docs/build_master_prompt.py       (إعادة توليد هذه الخارطة)
إن فشل البناء برمز 429 من Maven Central، فأعِد المحاولة بعد دقيقة دون أي تغيير.

التقرير النهائي (واحد، بالعربية)
1. جدول بالأنظمة الـ{n_sys}، لكل نظام: مكتمل، أو مكتمل جزئيًا مع السبب، أو ينتظر مفتاحًا أو قرارًا.
2. أرقام الاختبارات كما خرجت فعلًا.
3. ما لم يُختبر: الجهاز الحقيقي، وTalkBack، والإرسال الخارجي.
4. رابط الحزمة وبصمتها.
5. الأسئلة التي تحتاج قرار صاحب المشروع.
''')

section('الجزء 1) هوية المنتج')
w(f'''
• الاسم: أكاديمية الآفاق الذكية الشاملة — Smart Horizons Comprehensive Academy (SHCA).
• الحزمة على أندرويد: com.siraj.networkacademy • الإصدار: {VERSION}.
• اللغة: العربية فقط، من اليمين إلى اليسار، على مستوى MaterialApp.
• الخط: IBM Plex Sans Arabic مضمَّن في assets/fonts/ibm_plex_sans_arabic، ويمكن التبديل إلى
  خط الجهاز من استوديو المكوّنات.
• الشعار: AcademyBrandMark وAcademyWordmark في lib/app/brand/academy_brand.dart. الشعار مرسوم
  بالكود (CustomPainter) فلا يحتاج صورة ولا شبكة، ويقرأه قارئ الشاشة باسم عربي ثابت. وأيقونة
  التطبيق في assets/branding/smart_horizons_icon_512.png وsmart_horizons_mark.svg.
• طبيعة البيانات: محلية أولًا عبر LocalStore (Hive، الصندوق smart_horizons_v2) مع كتابة دفعية
  محمية بالمراجعة (expectedRaw) ودفتر استرداد للدفعات. السحابة اختيارية: الشاشات التي تحتاجها
  ملفوفة في CloudRequired أو InstitutionScoped، وتشرح السبب بدل الانهيار حين لا يوجد Firebase.
• الحجم: {len(seed)} قسمًا رئيسيًا فيها {sum(len(s.get("children", [])) for s in seed)} نظامًا فرعيًا:
  – {BASE_SECTIONS} قسمًا أساسيًا فيها {BASE_COUNT} نظامًا (assets/data/sections_seed.json).
  – {len(seed) - BASE_SECTIONS} قسمًا للتوسعة المؤسسية فيها {sum(len(s.get("children", [])) for s in seed) - BASE_COUNT} نظامًا
    (assets/data/enterprise_extension_catalog.json)، يدمجها التطبيق في القائمة عند أول تشغيل.
• وفيه {len(screens)} صنف شاشة، و{len(components)} ملف مكوّنات مشتركة.
• نموذج ذكاء على الجهاز: assets/ai/intent_model.json (انحدار لوجستي متعدد الفئات) يفهم الجملة
  العربية ويقترح النظام المناسب في البحث الشامل، دون إنترنت.
''')

section('الجزء 2) التقنيات والمعمارية')
w(f'''
2.1 الأدوات
• Flutter 3.47 وDart، وFlutter SDK في /opt/flutter-sdk/flutter في بيئة العمل.
• الخادم: Node.js وFirebase Functions (الجيل الثاني) في backend/functions،
  وFirestore، وStorage، وApp Check.
• حجم الكود الحالي:
  – Flutter: {len(lib_files)} ملف Dart في lib، فيها نحو {lib_lines:,} سطر.
  – الخادم: {len(backend_files)} ملف في backend/functions.
• الدوال التي يصدّرها الخادم (backend/functions/index.cjs): {len(exports)}، منها:
  – {fns_ar(export_kinds["callable"])} يستدعيها التطبيق (onCall)
  – {count_ar(export_kinds["schedule"], "مهمة مجدولة واحدة", "مهمتان مجدولتان", "مهام مجدولة", "مهمة مجدولة")}
  – {count_ar(export_kinds["event"], "مشغّل أحداث واحد", "مشغّلا أحداث", "مشغّلات أحداث", "مشغّلًا للأحداث")} (Firestore وStorage)
  – {count_ar(export_kinds["https"], "نقطة HTTP واحدة", "نقطتا HTTP", "نقاط HTTP", "نقطة HTTP")}
  – {count_ar(export_kinds["other"], "دالة مساعدة مصدّرة واحدة", "دالتان مساعدتان مصدّرتان", "دوال مساعدة مصدّرة", "دالة مساعدة مصدّرة")}، خارج الدوال السحابية
  كلها موصوفة واحدة واحدة في الملحق ب.
• الاختبارات: {len(flutter_tests)} ملف اختبار Flutter، و{len(backend_tests)} ملف اختبار للخادم
  (منها اختبارات القواعد والمحاكي في backend/emulator-tests).

2.2 الحزم المعتمدة (pubspec.yaml) ووظيفة كل حزمة''')
for d in deps:
    w(f'  • {d}: {DEP_PURPOSE.get(d, "—")}')
w(f'''
2.3 طبقات الكود
• lib/app: الثيم، والمظهر، والمكوّنات المشتركة، والشعار.
• lib/core: المنطق دون واجهة، في المجلدات:
  {", ".join(sorted(os.listdir(os.path.join(ROOT, "lib/core"))))}
  كل نموذج فيه: key للتخزين، وvalidate، ودوال نقية للإنشاء والتعديل، مع اختبارات وحدة.
• lib/features: الشاشات، في المجلدات:
  {", ".join(sorted(os.listdir(os.path.join(ROOT, "lib/features"))))}
• الشاشة لا تكتب في التخزين مباشرة بمنطق متشعّب: تستدعي دالة في lib/core وتعرض نتيجتها.

2.4 التخزين المحلي
• LocalStore على Hive، في الصندوق smart_horizons_v2، ويطبّق الواجهة PlanStorage.
  دواله: read، وreadRecords، وwriteRecordsBatch(updates، expectedRaw).
• الكتابة دفعية ذرّية:
  – إن تغيّرت القيمة المتوقعة، رُفض الحفظ كله.
  – دفتر BatchRecoveryJournal يكمل الدفعة أو يتراجع عنها بعد انقطاع.
• مفاتيح المعرفة معزولة لكل حساب (KnowledgeAccountScope).
• أمثلة المفاتيح القائمة:
  – stage3_study_plan
  – stage3_planner_sessions
  – academic_calendar_events_v1
  – knowledge_documents_v1
  – home_learning_goals_v1
  – home_focus_active_v1
  – calendar_android_reminders_v404

2.5 السحابة
• Firebase اختياري. config/firebase.example.json مثال فقط، والملفات الحقيقية خارج git.
• الشاشات السحابية ملفوفة في CloudRequired أو InstitutionScoped.
• الاستدعاء عبر SessionBoundCallable المرتبطة بجلسة المستخدم الحالية.
• مجموعات Firestore في القواعد الحالية (firestore.rules):
  {"، ".join(rule_collections)}
• قواعد Storage في storage.rules، وفهارس Firestore في firestore.indexes.json.
''')

section('الجزء 3) نظام التصميم الموحّد (المصدر: lib/app/appearance.dart وما حوله)')
space = dict(re.findall(r'static const double (\w+) = ([\d.]+);', tokens))
w(f'''
3.1 القياسات الثابتة (DesignTokens في lib/app/design_tokens.dart)
• المسافات: space2={space.get("space2")}، space3={space.get("space3")}، space4={space.get("space4")}، space5={space.get("space5")}، space6={space.get("space6")}.
• الزوايا: radiusSmall={space.get("radiusSmall")}، radiusCard={space.get("radiusCard")}، radiusPanel={space.get("radiusPanel")}. والزاوية العامة التي يغيّرها المستخدم
  تبدأ من 18، والحوارات = الزاوية + 6، ومنتقيات التاريخ والوقت = الزاوية + 8، والنوافذ السفلية 28 من أعلى.
• أقصى عرض للمحتوى: contentMaxWidth={space.get("contentMaxWidth")}. نقاط الانكسار: الهاتف < {space.get("phoneBreakpoint")}، واللوحي < {space.get("tabletBreakpoint")}.
  والشاشة الرئيسية تعرض قائمة جانبية دائمة من عرض 850، وتصبح «فسيحة» من 1180.
• الحركة القياسية: 220ms. وDesignTokens.animate يحترم إعداد المستخدم وإعداد تقليل الحركة في النظام.
• لون الحبر الداكن: darkInk = #111827.
• contrast(a, b): نسبة تباين WCAG من 1 إلى 21.
• inkOn(background): يختار الحبر الداكن أو الأبيض، أيهما أوضح على الخلفية.
• fitUnder(ink, stops, min: 5): يحرّك درجات أي تدرج حتى يبلغ النص فوقها 5:1.
  تستخدمه البطاقات البطولية (HorizonHero)، ورأس القائمة الجانبية، ولافتات البرامج.

3.2 الألوان: التصميم الافتراضي للتثبيت الجديد «الآفاق الثلجي الشامل»
• البذرة #345B75 • التمييز #236781 • الخلفية #F0F7FC • السطح #FFFFFF
• شريط التنقل #E1EDF6 ونصه #173A56 • الرأس #F0F7FC ونصه #173A56 • الوضع: فاتح.
قواعد الاشتقاق، وهي تُطبَّق على أي تصميم:
• ColorScheme.fromSeed من البذرة، ثم يُرفع primary وsecondary حتى 5:1 على السطح وعلى الخلفية
  (readable)، فيصلحان نصًّا للروابط والأزرار النصية والملصقات المختارة.
• لون النص المحفوظ يُستبدل بالأوضح (contrastOn) إن قلّ تباينه عن 4.5 في الوضع الحالي.
• تصميم داكن محفوظ لا يترك الوضع الفاتح بخلفية سوداء، والعكس صحيح: الخلفية والسطح يُشتقّان
  للوضع المعاكس (عتبتا الإضاءة 0.42 و0.18)، دون تعديل التصميم المحفوظ.
• الزر الأساسي في الداكن بلون التمييز (ذهبي في التصاميم المرجعية)، وفي الفاتح بلون primary.
• الرقائق والقطع المختارة: خلفية primary بشفافية 25% على السطح، ونصها لا يقل عن 4.5:1 عليها.
• تدرّج البطاقة البطولية: heroStart = خلط الخلفية بالبذرة بنسبة 17% في الداكن و48% في الفاتح،
  وheroEnd بنسبة 38% و65%.

3.3 كل التصاميم الجاهزة في مكتبة المظهر (Appearance.designs) — {len(designs)} تصميمًا:''')
for i, (name, v) in enumerate(designs, 1):
    parts = [f"{k}={hexc(v[k])}" for k in ('seed', 'accent', 'background', 'surface',
                                             'navigation', 'navigationText', 'header', 'headerText') if k in v]
    w(f'  {i:2d}. {name}: ' + '، '.join(parts))
w('\nلوحات البذرة السريعة (Appearance.palettes): ' + '، '.join(f'{n} {hexc(int(v, 16))}' for n, v in palettes))
w('''
يمكن للمستخدم أيضًا تخصيص كل لون على حدة: النص، والعناوين، والأزرار، والحدود، والأيقونات،
والتقدم، والتنقل ونصه، والرأس ونصه. ويحفظ حتى 8 تصاميم كاملة باسمه، وينقلها في نسخة احتياطية.

3.4 الخط والطباعة
• الخط IBMPlexSansArabic لكل الشاشات (أو خط الجهاز). ومقياس الخط من 0.85 إلى 1.3 (fontScale).
• عنوان كل شريط علوي وكل حوار: 22 بوزن 700.
• عنوان صف القائمة: 16 بوزن 600، وشرحه 14 بلون onSurfaceVariant.
• ملصق شريط التنقل السفلي: 11، بوزن 900 للمختار و600 لغيره، وأيقونته 27 للمختار و24 لغيره.
• ملصقات الرقائق: labelLarge، ويتغيّر لونها فقط حسب الحالة: معطّل 38%، مختار onSelected،
  وعادي onSurface.
• التلميح: 12، بخلفية السطح، وزاوية 10، وحدّ بلون التمييز 36%. يظهر بعد 430ms ويبقى 1700ms.

3.5 المكوّنات القابلة للتخصيص (ComponentStyle في lib/app/component_style.dart)
• شكل الأزرار والرقائق: مستدير (بالزاوية العامة)، أو كبسولة، أو حاد (الزاوية ÷ 3 بين 3 و8).
• حجم الأزرار والحقول: مضغوط بارتفاع 40 وحشوة 14×10، وقياسي بارتفاع 48 وحشوة 20×14، وكبير
  بارتفاع 56 وحشوة 26×17. هدف اللمس لا يقل عن 48 (materialTapTargetSize.padded).
• البطاقات: «ناعمة بعمق» بارتفاع حسب ملف الأداء وحدّ 60%، أو «بإطار» بحدّ 1.3، أو «مسطحة»
  بلون السطح مخلوطًا بـ primary بنسبة 3.5% في الفاتح و7% في الداكن.
• الكثافة: متقارب (-2)، أو متوازن، أو مريح (+1). حشوة صف القائمة 6 أو 10 أو 14، وحشوة الحقل 12 أو 17 أو 21.
• الخط: خط الأكاديمية أو خط الجهاز.
• شارات الأيقونات: ملوّنة خفيفة، أو بإطار، أو مصمتة.
• تُعدَّل كلها من ComponentStudio، وتصل إلى كل شاشة عبر الثيم.

3.6 ثيم كل عنصر (Appearance._buildTheme)
• الشريط العلوي: بلون الرأس، بلا ظل ولا ارتفاع عند التمرير، والعنوان غير متوسّط.
• البطاقة: هامش رأسي 6، وحواف مقصوصة، وظل بلون primary 18%، وزاوية عامة.
• الحقل: معبّأ (السطح مخلوطًا بـ primary 3.5% أو 9%)، وحد outlineVariant، وحد التركيز primary
  بعرض 2، وحد الخطأ error بعرض 2 عند التركيز، وحشوة أفقية 16 ورأسية حسب الكثافة.
• القوائم المنسدلة الحديثة: تعبئة primary 5.5% أو 15%، وزاوية 15، وقائمة بارتفاع 9 وزاوية 17.
• الزر الأساسي FilledButton: بلون action ونصه contrastOn.
• الزر الثانوي OutlinedButton: نص onSurface وحد secondary 40%.
• الزر النصي TextButton: primary في الفاتح وsecondary في الداكن.
• ElevatedButton: سطح بحد outlineVariant 50%.
• أزرار الأيقونات: primary، والمختار secondary، والمعطّل 40%. شكلها دائري مع الكبسولة.
• الرقائق: خلفية primary 5.5% أو 11%، والمختارة 25%، وحد outlineVariant 70%، وزاوية 13 للمستدير.
• القطع (SegmentedButton): المختارة primary 22% ونصها onSelected.
• المفتاح: المسار primary حين يعمل، وحين يتوقف له حد بتباين 3:1. ومربع الاختيار بزاوية 5.
• صف القائمة: زاوية 13، وحشوة start 14 وend 12، والمختار بلون primary 13%.
• شريط التنقل السفلي: بلون السطح، ومؤشر secondary 27%. والشريط الجانبي: مؤشر 20%.
• الدرج: بلون السطح، وظل 35%، وزاوية في الجهة الداخلية.
• التبويبات: المؤشر والملصق بلون secondary، وغير المختار onSurfaceVariant، والفاصل 25%.
• الحوار: السطح، والعنوان 22/700. والنافذة السفلية: زاوية 28 من أعلى.
• الإشعار السفلي (SnackBar): عائم بزاوية 14.
• قوائم Popup: السطح، وارتفاع 14، وزاوية 22، وحد primary 28%، وتظهر تحت الزر.
• القائمة الموسّعة (ExpansionTile): زاوية 0.75× الزاوية العامة، وحد 50% أو 35%.
• جداول البيانات: صف العناوين مخلوط بـ primary 7% أو 14%، وارتفاعه 54، والصفوف من 52 إلى 76،
  وتباعد الأعمدة 24.
• شريط التقدم: ارتفاع 9، وزاوية كاملة، ومسار primary 14%.
• الفاصل: سماكة 0.8 بلون outlineVariant 70%، ومسافة 24.
• شريط التمرير: سماكة 6، وزاوية كاملة، وإبهام primary 32% أو 48%.
• زر الإجراء العائم: primary، وزاوية 0.85×، وارتفاع 5 مع الزجاج و1 بدونه.
• منتقي التاريخ: رأس primary بنص أبيض. ومنتقي الوقت: خانات primary 14%.
• التحديد والمؤشر: primary، والتحديد 27%.
• أيقونة الرجوع arrow_back_rounded، وأيقونة الإغلاق close_rounded.
• انتقالات الصفحات: HorizonPageTransitionsBuilder حسب إعداد الحركة.

3.7 الحركة (MotionPrefs في lib/app/motion_prefs.dart)
• تعمل أو تتوقف كليًا. خفيفة: 150ms ذهابًا و110ms إيابًا، ومسافة 8. غنية: 280ms و190ms، ومسافة 24.
• الأنماط: تلاشٍ، أو انزلاق، أو تكبير. وظهور عناصر القوائم بالتتابع اختياري: 20ms أو 40ms
  لكل عنصر، بحد أقصى 12 خطوة.
• ملف الأداء «سلس» يلغي انتقال فتح الأنظمة الفرعية. وتقليل الحركة في النظام يُحترم دائمًا.

3.8 الاستجابة لعرض المحتوى (HorizonResponsiveDesign في lib/app/responsive_design.dart)
• بطاقات المؤشرات: من 1 إلى 4 أعمدة، والحد الأدنى للبطاقة 164 (230 بنص ≥1.3، و270 بنص ≥1.6).
• الإجراءات: من 1 إلى 4، والحد الأدنى 168 (260 بنص ≥1.5).
• بطاقات المحتوى: من 1 إلى 4، والحد الأدنى 268 (330 بنص ≥1.4).
• التحليلات: من 1 إلى 3، والحد الأدنى 335 (440 بنص ≥1.5).
• العرض المنقسم من 1080 إذا كان النص أقل من 1.5.
• الهامش الجانبي للصفحة: 12 تحت 370، و16 تحت 900، و22 فما فوق.
• تُحسب الأعمدة من العرض المتاح فعلًا، لا من نوع الجهاز.

3.9 أنماط المؤسسة والتنقل والأداء
• نمط الواجهة المؤسسي (InstitutionVisualTheme): legacy أو snow أو application (الافتراضي).
• نمط التنقل: royal (الافتراضي) أو classic أو minimal.
• الزجاج (glass): يعمل افتراضيًا ويضيف عمقًا للّوحات.
• ملف الأداء (PerformanceProfile): يحدد سقف الارتفاع والظلال، والافتراضي smooth.

3.10 قواعد التباين والإتاحة
• نص عادي 4.5:1، ونص كبير 3:1، والعناصر المعطّلة مستثناة، والأيقونات تقاس 3:1 كعناصر غير نصية.
• اختبار test/contrast_audit_test.dart يقيس اللون الفعلي لكل نص على خلفيته في 193 شاشة بالوضعين.
  النتيجة الحالية: 193/193 في كل وضع، إلا رقم «0» تحت زر عائم في شاشة واحدة.
• اختبار test/design_standard_test.dart يتحقّق من أن كل التصاميم الجاهزة مقروءة في الوضعين.
''')
w('')
w(f'3.11 أنماط الشاشات ({len(ARCHETYPES)} نمطًا). كل نظام في الجزء 7 يذكر نمطه بحرفه، ثم ما يخصه.')
w('     النمط هيكل ثابت، والنظام يضيف إجراءه الرئيسي ومكوّناته وحالاته. والقياسات من 3.8.')
for code, a in ARCHETYPES.items():
    w('')
    w(f"  النمط {code}: {a['name']}")
    w(f"    • الاستخدام: {a['use']}")
    w(f"    • الهاتف (تحت 850): {a['phone']}")
    w(f"    • العرض الأوسع: {a['wide']}")
    w(f"    • المكوّنات: {a['parts']}")
    w(f"    • الحالات: {a['states']}")
    w(f"    • مكان الإجراءات: {a['actions']}")
w('''
  قواعد مشتركة لكل الأنماط:
    • AcademyAppBar بعنوان النظام، وزر رجوع، وإجراءات الأيقونات بتلميح عربي (الفائض في «المزيد»).
    • كل حالة فراغ أو خطأ أو تحميل مرسومة، ولا شاشة بيضاء أبدًا.
    • لمسة لا تقل عن 48×48، وتباين AA في الفاتح والداكن، ونص حتى 200% دون قص.
    • الأرقام والتواريخ بصيغة عربية موحدة، والكود والمعادلات LTR داخل الصفحة RTL.''')

section(f'الجزء 4) المكوّنات المشتركة (lib/app/widgets) — {len(components)} ملفًا')
for f, items in components:
    w('')
    w(f'• {f}')
    for n, doc, ps in items:
        line = f'    - {n}'
        if doc:
            line += f': {doc}'
        w(line)
        if ps:
            w('      المعاملات: ' + '، '.join(ps))
section('الجزء 5) هيكل التطبيق والتنقل')
w('''
• نقطة الدخول: lib/main.dart ثم lib/app/app.dart، وفيه MaterialApp بالعربية من اليمين إلى اليسار،
  وثيما الفاتح والداكن من Appearance.theme، والوضع من Appearance.mode.
• الغلاف الرئيسي: HomeScreen (lib/features/home/home_screen.dart).
  – الهاتف (أقل من 850): شريط علوي AcademyAppBar ارتفاعه 68، وشريط تنقل سفلي NavigationBar ارتفاعه
    74 بملصقات ظاهرة دائمًا، فيه خمس وجهات: الرئيسية (section_01)، والأكاديمية (section_02)،
    وقاعة التعلم (section_03)، والمكتبة (section_07)، وزر خامس يفتح الدرج بكل الأقسام.
  – العريض (850 فأكثر): قائمة جانبية دائمة CatalogNavigation عرضها 245 (أو 266 من 1300)، تُطوى إلى
    82، ويمكن إخفاؤها في وضع التركيز.
  – الفسيح (1180 فأكثر): حقل بحث في الشريط العلوي، واختصارات للوحة الطالب، والمظهر، والبحث والتقارير.
• البحث الشامل GlobalCommandPalette: نافذة سفلية بارتفاع 90% تبحث في عناوين الأقسام والأنظمة،
  ويضيف إليها نموذج الفهم المحلي اقتراحات للجملة الطبيعية. يُفتح بزر البحث أو Ctrl+K.
• العودة: زر عائم صغير «العودة مباشرة إلى الرئيسية» في كل قسم غير الرئيسية، وAlt+Home،
  وEsc أو Alt+← للقسم السابق. وزر الرجوع في الهاتف يعود عبر سجل الأقسام قبل الخروج.
• فتح نظام فرعي: HomeScreen._openChild يختار الشاشة المخصصة لكل مدخل (بطاقات الجزء 7)،
  وإلا قالب السجلات العام SectionContentScreen، وينتقل بحركة horizonTransition.
• الرابط العميق على الويب: ?home=<child> يفتح مدخلًا من الرئيسية.
• محتوى القسم (_SectionDetails): بطاقة القسم البطولية AcademyHero، ثم معاينة الرئيسية HomePreview
  في الرئيسية وحدها، ثم «عرض خريطة الأنظمة» عند الطلب، ثم أدوات العرض (أوصاف تفصيلية، واستوديو
  تخصيص القسم)، ثم بطاقات الأنظمة الفرعية.
• المساعد الذكي على الجهاز (الجزء 6.2) مدخل عام للأوامر العربية: ينفّذ المهام بعد التأكيد.
''')

section('الجزء 6) الأساسات المشتركة (تُنفَّذ أولًا وتعتمد عليها كل الأنظمة)')
w('''
6.0 قائمة الأساسات
1. التخزين والكتابة الآمنة. موجودة: LocalStore وPlanStorage وwriteRecordsBatch. المطلوب:
   – أن تكتب كل شاشة عبرها.
   – أن يُضاف اختبار رفض الحفظ القديم لكل نموذج جديد.
2. سجل الأحداث الموحد (HomeEventLog). كل عملية مؤثرة في أي نظام تكتب حدثًا: النوع، والمصدر،
   والمعرّف، والوقت. منه تُحسب: آخر نشاط، والسلسلة، والنقاط، وسجل التعلم.
3. الربط بين الأنظمة بمعرّفات ثابتة، لا بالأسماء:
   درس ← هدف ← سؤال ← مهارة ← مشروع ← حدث تقويم ← مهمة.
4. محرك التنبيهات الواحد:
   – كل نظام يطلب تذكيرًا عبر طبقة واحدة، فوق LocalReminders والقنوات.
   – الطبقة تحترم أوقات الهدوء والتفضيلات.
   – تلغي التذكير القديم عند نقل الموعد.
5. البحث الشامل: كل نظام يسجّل مصدرًا للبحث، بالعنوان والوصف والوسوم والمعرّف والفتح.
   – يعمل من Ctrl+K ومن المساعد.
   – التطبيع العربي في ArabicCommandParser.normalize.
6. المساعد الذكي: يستخدم الطبقات نفسها، فكل نظام جديد يعرض «أفعالًا» يمكن أن ينفّذها المساعد
   بعد التأكيد (التفصيل في 6.2).
7. النسخ الاحتياطي والاستعادة: كل مفتاح جديد يُضاف إلى قائمة النسخ، ويُختبر النسخ والاستعادة.
8. الصلاحيات: الأدوار طالب ومعلم ومدير. الواجهة تخفي ما لا يحق، والقرار الفعلي في قواعد
   Firestore والخادم.
''')
section('الجزء 6.1) سلامة البيانات والحسابات')
w('''
• LocalStore يفصل بيانات المعرفة حسب الحساب (KnowledgeAccountScope)، ويحفظ الدفعات بدفتر استرداد
  (BatchRecoveryJournal)، ويحوّل المدد القديمة بالدقائق إلى ثوانٍ مرة واحدة (DurationStorageUpgrade).
• Firebase اختياري: config/firebase.example.json مثال فقط، والملفات الحقيقية خارج git.
• دوال الخادم تُستدعى عبر SessionBoundCallable المرتبطة بجلسة المستخدم الحالية.
• قفل التطبيق بالبصمة أو الوجه (AppLockScreen) يستخدم فحص الجهاز.
''')
section('الجزء 6.2) المساعد الذكي على الجهاز (lib/core/assistant)')
w('''
الحالة: النواة منجزة ومختبرة (المحلّل ArabicCommandParser، والمنفّذ AssistantEngine، و79 اختبارًا).
وشاشة المحادثة ومدخلها في الرئيسية قيد البناء في هذه المرحلة.

يعمل دون إنترنت وبلا مفاتيح، ويفهم الجملة العربية بقواعد ثابتة، ثم يعرض التغيير في بطاقة تأكيد
قبل أي حفظ. الحفظ يُرفض إن تغيّرت البيانات بعد التحضير، والتراجع متاح بعد التنفيذ.
• المهام: «أضف مهمة مراجعة الشبكات بكرة 45 دقيقة»، «أنجزت مهمة …»، «أجّل مهمة … إلى الخميس لأن …»،
  «احذف مهمة …». تمرّ عبر HomePlanCoordinator، فتبقى الجلسات المرتبطة وسجل النشاط متّسقة.
• المواعيد: «عندي اختبار الرياضيات الأحد الساعة 10 صباحًا وذكرني قبلها بساعة»، مع التكرار
  (كل يوم، كل أسبوع، كل ثلاثاء، شهريًا)، والمدة، والتحذير من التعارض. وأيضًا «انقل موعد …»
  و«ألغِ موعد …»، والملغى يبقى بحالة «ملغي».
• الملاحظات: «اكتب ملاحظة: …» تُحفظ في دفتر المعرفة بنصها الكامل.
• الأهداف: «هدفي إنجاز 20 مهمة هذا الشهر»، وتُقاس من السجلات الفعلية.
• التركيز: «ابدأ جلسة تركيز 25 دقيقة على …»، ويربطها بالمهمة المطابقة.
• يومك: «ماذا عندي اليوم/بكرة/هذا الأسبوع؟» و«مهامي المتأخرة».
• البحث والتنقل: «ابحث عن …»، و«افتح …» يفتح النظام المطابق مباشرة.
• المظهر: «فعّل الوضع الليلي»، «كبّر الخط».
• يرفض تغيير الدرجات والصلاحيات والحسابات، ويدلّ على الشاشة المختصة.
• يفهم: اليوم، وبكرة، وبعد بكرة، وأيام الأسبوع والقادم منها، والتواريخ بالأرقام والأشهر بأسمائها،
  و«بعد 3 أيام»، و«الأسبوع القادم»، و«نهاية الشهر»، والساعة مع صباحًا/الظهر/العصر/المغرب/الليل،
  و«ونص» و«وربع» و«إلا ربع»، والأرقام الهندية والعربية والكلمات.
''')
section('الجزء 6.3) أنماط تجربة الاستخدام الموحدة (مطبَّقة ويجب الحفاظ عليها)')
w('''
• الحذف والاستبدال والاستيراد: حوار تأكيد يذكر ما سيتغيّر، ونسخة سابقة أو تراجع حيث أمكن.
• الكتابة إلى التخزين: writeRecordsBatch مع expectedRaw، فإن تغيّرت البيانات في شاشة أخرى رُفض
  الحفظ برسالة «تغيّرت البيانات… حدّث الصفحة» ولم يُكتب شيء.
• الأخطاء: describeError يحوّل الاستثناء إلى عربية مفهومة، وتذكر الرسالة أن البيانات لم تتغيّر.
• الحوارات التي فيها حقول: DiscardChangesGuard يسأل قبل إغلاق تغييرات غير محفوظة.
• التاريخ: AcademyDateField يفتح منتقي التاريخ ويحفظ بصيغة YYYY-MM-DD، ولا كتابة يدوية للتاريخ.
• الملفات: AcademyFileTransfer للحفظ في ملف أو الفتح منه، ولصق النص خيار احتياطي فقط.
• القوائم الطويلة: AcademySelectField يضيف بحثًا تلقائيًا فوق 18 خيارًا، ويحمي القيمة المحذوفة.
• الأزرار: تتعطّل أثناء التنفيذ، ولكل زر أيقونة تلميح.
• الفراغ: حالة فراغ موحّدة تشرح السبب وتقترح الخطوة التالية بدل شاشة بيضاء.
• السحابة: CloudRequired وInstitutionScoped يشرحان ما يلزم (حساب أو مؤسسة) بدل الانهيار.
• الحالة الطويلة: مؤشر تقدم واضح، ولا تُحجب الواجهة أثناء جدولة التنبيهات.
• الإجراءات الحساسة (درجات، صلاحيات، حسابات، اعتماد نتائج): مراجعة بشرية وسجل تدقيق على الخادم،
  ولا يغيّرها المساعد.
''')

section(f'الجزء 7) خارطة الأنظمة نظامًا نظامًا — {len(seed)} قسمًا / {n_sys} نظامًا')
w(f'''
لكل نظام بطاقة فيها:
• الأقسام 01 إلى 15 ({BASE_COUNT} نظامًا): النطاق، والخصائص والتحكم، ومعيار القبول من مصفوفة الأنظمة
  الرسمية (docs/Smart_Horizons_134_Modules_Matrix_AR.csv).
• الأقسام 16 إلى 32 ({n_sys - BASE_COUNT} نظامًا): الوصف، والحقول، والعمليات، ومعيار القبول، والسياسة من
  كتالوج التوسعة (assets/data/enterprise_extension_catalog.json، المتطلبات EXT-01 إلى EXT-17).
  هذه الأنظمة تُفتح اليوم في EnterpriseWorkbenchScreen كمسودة محلية (local_draft_only)، إلا
  section_19_item_04 وستة من section_21. المطلوب جعل كل منها نظامًا حقيقيًا: نموذج في lib/core،
  وشاشة مخصصة عند الحاجة، ودوال خادم وقواعد للجزء المؤسسي، واختبارات.
• الوجهة الحالية: الشاشة التي يفتحها المدخل اليوم، كما في HomeScreen._openChild.
• الموجود في الشاشة: مستخرج من الكود.
• أدلة القبول السابقة: للأنظمة الخمسين الأولى (المرحلة 8).
• البرامج المرجعية، والوظائف المطلوبة، والمثال، والاختبار: مواصفات التنفيذ.
• التصميم: نمط الشاشة (الجزء 3.11)، ثم ما يخص النظام: إجراؤه الرئيسي، ومكوّناته، وحالاته.
• دوال الخادم: ما تستدعيه الشاشة الحالية، وكل دالة موصوفة في الملحق ب.
نفّذ البطاقات بالترتيب، ولا تتخطَّ بندًا. وما لا يمكن تنفيذه يُسجَّل بسببه.
''')
for s in seed:
    spec = SPEC_SECTIONS.get(s['id'], {})
    w('')
    w('#' * 78)
    w(f"القسم {s['id'][-2:]}: {s['title']}  ({s['id']}، {len(s.get('children', []))} {'أنظمة' if 3 <= len(s.get('children', [])) <= 10 else 'نظامًا'})")
    w('#' * 78)
    if spec:
        w(f"الهدف: {spec['goal']}")
        w(f"الترابط: {spec['links']}")
    for c in s.get('children', []):
        cid = c['id']
        m = matrix.get(cid)
        x = ext_child.get(cid)
        sp = SPEC[cid]
        dest = route(s['id'], cid)
        scr = screen_of(dest)
        w('')
        w(SUB)
        w(f"▣ {cid} — {c['title']}")
        w(SUB)
        if m:
            w(f"النطاق: {m['النطاق الوظيفي المطلوب']}")
            w(f"الخصائص والتحكم: {m['الخصائص والتحكم']}")
            w(f"معيار القبول: {m['معيار قبول خاص']}")
        else:
            w(f"المتطلب: {x.get('sourceRequirementId')} • مستوى التسليم في الكتالوج: {x.get('deliveryLevel')}")
            w(f"النطاق: {x['description']}")
            w('العمليات: ' + '، '.join(x.get('operations', [])))
            w('حقول السجل: ' + '، '.join(f"{f['key']}" for f in x.get('fields', [])))
            w(f"معيار القبول: {x['acceptance']}")
            w(f"السياسة: {x['policy']}")
        w(f"الوجهة الحالية: {dest}")
        if scr in screen_file:
            info = file_info[screen_file[scr]]
            w(f"الملف: {screen_file[scr]} ({info['lines']} سطرًا)")
            have = []
            if info['tabs']:
                have.append('التبويبات ' + join(info['tabs'][:14]))
            if info['buttons']:
                have.append('الأزرار ' + join(info['buttons'][:12]))
            if info['fields']:
                have.append('الحقول ' + join(info['fields'][:12]))
            if have:
                w('الموجود في الشاشة الآن: ' + ' | '.join(have))
            if info['local'] or info['collections']:
                w('البيانات: ' + '، '.join(info['local'][:8] + info['collections'][:6]))
        elif scr and scr != 'SectionContentScreen':
            w('الملف: يُفتح عبر غلاف (انظر الملحق أ باسم الشاشة).')
        if scr == 'SectionContentScreen':
            w('ملاحظة: هذا النظام يُفتح الآن في قالب السجلات العام. إن كانت وظائفه تحتاج شاشة مخصصة، فأنشئها'
              ' في lib/features بالمكوّنات المشتركة، واربطها في HomeSectionLinks.')
        ev = first50.get(cid)
        if ev:
            w(f"أدلة القبول السابقة: اختبارات {ev['اختبارات Flutter']} Flutter و{ev['اختبارات الخادم']} خادم؛"
              f" الملفات: {ev['ملفات الاختبار']}؛ التنفيذ: {ev['ملفات التنفيذ']}")
        w(f"البرامج المرجعية (خذ النمط الوظيفي): {sp['r']}")
        w('الوظائف المطلوبة:')
        for i, item in enumerate(sp['f'], 1):
            w(f'  {i}. {item}')
        w(f"مثال يُنفَّذ ويصبح اختبارًا: {sp['e']}")
        w(f"الاختبار: {sp['t']}")
        code, design = DESIGN[cid]
        w(f"التصميم: النمط {code} ({ARCHETYPES[code]['name']}، الجزء 3.11). {design}")
        if scr in screen_file:
            fns = sorted(file_fns.get(screen_file[scr], ()))
            if fns:
                shown = fns[:14]
                more = f' و{len(fns) - len(shown)} غيرها' if len(fns) > len(shown) else ''
                w('دوال الخادم التي تستدعيها الشاشة (الملحق ب): ' + '، '.join(shown) + more)

section('الجزء 8) بيانات المثال الموحدة (للتجربة والاختبار)')
w('''
أنشئ مجموعة بيانات مثال واحدة في test/fixtures/sample_learner.dart، تستخدمها الاختبارات وزر
«تحميل بيانات تجريبية» في وضع التطوير فقط، ولا تُحمَّل تلقائيًا في الإصدار. محتواها:

1. المتعلم والمنهج
   • متعلم: «متعلم تجريبي»، بدور طالب، ودون حساب سحابي.
   • منهج «الشبكات والأمن» القائم كما هو، ومسار «مهندس شبكات» من 3 دورات:
     – أساسيات الشبكات
     – التوجيه والتبديل
     – أمن الشبكات
     في كل دورة 3 وحدات، وفي كل وحدة 3 دروس: فيديو، وPDF، وعرض.
   • 6 مهارات بمستويات 1 إلى 5:
     – عناوين IP
     – تقسيم الشبكات
     – التوجيه الثابت
     – VLAN
     – الجدران النارية
     – التشفير

2. الدراسة والمواعيد
   • 12 مهمة موزعة على: الأمس، واليوم، والغد، والأسبوع القادم. منها:
     – 2 متأخرتان
     – 1 عاجلة
     – 3 منجزة
   • 8 أحداث تقويم:
     – اختبار الأحد 10:00 ص، بتذكير قبل ساعة.
     – دراسة يومية 8:00 م.
     – اجتماع كل ثلاثاء.
     – تسليم مشروع نهاية الشهر.
     – حدث يعبر منتصف الليل.
     – حدث ملغى.
     – حدث مكرر باستثناء.
     – حدث متعارض.

3. المعرفة والتقييم
   • 5 ملخصات في مجلدين، بوسوم متداخلة. أحدها فيه جدول عربي وكتلة كود.
   • 30 سؤالًا من 5 أنواع وبثلاث صعوبات، ومحاولتا اختبار، إحداهما ضعيفة في «تقسيم الشبكات».
   • تحدٍّ في المختبر، وسيناريو شبكة من حاسوبين وموجّه.

4. المشاريع والتحفيز
   • مشروع «تصميم شبكة مكتب»، فيه 6 مهام، 3 منها معتمدة.
   • هدفان، وسجل تركيز لأسبوع، وسلسلة 5 أيام.

كل مثال في الجزء 7 يجب أن يعمل على هذه البيانات.
''')

section('الجزء 9) التحقق الحالي (آخر أرقام مُشغَّلة فعلًا)')
w('''
آخر تشغيل كامل، في المرحلة 9 (التفصيل والسجلات في docs/execution/TEST_RESULTS.md):
• flutter test: 2847 ناجحًا، و0 فاشلًا، وتخطيان مقصودان (أداة التصوير، وقياس التباين الكامل).
• flutter analyze: لا ملاحظات.
• dart format: لا تغيير.
• التباين: 193/193 شاشة في الفاتح والداكن.
• القوائم: 43 قائمة في 30 شاشة، دون فشل.
• البناء: 193/193 شاشة في كل وضع من الأوضاع الأربعة.
• الضغط: 518 زرًا في 193 شاشة دون خطأ.
• APK: app-arm64-v8a-release.apk بحجم 43.0 م.ب، فيه arm64-v8a وحدها، موقَّع بمفتاح التصحيح (للتجربة فقط)، والحد الأدنى SDK 24.

بعد ذلك، في هذه المرحلة: أُضيف 79 اختبارًا للمساعد، وكلها ناجحة.
لم يُختبر بعد: جهاز حقيقي، وTalkBack، والنص بحجم 200%.
''')
section('الجزء 10) ما تبقى (من docs/execution/NEXT_WORK_PROMPT_AR.md)')
remaining = read('docs/execution/NEXT_WORK_PROMPT_AR.md')
start = remaining.find('## المطلوب الآن')
w(remaining[start:].strip() if start >= 0 else remaining.strip())
w('''
وإضافة إلى ذلك: إكمال شاشة المساعد الذكي ومدخلها في الرئيسية، وربط تنفيذ المواعيد بجدولة
تنبيهات الهاتف، ثم إعادة الاختبار الشامل وبناء APK.
''')

section('الجزء 11) تعقيبات وإضافات')
w(f'''
0. عدد الأنظمة: {n_sys}
   • {BASE_COUNT} نظامًا أساسيًا في الأقسام 01 إلى 15، ولكثير منها شاشات مخصصة واختبارات.
   • {n_sys - BASE_COUNT} نظامًا للتوسعة المؤسسية في الأقسام 16 إلى 32. أغلبها يفتح اليوم مسودة محلية في
     شاشة عامة (EnterpriseWorkbenchScreen): حقول وعمليات تُحفظ على الجهاز، دون خادم ولا صلاحيات حقيقية.
   • تحويل هذه الأنظمة إلى أنظمة حقيقية هو الجزء الأكبر من العمل. وكثير منها مؤسسي (مؤسسات وفروع
     ومعلمون وأولياء أمور وفوترة)، وقيمته الكاملة تظهر حين يخدم التطبيق مؤسسة لا شخصًا واحدًا.
     البرومبت يشملها كلها كما طلبت. وإن أردت تقديم ما يخدمك شخصيًا أولًا داخل التنفيذ الواحد، فقل
     ذلك للنموذج.
   • القسم 30 (الاشتراكات والدفع) مكتوب كاملًا، لكنه مقفل حتى تقرر: لا دفع ولا فواتير قبل قرارك.

1. حجم التنفيذ الواحد
   • {n_sys} نظامًا في تنفيذ واحد عمل ضخم، أكبر من سياق أي نموذج في جلسة واحدة.
   • لذلك اشترط البرومبت إيداعًا بعد كل نظام، ودفتر حالة (EXECUTION_STATE.md).
   • هذا لا يقسم المشروع إلى إصدارات: التسليم والحزمة والتقرير واحد في النهاية. الدفتر يمنع فقد
     العمل إذا انقطعت الجلسة، ويمنع إعادة ما اكتمل.

2. ما لا يكتمل دون صاحب المشروع
   • البريد وواتساب: يحتاجان حسابًا رسميًا، ومفاتيح على الخادم، وقوالب معتمدة من Meta لواتساب.
   • العقل السحابي للمساعد: يحتاج مفتاحًا، وله تكلفة شهرية.
   • توقيع الإصدار: يحتاج مفتاحًا.
   • ملفات Firebase الحقيقية.
   سيبنيها النموذج جاهزة، ويعرض حالتها «غير مفعّل». ولن يصبح أي منها مُرسِلًا فعلًا قبل المفاتيح.

3. ما لا يُختبر في السحابة
   في بيئة السحابة لا يوجد هاتف، فهذه تحتاج تجربة يدوية على جهازك:
   • TalkBack، وتكبير النص 200%.
   • البصمة والوجه.
   • التنبيه الدقيق، والتشغيل في الخلفية.
   • التثبيت الفعلي.
   سيُسجّلها التقرير «لم تُختبر» ولن يدّعي نجاحها.

4. محرر الأكواد (5.01)
   • تشغيل كود الطالب بأمان يحتاج أحد خيارين:
     أ. مفسّر محدود داخل التطبيق للأمثلة التعليمية: مجاني، ومحدود اللغات.
     ب. خدمة تنفيذ معزولة على خادم، بحصة: أقوى، ولها تكلفة استضافة.
   • توصيتي: (أ) الآن، و(ب) لاحقًا عند الحاجة.

5. مختبر الشبكات (5.02)
   • المطلوب محاكاة تعليمية للطبقتين الثانية والثالثة: العناوين، والأقنعة، والتوجيه الثابت، وping،
     وVLAN مبسطة.
   • لا محاكاة كاملة لأنظمة الموجّهات. هذا كافٍ للتعلم وصادق في وصفه.

6. التصدير DOCX (4.10)
   • ممكن دون حزمة جديدة: ملف DOCX هو XML داخل ZIP، وحزمة archive موجودة.
   • PDF العربي متاح عبر printing بالخط المضمّن.

7. اللغات
   • التطبيق عربي اليوم.
   • تجهيز البنية للترجمة (ARB) مطلوب في 15.02.
   • ترجمة كل النصوص إلى لغة ثانية عمل كبير منفصل، يُقرر عند الحاجة.

8. ترتيب الأولوية داخل التنفيذ الواحد
   • البرومبت يمشي من 01 إلى 32 كما طلبت.
   • والأساسات المشتركة أولًا، لأن الرئيسية (01) تقرأ من التقويم والاختبارات والمهارات. فلو بُنيت
     الرئيسية قبلها، لاحتاجت إعادة بناء.

9. المساعد الذكي
   • النواة على الجهاز جاهزة، ومختبرة بـ 79 اختبارًا.
   • ينقصها شاشة المحادثة ومدخلها، وهما أول ما يُكمل في الأساسات (6.2).
   • بعد ذلك، يُضاف لكل نظام جديد أمر عربي في المحلّل وفعل في المنفّذ بالنمط نفسه:
     تأكيد، ثم تنفيذ، ثم تراجع.

10. دقة هذه الخارطة
   • الأرقام والأسماء والملفات مستخرجة من الكود عند الإيداع {COMMIT}.
   • «الوظائف المطلوبة» أهداف. بعضها موجود فعلًا، والنموذج يتحقق قبل أن يبني، ولا يعيد ما يعمل.

11. إضافات أقترحها، وهي داخل الخارطة نفسها:
   • لوحة «صحة التطبيق» في الإعدادات: حجم البيانات، وآخر نسخة احتياطية، وحالة التذكيرات،
     والقنوات المفعّلة.
   • وضع «اليوم فقط» في الرئيسية لشاشة الهاتف الصغيرة.
   • اختصارات أيقونة التطبيق في أندرويد: مهمة جديدة، وتركيز، والمساعد.
   • تصدير كل بياناتك في ملف واحد مقروء (JSON وPDF ملخص)، لأن التطبيق لك.
''')

section(f'الملحق أ) كل الشاشات — {len(screens)} شاشة (مولَّد من ملفاتها)')
w('''
لكل شاشة: الملف، والغرض (من تعليق التوثيق)، والمعاملات، والعناوين الظاهرة، والتبويبات والقطع،
وعناوين الأقسام والبطاقات، والحقول، والأزرار، وتلميحات أزرار الأيقونات، والحوارات، والقوائم،
والرقائق، وحالات الفراغ، والبيانات المحلية والسحابية، ومن أين تُفتح وما تفتحه، والمداخل التي
تقود إليها من القائمة الرئيسية، ونتيجة الاختبارات الآلية.
النصوص المجمّعة لكل ملف: إن ضمّ الملف أكثر من شاشة فهي مشتركة بينها.
''')
by_folder = collections.defaultdict(list)
for s in screens:
    by_folder[os.path.dirname(s[1])].append(s)
n = 0
for folder in sorted(by_folder):
    w('')
    w(SUB)
    w(f'المجلد: {folder}')
    w(SUB)
    for name, f, pos in sorted(by_folder[folder], key=lambda x: (x[1], x[2])):
        n += 1
        src = read(f)
        info = file_info[f]
        w('')
        w(f'[{n}/{len(screens)}] {name}')
        w(f'  الملف: {f} ({info["lines"]} سطرًا)')
        doc = doc_before(src, pos)
        w(f'  الغرض: {doc or "—"}')
        ps = params(src, name, pos)
        w('  المعاملات: ' + ('، '.join(ps) if ps else '—'))
        w('  العنوان في الشريط العلوي: ' + join(info['appbar']))
        if info['tabs']:
            w('  التبويبات والقطع: ' + join(info['tabs']))
        if info['titles']:
            w('  عناوين الأقسام والبطاقات: ' + join(info['titles']))
        if info['fields']:
            w('  الحقول وملصقاتها: ' + join(info['fields']))
        if info['buttons']:
            w('  الأزرار: ' + join(info['buttons']))
        if info['tooltips']:
            w('  أزرار الأيقونات (التلميح): ' + join(info['tooltips']))
        if info['dialogs']:
            w('  الحوارات: ' + join(info['dialogs']))
        if info['menus']:
            w('  عناصر القوائم: ' + join(info['menus']))
        if info['chips']:
            w('  الرقائق: ' + join(info['chips']))
        if info['empty']:
            w('  حالات الفراغ: ' + join(info['empty']))
        data = []
        if info['local']:
            data.append('محلي: ' + '، '.join(info['local']))
        if info['collections']:
            data.append('Firestore: ' + '، '.join(info['collections']))
        if info['functions']:
            data.append('دوال الخادم: ' + '، '.join(info['functions']))
        w('  البيانات: ' + (' | '.join(data) if data else ('سحابية' if info['firebase'] else '—')))
        w(f"  بوابة السحابة (CloudRequired/InstitutionScoped): {'نعم' if info['cloud_gate'] else 'لا'}"
          f" • حوارات بحارس التغييرات: {info['guard']} • أزرار تتعطّل أثناء التنفيذ: {info['busy']}"
          f" • رسائل SnackBar: {info['snacks']}")
        opens = [o for o in info['opens'] if o != name]
        if opens:
            w('  تفتح: ' + '، '.join(opens))
        by = sorted(opened_by.get(name, set()) - {name})
        if by:
            w('  تُفتح من: ' + '، '.join(by))
        if menu_route.get(name):
            w('  مداخل القائمة الرئيسية إليها: ' + '؛ '.join(menu_route[name]))
        results = []
        for key, label in MODES:
            r = smoke.get(key, {}).get(name)
            if r:
                results.append(f"{label} {'✓' if r.get('status') == 'ok' and not r.get('errors') else '✗'}")
        it = interaction.get(name)
        if it:
            results.append(f"ضغط {it.get('presses', 0)} زر {'✓' if it.get('status') == 'ok' else '✗'}")
        w('  الاختبارات الآلية: ' + (' • '.join(results) if results
                                    else 'لا تُبنى آليًا (تحتاج معاملات حقيقية)؛ يغطيها اختبار خاص بها'))


# ------------------------------------------------------------ appendix B
def kind_ar(v):
    if v['kind'] == 'callable':
        return 'يستدعيها التطبيق (onCall)'
    if v['kind'] == 'schedule':
        m = re.match(r'every (\d+) (minutes?|hours?)', v['schedule'])
        if m:
            n, unit = int(m.group(1)), m.group(2)
            unit_ar = ('دقيقة' if n in (1,) or n > 10 else 'دقائق') if unit.startswith('minute') \
                else ('ساعة' if n in (1,) or n > 10 else 'ساعات')
            return f'مهمة مجدولة: كل {"" if n == 1 else str(n) + " "}{unit_ar}'
        return 'مهمة مجدولة: ' + v['schedule']
    if v['kind'] == 'event':
        if 'firestore' in v['event']:
            doc = json.loads(v['filters'] or '{}').get('document', '')
            return f'مشغّل: عند كتابة مستند في {doc}'
        if 'storage' in v['event']:
            return 'مشغّل: عند اكتمال رفع ملف إلى Storage (الحاوية الافتراضية)'
        return 'مشغّل: ' + v['event']
    if v['kind'] == 'https':
        return 'نقطة HTTP (لا يستدعيها التطبيق؛ يعود إليها مزوّد خارجي)'
    return 'دالة مساعدة مصدّرة من الوحدة، وليست دالة سحابية'


uncalled = [n for n, v in exports.items() if v['kind'] == 'callable' and not fn_callers.get(n)]
section(f'الملحق ب) دوال الخادم — {fns_ar(len(exports))} في {len(module_info)} وحدة')
w(f'''
المصدر: تحميل backend/functions/index.cjs في Node (tool/docs/backend_exports.cjs)، دون نشر أو اتصال.
العدد: {fns_ar(export_kinds["callable"])} يستدعيها التطبيق، و{count_ar(export_kinds["schedule"], "مهمة مجدولة واحدة", "مهمتان مجدولتان", "مهام مجدولة", "مهمة مجدولة")}،
و{count_ar(export_kinds["event"], "مشغّل أحداث واحد", "مشغّلا أحداث", "مشغّلات أحداث", "مشغّلًا للأحداث")}، و{count_ar(export_kinds["https"], "نقطة HTTP واحدة", "نقطتا HTTP", "نقاط HTTP", "نقطة HTTP")}، و{count_ar(export_kinds["other"], "دالة مساعدة واحدة", "دالتان مساعدتان", "دوال مساعدة", "دالة مساعدة")}.

لكل وحدة: وصفها، وملفاتها، والمجموعات التي يلمسها كودها، والإجراءات التي تقبلها في input.action.
ولكل دالة: نوعها وتشغيلها، ووظيفتها، والشاشات التي تستدعيها (من ذكر اسمها في كود Dart).
• {fns_ar(len(uncalled))} مما يستدعيه التطبيق لم يُذكر اسمها في أي ملف Dart:
  {"، ".join(uncalled)}.
  لكل واحدة منها: أضف واجهة في النظام المناسب، أو اكتب سبب بقائها خادمية.
• كل دوال onCall تفرض App Check (enforceAppCheck: true في كل وحدة)، وكل الدوال في المنطقة
  us-central1. والصلاحية تُفحص على الخادم من الرمز الموثّق (المؤسسة والدور)، لا من مدخلات العميل.
• الوصف مكتوب من اسم الدالة وملاحظة الفهرس وإجراءات الكود. قبل أي تعديل، اقرأ الوحدة نفسها.
''')
index_order = []
for _n, _v in exports.items():
    if _v['module'] not in index_order:
        index_order.append(_v['module'])
n = 0
for mod in index_order:
    info = module_info[mod]
    fns = [k for k, v in exports.items() if v['module'] == mod]
    note = next((exports[k]['note'] for k in fns if exports[k]['note']), '')
    w('')
    w(SUB)
    w(f"الوحدة: backend/functions/{mod}" + (f"  (ملاحظة الفهرس: {note})" if note else '') + f" — {fns_ar(len(fns))}")
    w(SUB)
    w(f"الوصف: {MODULE_AR[mod]}")
    if len(info['files']) > 1:
        w('ملفاتها: ' + '، '.join(info['files']))
    if info['collections']:
        w('المجموعات في كودها: ' + '، '.join(info['collections']))
    if info['actions']:
        w('الإجراءات في input.action: ' + '، '.join(info['actions']))
    for fn in fns:
        n += 1
        v = exports[fn]
        w(f"  [{n}/{len(exports)}] {fn} — {kind_ar(v)}")
        w(f"      الوظيفة: {FN_AR[fn]}")
        if v['kind'] == 'callable':
            callers = caller_names(fn)
            w('      تستدعيها: ' + ('، '.join(callers[:10]) + (f' و{len(callers) - 10} غيرها' if len(callers) > 10 else '')
                                   if callers else 'لا شاشة بعد (انظر مقدمة الملحق)'))
        if v.get('timeout'):
            w(f"      المهلة: {v['timeout']} ثانية")


# ------------------------------------------------------------ appendix C
def fmt_fields(fields, limit=40):
    plain = [f for f in fields if not f.startswith(('…', '?'))]
    optional = [f[1:] for f in fields if f.startswith('?') and f[1:] not in plain]
    spread = [f[1:] for f in fields if f.startswith('…')]
    parts = []
    if plain:
        parts.append('، '.join(plain[:limit]) + (f' (+{len(plain) - limit})' if len(plain) > limit else ''))
    if optional:
        parts.append('وفي حالات: ' + '، '.join(dict.fromkeys(optional)))
    if spread:
        parts.append('ويمتد من: ' + '، '.join(dict.fromkeys(spread)))
    return ' • '.join(parts)


with_fields = sum(1 for r in data_rows if r['write_fields'] or r['rule_fields'] or r['query_fields'])
client_rows = [r for r in data_rows if r['client']]
storage_src = read('storage.rules')
storage_rules = [r for r in master_data_model.parse_rules(storage_src) if r['allows']]
section(f'الملحق ج) نموذج البيانات السحابي — {len(data_rows)} مسارًا في firestore.rules')
w(f'''
المصدر: firestore.rules وكود الخادم، بمحلل في tool/docs/master_data_model.py.
• {len(data_rows) - len(client_rows)} مسارًا للخادم وحده (allow read, write: if false). التطبيق يصل إليها عبر دوال الملحق ب فقط.
• {count_ar(len(client_rows), 'مسار واحد', 'مساران', 'مسارات', 'مسارًا')} يصل إليها التطبيق مباشرة بشروط (مفصلة أدناه أولًا).
• الحقول لكل مسار من ثلاثة مصادر:
  – «حقول الكتابة»: مفاتيح الكائنات التي يكتبها الخادم بـ set وcreate وupdate وadd، مرتبة بعدد مرات الكتابة.
    «في حالات» = حقل يُكتب بشرط. «يمتد من» = كائن يُنسخ كاملًا، وحقوله في الوحدة المذكورة.
  – «حقول الاستعلام»: الحقول المستخدمة في where وorderBy، ولكل استعلام مركّب فهرس في firestore.indexes.json.
  – «حقول القواعد»: الحقول التي تفحصها القاعدة (hasOnly والقيم).
• الحقول المستخرجة حد أدنى لا الشكل الكامل: حقل يُبنى في دالة مساعدة ويُمرَّر باسمه قد لا يظهر.
  للشكل الكامل اقرأ الوحدة المذكورة (خاصة *_logic.cjs و*_transaction.cjs).
• وجد المحلل حقولًا لـ {with_fields} مسارًا من {len(data_rows)}. والباقي مذكورة وحداته لقراءتها.
• المعرّفات: {{institutionId}} من رمز المستخدم الموثّق، و{{userId}} أو {{uid}} صاحب الحساب.
''')


def write_row(r, idx, total):
    w(f"  [{idx}/{total}] {r['path']}")
    w(f"      الوصول: {r['access']}")
    if r['write_fields']:
        w('      حقول الكتابة: ' + fmt_fields(r['write_fields']))
    if r['query_fields']:
        w('      حقول الاستعلام: ' + '، '.join(r['query_fields']))
    if r['rule_fields']:
        w('      حقول القواعد: ' + '، '.join(r['rule_fields']))
    if not (r['write_fields'] or r['query_fields'] or r['rule_fields']):
        w('      الحقول: لم يستخرجها المحلل؛ ' + ('اقرأ الوحدات أدناه.' if r['modules'] else 'لا يكتبها الخادم الحالي باسمها (مسار محجوز أو تكتبه أداة إدارية).'))
    if r['modules']:
        mods = r['modules']
        w('      الوحدات: ' + '، '.join(mods[:8]) + (f' و{len(mods) - 8} غيرها' if len(mods) > 8 else ''))
    if r['dart']:
        w('      في التطبيق مباشرة: ' + '، '.join(f.replace('lib/', '', 1) for f in r['dart'][:6]))
    if r['comment']:
        w(f"      تعليق القاعدة: {r['comment'][:220]}")


groups = [
    ('مسارات يصل إليها التطبيق مباشرة', client_rows),
    ('مسارات المؤسسة (institutions/{institutionId}/…) للخادم وحده',
     [r for r in data_rows if not r['client'] and r['path'].startswith('/institutions/')]),
    ('مسارات المستخدم (users/{userId}/…) للخادم وحده',
     [r for r in data_rows if not r['client'] and r['path'].startswith('/users/')]),
    ('مسارات على مستوى المنصة للخادم وحده',
     [r for r in data_rows if not r['client'] and not r['path'].startswith(('/institutions/', '/users/'))]),
]
idx = 0
for title, rows in groups:
    w('')
    w(SUB)
    w(f'{title} — {len(rows)}')
    w(SUB)
    for r in rows:
        idx += 1
        write_row(r, idx, len(data_rows))
w('')
w(SUB)
w(f'مجموعات يكتبها الخادم وليس لها مسار مستقل في القواعد — {len(data_server_only)}')
w('(تحميها القاعدة الافتراضية: كل ما لا يطابق مسارًا مرفوض للعميل)')
w(SUB)
for r in data_server_only:
    line = f"  • {r['name']}"
    if r['write_fields']:
        line += ' — حقول الكتابة: ' + fmt_fields(r['write_fields'], 25)
    if r['query_fields']:
        line += ' — الاستعلام: ' + '، '.join(r['query_fields'])
    w(line)
    if r['modules']:
        w('      الوحدات: ' + '، '.join(r['modules'][:6]) + (f" و{len(r['modules']) - 6} غيرها" if len(r['modules']) > 6 else ''))
w('')
w(SUB)
w(f"ملفات Storage (storage.rules) — {count_ar(len(storage_rules), 'مسار واحد', 'مساران', 'مسارات', 'مسارًا')}")
w(SUB)
for r in storage_rules:
    w(f"  • {r['path']}")
    w(f"      الوصول: {master_data_model.describe_access(r['allows'])}")
    rel = r['path'].replace('/b/{bucket}/o', '', 1)
    at = storage_src.find('match ' + rel + ' {')
    block = storage_src[at:master_data_model._match_close(storage_src, storage_src.index('{', at + 6 + len(rel)))] if at >= 0 else ''
    limits = []
    for expr in re.findall(r'size\s*<=\s*([\d][\d\s*]*)', block):
        value = 1
        for factor in re.findall(r'\d+', expr):
            value *= int(factor)
        limits.append(f'{value / (1024 * 1024):g} م.ب' if value >= 1024 * 1024 else f'{value} بايت')
    types = re.findall(r"contentType\s*==\s*'([^']+)'", block)
    for group in re.findall(r'contentType\s+in\s*\[([^\]]*)\]', block):
        types += re.findall(r"'([^']+)'", group)
    if limits:
        w('      الحد الأقصى للحجم: ' + '، '.join(dict.fromkeys(limits)))
    if types:
        w('      الأنواع المسموحة: ' + '، '.join(dict.fromkeys(types)))
    if 'contentType == item.mimeType' in block or 'item.mimeType' in block:
        w('      النوع والحجم: يطابقان سجل المرفق المحجوز على الخادم مسبقًا.')

w('')
w(HR)
w(f'نهاية الملف • {n_sys} نظامًا • {len(screens)} شاشة • {len(components)} ملف مكوّنات • {len(designs)} تصميمًا جاهزًا'
  f' • {len(ARCHETYPES)} نمطًا للشاشات • {fns_ar(len(exports))} للخادم • {len(data_rows)} مسارًا للبيانات')
w(HR)

os.makedirs(OUT_DIR, exist_ok=True)
text = '\n'.join(out).rstrip() + '\n'
open(OUT, 'w', encoding='utf-8').write(text)
print(OUT, len(text.splitlines()), 'lines', len(text.encode('utf-8')), 'bytes')
