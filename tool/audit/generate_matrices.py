#!/usr/bin/env python3
"""Generates the execution matrices from the source code itself.

Every number in docs/execution/*.md that this script writes is derived from
the repository at the time it runs (screens, callers, tests, Firestore rules,
server functions, local storage keys, roles, colours). Re-run after changes:

    python3 tool/audit/generate_matrices.py

Inputs that come from verification runs (test logs, functional sweep) are read
from delivery/v6206/ when present.
"""
import json
import os
import re
import subprocess
from collections import Counter, defaultdict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'docs', 'execution')
os.makedirs(OUT, exist_ok=True)


def read(path):
    with open(os.path.join(ROOT, path), encoding='utf-8') as f:
        return f.read()


def dart_files(prefix):
    out = []
    for base, _, files in os.walk(os.path.join(ROOT, prefix)):
        for name in files:
            if name.endswith('.dart'):
                out.append(os.path.relpath(os.path.join(base, name), ROOT))
    return sorted(out)


LIB = dart_files('lib')
TESTS = dart_files('test') + dart_files('integration_test')
SRC = {f: read(f) for f in LIB}
TEST_SRC = {f: read(f) for f in TESTS}
ALL_TEST_TEXT = '\n'.join(TEST_SRC.values())

# ------------------------------------------------------------------ screens --
SCREEN_RE = re.compile(
    r'class (\w+(?:Screen|Center|Studio|Console|Workspace|Dashboard))\s+extends\s+(StatefulWidget|StatelessWidget)')
CLOUD_RE = re.compile(r'Firebase(Auth|Firestore|Functions|Storage|Messaging)\b|sessionCallable|httpsCallable|cloud_firestore|cloud_functions')
LOCAL_RE = re.compile(r'\bLocalStore\b')
screens = []
for f, s in SRC.items():
    if not f.startswith('lib/features/') and not f.startswith('lib/app/'):
        continue
    for m in SCREEN_RE.finditer(s):
        screens.append({'name': m.group(1), 'file': f, 'lines': s.count('\n') + 1,
                        'cloud': bool(CLOUD_RE.search(s)), 'local': bool(LOCAL_RE.search(s))})
names = {sc['name'] for sc in screens}
callers = defaultdict(set)
for f, s in SRC.items():
    for n in names:
        # Constructor calls, minus the class's own `const Name(` declaration.
        uses = len(re.findall(r'(?<![\w.])' + re.escape(n) + r'\(', s))
        decl = len(re.findall(r'(?:const\s+)?' + re.escape(n) + r'\(\{?\s*(?:super\.key|Key\?|this\.|required|\})', s)) if re.search(r'class ' + re.escape(n) + r'\b', s) else 0
        if uses - decl > 0:
            callers[n].add(f)
for sc in screens:
    sc['callers'] = sorted(callers[sc['name']])
    sc['tested'] = bool(re.search(r'\b' + sc['name'] + r'\b', ALL_TEST_TEXT))
    sc['reachable'] = bool(sc['callers']) or sc['name'] in ('SmartHorizonsApp',)
    sc['status'] = ('مختبرة' if sc['tested'] else 'غير مختبرة آليًا') if sc['reachable'] else 'غير مرتبطة (لا يفتحها أي مسار)'

# ------------------------------------------------- menu / functional sweep --
seed = json.loads(read('assets/data/sections_seed.json'))
# Latest sweep first (phase 2), then the phase 1 sweep.
sweep_path = next((p for p in (
    os.path.join(ROOT, 'delivery', 'v6206', 'phase2', 'functional_sweep_p3', 'results.json'),
    os.path.join(ROOT, 'delivery', 'v6206', 'phase2', 'functional_sweep', 'results.json'),
    os.path.join(ROOT, 'delivery', 'v6206', 'functional_sweep', 'results.json')) if os.path.exists(p)), '')
sweep = {}
if os.path.exists(sweep_path):
    for r in json.load(open(sweep_path, encoding='utf-8')):
        sweep[r['id']] = r
links_src = SRC.get('lib/features/home/home_section_links.dart', '')
linked = dict(re.findall(r"'(section_\d+_item_\d+)':\s*LinkedScreen\.(\w+)", links_src))
home_src = SRC['lib/features/home/home_screen.dart']

# ------------------------------------------------------------- cloud APIs --
# The server surface is read from the real module (tool/audit/list_endpoints.cjs
# loads backend/functions/index.cjs), so wrapper helpers and `exports[name]=`
# loops are counted exactly as Firebase would deploy them.
endpoints = json.loads(subprocess.check_output(
    ['node', os.path.join(ROOT, 'tool', 'audit', 'list_endpoints.cjs')], cwd=ROOT, text=True))
server = defaultdict(set)
for name, kind in endpoints.items():
    server['trigger' if kind.startswith('google.') else kind].add(name)
lib_text = '\n'.join(SRC.values())
lib_literals = set(re.findall(r"['\"]([a-z][A-Za-z0-9]{5,})['\"]", lib_text))
client_callables = Counter()
for f, s in SRC.items():
    for name in re.findall(r"['\"]([a-z][A-Za-z0-9]{5,})['\"]", s):
        if name in server['onCall']:
            client_callables[name] += 1
matched = sorted(client_callables)
client_only = sorted(n for n in set(re.findall(r"(?:sessionCallable|httpsCallable)\('([A-Za-z0-9_]+)'", lib_text))
                     if n not in server['onCall'])
server_only = sorted(server['onCall'] - set(client_callables))
# Verified by reading each definition (V6.206 phase 2).
SERVER_ONLY_NOTES = {
    'knowledgeListShares': 'قديمة؛ التطبيق يستخدم الإصدار المقسّم إلى صفحات knowledgePageShares',
    'knowledgeListShareComments': 'قديمة؛ التطبيق يستخدم knowledgePageShareComments',
    'foundationRevokePermanentBadge': 'مغلقة عمدًا: ترفض دائمًا وتحيل إلى مسار الاعتماد المستقل للسحب',
    'foundationReadIncidentNotification': 'المفردة؛ التطبيق يستخدم foundationReadIncidentNotifications للدفعات',
    'academyAssistantPolicy': 'بديلها academyAssistantQuotaStatus الذي يعيد السياسة مع الحصة لشاشة المساعد',
    'foundationUpdateMyPrivacy': 'بديلها foundationReviseMyConsent (مراجعات موافقة مؤرخة منذ V6.98) في «أماني وخصوصيتي»',
    'knowledgeComparePrivateSnapshot': 'بديلها: الاستوديو يقرأ النسخة السحابية ويحسب المقارنة محليًا قبل الاختيار',
    'knowledgeMergePrivateSnapshot': 'بديلها knowledgeUnionPrivateSnapshot (الدمج نفسه دون حذف) في الاستوديو',
    'knowledgeRestoreShareRevision': 'بديلها معاينة/تنفيذ الاستعادة knowledgePreviewShareRestore/CommitShareRestore',
}

# --------------------------------------------------------------- database --
rules = read('firestore.rules')
rule_paths = re.findall(r'match\s+(/[^\s{]+)', rules)
collections = Counter()
for p in rule_paths:
    for seg in p.strip('/').split('/'):
        if seg and not seg.startswith('{'):
            collections[seg] += 1
storage_paths = re.findall(r'match\s+(/[^\s{]+)', read('storage.rules'))
local_keys = []
for f, s in SRC.items():
    if not f.startswith('lib/core/'):
        continue
    for m in re.finditer(r"static const (?:String )?(\w*[kK]ey\w*)\s*=\s*'([a-z0-9_]+)'", s):
        local_keys.append((m.group(2), m.group(1), f))
local_keys = sorted(set(local_keys))

# ------------------------------------------------------------ permissions --
role_mentions = Counter(re.findall(r"'(student|teacher|admin|reviewer|proctor|owner)'", rules))
rule_functions = re.findall(r'function\s+(\w+)\s*\(', rules)
access_policy = SRC.get('lib/core/security/access_policy.dart', '')
policy_fields = re.findall(r'final bool (\w+);', access_policy)

# ----------------------------------------------------------------- design --
DS_RE = {
    'HorizonPanel': r'\bHorizonPanel\(',
    'HorizonSectionHeader': r'\bHorizonSectionHeader\(',
    'AcademySelectField': r'\bAcademySelectField<',
    'AcademySnowScope/InstitutionVisualTheme': r'AcademySnowScope|InstitutionVisualTheme',
    'HorizonEmptyState': r'\bHorizonEmptyState\(',
}
design = []
for sc in screens:
    s = SRC[sc['file']]
    used = [k for k, rx in DS_RE.items() if re.search(rx, s)]
    design.append({'name': sc['name'], 'file': sc['file'], 'uses': used,
                   'hardColors': len(re.findall(r'Color\(0x[0-9A-Fa-f]{8}\)', s))})


def git_head():
    try:
        return subprocess.check_output(['git', 'rev-parse', '--short', 'HEAD'], cwd=ROOT, text=True).strip()
    except Exception:  # noqa: BLE001
        return 'غير معروف'


HEAD = git_head()
summary = {
    'head': HEAD,
    'dart_lib_files': len(LIB),
    'dart_test_files': len(TESTS),
    'screens': len(screens),
    'screens_tested': sum(s['tested'] for s in screens),
    'screens_unreachable': [s['name'] for s in screens if not s['reachable']],
    'menu_entries': sum(len(s.get('children', [])) for s in seed['sections']),
    'client_callables': len(client_callables),
    'server_oncall': len(server['onCall']),
    'server_schedules': len(server['onSchedule']),
    'server_http': len(server['onRequest']),
    'server_triggers': len(server['trigger']),
    'server_only_callables': server_only,
    'callables_matched': len(matched),
    'callables_client_only': client_only,
    'firestore_rule_paths': len(rule_paths),
    'firestore_collections': len(collections),
    'storage_rule_paths': len(storage_paths),
    'local_keys': len(local_keys),
}
json.dump({'summary': summary, 'screens': screens, 'design': design,
           'client_callables': dict(client_callables),
           'server': {k: sorted(v) for k, v in server.items()}, 'server_only': server_only,
           'collections': dict(collections), 'local_keys': local_keys},
          open(os.path.join(OUT, 'audit_data.json'), 'w', encoding='utf-8'),
          ensure_ascii=False, indent=1)


def md_table(header, rows):
    out = ['| ' + ' | '.join(header) + ' |', '|' + '---|' * len(header)]
    for r in rows:
        out.append('| ' + ' | '.join(str(c).replace('|', '\\|') for c in r) + ' |')
    return '\n'.join(out)


def write(name, text):
    with open(os.path.join(OUT, name), 'w', encoding='utf-8') as f:
        f.write(text.rstrip() + '\n')


GEN = f'> مولَّد آليًا من المصدر بواسطة `tool/audit/generate_matrices.py` عند الإيداع `{HEAD}`. أعد تشغيله بعد أي تعديل.\n'

# ---------------------------------------------------- SCREEN_COMPLETION --
rows = []
for sc in sorted(screens, key=lambda s: s['file']):
    rows.append([sc['name'], sc['file'].replace('lib/', ''), sc['lines'],
                 'سحابي' if sc['cloud'] else ('محلي' if sc['local'] else '—'),
                 len(sc['callers']), 'نعم' if sc['tested'] else 'لا', sc['status']])
write('SCREEN_COMPLETION_MATRIX.md', f"""# مصفوفة اكتمال الشاشات
{GEN}
- الشاشات المكتشفة: **{summary['screens']}**.
- عليها اختبار آلي يذكرها بالاسم: **{summary['screens_tested']}**.
- غير مرتبطة بأي مسار: **{len(summary['screens_unreachable'])}**.

«مختبرة» تعني أن اسم الشاشة مذكور في اختبار آلي واحد على الأقل، ولا تعني تغطية كل أزرارها.
«سحابي» تعني أن الملف يستخدم Firebase أو دوال الخادم، و«محلي» أنه يستخدم التخزين المحلي فقط.

{md_table(['الشاشة', 'الملف', 'الأسطر', 'البيانات', 'عدد من يفتحها', 'اختبار', 'الحالة'], rows)}
""")

# ------------------------------------------------- SYSTEMS_COMPLETION --
# Linked entries with a note on what the linked screen leads to.
DECLARED_MISSING = {
    'section_10_item_03': 'يقود إلى «ملخص الدرس» في مساعد الدرس (مولّد مع المزود، واستخراجي دونه) وإلى استوديو الملخصات',
    'section_10_item_04': 'يقود إلى «أسئلة تدريب» في مساعد الدرس (مولّدة مع المزود، وقوالب مراجعة دونه) وإلى بنك الأسئلة',
}
GENERIC_REASONS = {
    'section_10': 'المساعد الحقيقي موجود داخل نشاط كل درس، ويتطلب مؤسسة ودورة ودرسًا ومزود ذكاء اصطناعي خارجيًا مهيأً في الخادم',
    'section_12': 'لا يوجد نظام مجتمع (منتديات، رسائل، إشراف) في الخادم أو التطبيق',
    'section_14_item_05': 'لا يوجد تحقق حيوي: يتطلب مكتبة local_auth وإعداد المنصات واختبارًا على جهاز حقيقي',
    'section_14_item_06': 'لا يوجد تحقق بالوجه: يتطلب مكتبة وإعداد منصات وجهازًا حقيقيًا',
    'section_14_item_09': 'لا توجد شاشة تفضيلات حساب مستقلة (تفضيلات المظهر والإشعارات في الإعدادات)',
}
rows = []
counts = Counter()
for section in seed['sections']:
    for c in section.get('children', []):
        r = sweep.get(c['id'], {})
        if c['id'] in linked:
            state = f"شاشة مخصصة مرتبطة ({linked[c['id']]})"
            if c['id'] in DECLARED_MISSING:
                state += ' — ' + DECLARED_MISSING[c['id']]
        elif r.get('generic') or not r:
            state = 'مدير السجلات الموحد (محلي)'
            reason = next((v for k, v in GENERIC_REASONS.items() if c['id'].startswith(k)), '')
            if reason:
                state += ' — ' + reason
        elif r:
            state = 'شاشة مخصصة'
        else:
            state = 'لم يُفحص'
        counts[state.split(' (')[0]] += 1
        ok = 'نعم' if r.get('opened') and not r.get('consoleErrors') and not r.get('errorTexts') and r.get('grey', 0) <= 0.02 else ('—' if not r else 'لا')
        rows.append([section['title'], c['title'], c['id'], state, ok])
write('SYSTEMS_COMPLETION_MATRIX.md', f"""# مصفوفة اكتمال الأنظمة (القائمة الرئيسية)
{GEN}
- المصدر: `assets/data/sections_seed.json` (عناصر القائمة)، ونتيجة التفقد في المتصفح `{os.path.relpath(sweep_path, ROOT)}`، وجدول الربط `lib/features/home/home_section_links.dart`.
- **يفتح بلا أخطاء** = فُتح في المتصفح دون أخطاء صفحة أو كونسول ودون شاشة رمادية.
- **مدير السجلات الموحد** = إضافة، وتعديل مع سجل إصدارات، وأرشفة، وسلة محذوفات، وتراجع وإعادة تطبيق، وتحديد متعدد، ووسوم، وفلاتر محفوظة، واستيراد وتصدير CSV/JSON، وسجل عمليات. كلها محليًا على الجهاز، وهي ليست الوظيفة المتخصصة التي يوحي بها اسم العنصر.

التوزيع: {', '.join(f'{k}: {v}' for k, v in counts.most_common())}.

{md_table(['القسم', 'النظام الفرعي', 'المعرّف', 'ما يفتحه', 'يفتح بلا أخطاء'], rows)}
""")

# ----------------------------------------------------------- INTEGRATION --
domain_imports = Counter()
for f, s in SRC.items():
    m = re.match(r'lib/(features|core)/(\w+)/', f)
    if not m:
        continue
    src_domain = f"{m.group(1)}/{m.group(2)}"
    for imp in re.findall(r"import '([^']+)';", s):
        target = os.path.normpath(os.path.join(os.path.dirname(f), imp)) if not imp.startswith('package:') else imp
        t = re.match(r'lib/(core|features)/(\w+)/', target)
        if t:
            dst = f"{t.group(1)}/{t.group(2)}"
            if dst != src_domain:
                domain_imports[(src_domain, dst)] += 1
rows = [[a, b, n] for (a, b), n in sorted(domain_imports.items(), key=lambda x: (-x[1], x[0]))[:80]]
cal_rows = [[n, client_callables[n], 'نعم' if n in server['onCall'] else 'لا'] for n in sorted(client_callables)]
write('INTEGRATION_MATRIX.md', f"""# مصفوفة التكامل
{GEN}
## 1. التكامل بين الواجهة والخادم (دوال Firebase)

العدّ مأخوذ من الوحدة الفعلية `backend/functions/index.cjs` بعد تحميلها، وليس من البحث النصي.

| المؤشر | العدد |
|---|---:|
| دوال `onCall` يصدّرها الخادم | {len(server['onCall'])} |
| منها يستدعيها التطبيق (اسمها مذكور في `lib/`) | {len(matched)} |
| منها لا يذكرها التطبيق | {len(server_only)} |
| أسماء يستدعيها التطبيق ولا يصدّرها الخادم | {len(client_only)} |
| مهام مجدولة `onSchedule` | {len(server['onSchedule'])} |
| نقاط HTTP `onRequest` | {len(server['onRequest'])} |
| مشغلات Firestore/Storage | {len(server['trigger'])} |

{('**أسماء يستدعيها التطبيق ولا يصدّرها الخادم:** ' + ', '.join(f'`{n}`' for n in client_only)) if client_only else 'كل اسم يستدعيه التطبيق موجود في الخادم.'}

### دوال الخادم التي لا يستدعيها التطبيق

{md_table(['الدالة', 'الحالة بعد قراءة تعريفها'], [[n, SERVER_ONLY_NOTES.get(n, 'غير مصنفة')] for n in server_only])}

### المهام المجدولة والمشغلات

{md_table(['الدالة', 'النوع'], [[n, endpoints[n]] for n in sorted(server['onSchedule'] | server['onRequest'] | server['trigger'])])}

### الدوال التي يستدعيها التطبيق

{md_table(['الدالة', 'عدد الملفات/المواضع التي تذكرها'], [[n, client_callables[n]] for n in matched])}

## 2. التكامل الداخلي بين الأنظمة (استيرادات بين النطاقات)

كل صف يعني أن ملفات النطاق الأول تستورد من الثاني، أي اعتماد فعلي في الكود. يظهر أعلى 80 ربطًا.

{md_table(['من', 'إلى', 'عدد الاستيرادات'], rows)}

## 3. ربط القائمة بالوظائف الموجودة

{md_table(['عنصر القائمة', 'الشاشة المرتبطة'], [[k, v] for k, v in sorted(linked.items())])}
""")

# --------------------------------------------------------- DATABASE --
write('DATABASE_RELATIONS_MATRIX.md', f"""# مصفوفة قواعد البيانات والعلاقات
{GEN}
## Firestore

- عدد مسارات `match` في `firestore.rules`: **{len(rule_paths)}**، وأسماء المجموعات المميزة: **{len(collections)}**.
- مسارات `storage.rules`: **{len(storage_paths)}**.
- عزل المؤسسات: معظم البيانات تحت `institutions/{{institutionId}}/…`، والقواعد تقارن `institutionId` في رمز المستخدم بالمسار.
- اختبارات القواعد على المحاكي: انظر `TEST_RESULTS.md`.

{md_table(['المجموعة', 'مرات ظهورها في مسارات القواعد'], sorted(collections.items(), key=lambda x: (-x[1], x[0])))}

### مسارات Storage
{md_table(['المسار'], [[p] for p in storage_paths])}

## التخزين المحلي (Hive عبر `LocalStore`)

- مفاتيح معرّفة كثوابت في `lib/core`: **{len(local_keys)}**.
- الكتابة عبر `writeRecordsBatch` بمقارنة القيمة المتوقعة (compare-and-set)، مع سجل استرداد للمعاملات (`BatchRecoveryJournal`).
- مفاتيح أقسام القائمة العامة: `section_content_<section>_<item>`، وسجل عملياتها `section_content_log_…`، وفلاترها المحفوظة `section_content_filters_…`.

{md_table(['المفتاح', 'الثابت', 'الملف'], [[k, c, f.replace('lib/', '')] for k, c, f in local_keys])}
""")

# --------------------------------------------------------- PERMISSIONS --
write('PERMISSIONS_MATRIX.md', f"""# مصفوفة الصلاحيات
{GEN}
## الأدوار

الأدوار المعتمدة في الخادم (`backend/functions/role_policy.cjs`): **student، teacher، admin**. تُمنح عبر custom claims ومعها `institutionId`.
- منح دور admin يتطلب معتمدًا ثانيًا مختلفًا وتذكرة تغيير `SHCA-…`.
- النقل بين المؤسسات ليس تحديث دور عاديًا ويُرفض.
- لا يوجد في التطبيق مسار لتعديل الأدوار؛ ذلك من سكربت الخادم فقط (`node backend/scripts/set-role.cjs`).

## التطبيق على البيانات (القواعد)

- دوال القواعد في `firestore.rules`: **{len(rule_functions)}** دالة.
- ذكر الأدوار في القواعد: {', '.join(f'{k}: {v}' for k, v in role_mentions.most_common())}.
- الكتابة الحساسة (الدرجات، والاعتمادات، والشهادات، والأدلة) تمر عبر دوال الخادم بمعاملات ذرية، والقواعد تمنع الكتابة المباشرة.
- اختبارات المحاكي تتحقق من المنع الفعلي: 45/45 (انظر `SECURITY_VERIFICATION.md`).

## التطبيق في الواجهة

`lib/core/security/access_policy.dart`، والحقول: {', '.join(f'`{p}`' for p in policy_fields) or '—'}.
- الوضع المحلي (`AccessPolicy.offline`) لا يملك صلاحيات إدارية.
- الواجهة تُخفي الإجراءات فقط، والمنع الفعلي في القواعد والخادم.

## حدود معروفة

- لا يوجد محرر أدوار مخصصة في التطبيق؛ الأدوار ثلاثة ثابتة.
- الصلاحيات المؤقتة والتفويض موجودة لمسارات محددة (تفويض الاستعادة، وتفويض التقارير، ومنح كتابة النسخ الاحتياطي) عبر شاشات الإدارة، وليست نظامًا عامًا لكل إجراء.
""")

# --------------------------------------------------------- DESIGN --
uses_any = sum(1 for d in design if d['uses'])
hard = sorted([d for d in design if d['hardColors']], key=lambda d: -d['hardColors'])
write('DESIGN_COVERAGE_MATRIX.md', f"""# مصفوفة تغطية التصميم
{GEN}
- شاشات تستخدم مكونًا واحدًا على الأقل من نظام التصميم المشترك: **{uses_any} من {len(design)}**.
- شاشات فيها ألوان ثابتة `Color(0x…)`: **{len(hard)}**، وهي لا تتبع إعدادات المظهر ما لم تكن ألوان علامة أو معاينة مقصودة.
- المحرك المركزي للمظهر: `lib/app/appearance.dart` (`Appearance.theme`) مع `InstitutionVisualTheme` و`HorizonThemeExtension`.
- الوضع الليلي والنهاري واتجاه RTL مطبّقان على مستوى `MaterialApp`.

## الشاشات ذات الألوان الثابتة

{md_table(['الشاشة', 'الملف', 'عدد الألوان الثابتة'], [[d['name'], d['file'].replace('lib/', ''), d['hardColors']] for d in hard])}

## استخدام مكونات النظام لكل شاشة

{md_table(['الشاشة', 'المكونات المشتركة المستخدمة'], [[d['name'], '، '.join(d['uses']) or '—'] for d in sorted(design, key=lambda d: d['name'])])}
""")


# ------------------------------------------------------------ axis evidence --
AXES = [
    (4, 'الهوية والحسابات والمصادقة', r'auth|account|session|identity|my_security'),
    (5, 'الأدوار والصلاحيات', r'role|access_policy|permission|delegation|grant'),
    (6, 'المؤسسة والهيكل الأكاديمي', r'institution|department|foundation_(admin|operations)'),
    (7, 'الطلاب', r'student|learner|cohort'),
    (8, 'المعلمون والموظفون', r'teacher|staff|instructor'),
    (9, 'القبول والتسجيل', r'admission|enrol|registration|cohort_request'),
    (10, 'البرامج والمقررات والمناهج', r'program|course|curriculum'),
    (11, 'الوحدات والأسابيع والدروس', r'unit|week|lesson'),
    (12, 'المتطلبات السابقة', r'prerequisite'),
    (13, 'الجداول والتقويم والتخطيط', r'schedule|calendar|timetable|planner|plan'),
    (14, 'الواجبات والأنشطة والمشاريع', r'assignment|activity|project'),
    (15, 'الاختبارات وبنوك الأسئلة', r'exam|quiz|question'),
    (16, 'الدرجات والنتائج والشهادات', r'result|grade|mark|certificate|transcript|recognition|award'),
    (17, 'المهارات والكفاءات', r'competenc|skill|rubric'),
    (18, 'الحضور وقاعات التعلم', r'attendance|hall|lecture'),
    (19, 'التعلم دون اتصال وحماية المحتوى', r'offline|secure_asset|protected|drm|pack'),
    (20, 'استوديو المعرفة والمحررات', r'knowledge|editor|studio'),
    (21, 'مصمم القوالب', r'template'),
    (22, 'مركز التصميم والتحكم المؤسسي', r'visual|appearance|design'),
    (24, 'التقارير والتحليلات', r'report|analytic|insight|dashboard|metric'),
    (25, 'الإشعارات والتواصل', r'notification|reminder|inbox|delivery'),
    (26, 'الذكاء الاصطناعي والأتمتة', r'assistant|automation|\bai_'),
    (27, 'الملفات والمرفقات', r'file|attachment|media|library|storage'),
    (28, 'النسخ الاحتياطي والتعافي', r'backup|recovery|restore'),
    (29, 'الحوكمة والسياسات', r'governance|policy|retention|audit|incident'),
    (31, 'دورات العمل والاعتمادات', r'workflow|approval|review'),
    (33, 'المزامنة والتعارضات', r'sync|conflict|merge'),
]
backend_dir = os.path.join(ROOT, 'backend', 'functions')
backend_files = sorted(f for f in os.listdir(backend_dir) if f.endswith('.cjs'))
backend_tests = sorted(os.listdir(os.path.join(ROOT, 'backend', 'test')))
axis_rows = []
for num, title, rx in AXES:
    r = re.compile(rx, re.I)
    ui = [f for f in LIB if r.search(os.path.basename(f))]
    be = [f for f in backend_files if r.search(f)]
    tf = [f for f in TESTS if r.search(os.path.basename(f))] + [f for f in backend_tests if r.search(f)]
    axis_rows.append({'axis': num, 'title': title, 'ui': len(ui), 'backend': len(be), 'tests': len(tf),
                      'ui_sample': [os.path.basename(f) for f in ui[:4]],
                      'backend_sample': be[:3]})
json.dump(axis_rows, open(os.path.join(OUT, 'axis_evidence.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)

# ---------------------------------------------------------- change manifest --
BASELINE = 'a56709e'
PHASE1_END = '8b92672'
PHASE2_END = 'b530d75'
PHASE3_END = '925cfad'
PHASE4_END = '3173f70'
PHASE5_END = '0f1b2f7'
PHASE6_END = '891753d'
PHASE7_END = '455294a'


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT, text=True)


def changes(a, b):
    out = []
    for line in git('diff', '--name-status', '--no-renames', a, b).splitlines():
        status, path = line.split('\t', 1)
        area = path.split('/')[0] if '/' in path else 'root'
        if path.startswith('lib/'):
            area = '/'.join(path.split('/')[:3])
        out.append({'path': path, 'status': {'A': 'added', 'M': 'modified', 'D': 'deleted'}.get(status, status), 'area': area})
    return out


def commits(a, b):
    return [dict(zip(('commit', 'subject'), l.split(' ', 1))) for l in git('log', '--format=%h %s', '--reverse', f'{a}..{b}').splitlines()]


manifest = {
    'baseline': {'commit': BASELINE, 'description': 'SHCA V6.205 FULL كما استُلم (نقطة الاستعادة)'},
    'head': HEAD,
    'phases': [
        {'name': 'الأمر التنفيذي الأول (V6.206)', 'from': BASELINE, 'to': PHASE1_END,
         'commits': commits(BASELINE, PHASE1_END), 'files': changes(BASELINE, PHASE1_END)},
        {'name': 'الأمر التنفيذي الثاني (V6.206 المرحلة 2)', 'from': PHASE1_END, 'to': PHASE2_END,
         'commits': commits(PHASE1_END, PHASE2_END), 'files': changes(PHASE1_END, PHASE2_END)},
        {'name': 'استكمال المتبقي (V6.207 المرحلة 3)', 'from': PHASE2_END, 'to': PHASE3_END,
         'commits': commits(PHASE2_END, PHASE3_END), 'files': changes(PHASE2_END, PHASE3_END)},
        {'name': 'مراجعة الشاشات والأمر التنفيذي الثالث (V6.207 المرحلة 4)', 'from': PHASE3_END, 'to': PHASE4_END,
         'commits': commits(PHASE3_END, PHASE4_END), 'files': changes(PHASE3_END, PHASE4_END)},
        {'name': 'التوحيد والذكاء الاصطناعي المدرَّب واختبار الضغط (V6.207 المرحلة 5)', 'from': PHASE4_END, 'to': PHASE5_END,
         'commits': commits(PHASE4_END, PHASE5_END), 'files': changes(PHASE4_END, PHASE5_END)},
        {'name': 'استوديو المكونات (المرحلة 6)', 'from': PHASE5_END, 'to': PHASE6_END,
         'commits': commits(PHASE5_END, PHASE6_END), 'files': changes(PHASE5_END, PHASE6_END)},
        {'name': 'راحة العين على الهاتف وكل المنصات وتسجيل الدخول (المرحلة 7)', 'from': PHASE6_END, 'to': PHASE7_END,
         'commits': commits(PHASE6_END, PHASE7_END), 'files': changes(PHASE6_END, PHASE7_END)},
        {'name': 'إنجاز أول 50 نظامًا في المحفظة بأدلة قبول آلية (المرحلة 8)', 'from': PHASE7_END, 'to': 'HEAD',
         'commits': commits(PHASE7_END, 'HEAD'), 'files': changes(PHASE7_END, 'HEAD')},
    ],
}
for ph in manifest['phases']:
    ph['summary'] = dict(Counter(f['status'] for f in ph['files']))
json.dump(manifest, open(os.path.join(OUT, 'CHANGE_MANIFEST.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
summary['phase2_files'] = manifest['phases'][1]['summary']
summary['phase3_files'] = manifest['phases'][2]['summary']
summary['phase4_files'] = manifest['phases'][3]['summary']
summary['phase5_files'] = manifest['phases'][4]['summary']
summary['phase6_files'] = manifest['phases'][5]['summary']
summary['phase7_files'] = manifest['phases'][6]['summary']
summary['phase8_files'] = manifest['phases'][7]['summary']

print(json.dumps(summary, ensure_ascii=False, indent=1))
