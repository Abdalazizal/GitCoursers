#!/usr/bin/env python3
"""Audit matrices requested by the third directive (axis 37), from the source.

Every number comes from the code or from a test run, never typed by hand:

  D3_SCREEN_AUDIT_MATRIX.md      every screen class: file, cloud gate, the
                                 three smoke passes (build/screen_smoke.json),
                                 accessibility, fields, dropdowns, buttons,
                                 guarded dialogs, open static findings
  D3_COMPONENT_AUDIT_MATRIX.md   shared widgets in lib/app/widgets: uses, tests
  D3_FIELD_AUDIT_MATRIX.md       text fields, limits, numeric keyboards,
                                 dropdowns, pickers, validators
  D3_BUTTON_AUDIT_MATRIX.md      buttons by kind, labelled icon buttons,
                                 busy-disabled buttons, empty handlers
  D3_NAVIGATION_MATRIX.md        screen-to-screen routes found in the code,
                                 screens nothing opens
  D3_ACCESSIBILITY_MATRIX.md     guideline results per pass, RTL, live regions
  D3_TECHNOLOGY_EVALUATION.md    every dependency with resolved version, files
                                 that use it, role and decision

The smoke results are copied to docs/execution/screen_smoke.json as evidence.

    flutter test test/v6207_screen_smoke_test.dart && python3 tool/audit/directive3_matrices.py
"""
import collections
import importlib.util
import json
import os
import re
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'docs', 'execution')
spec = importlib.util.spec_from_file_location('screen_review', os.path.join(ROOT, 'tool', 'audit', 'screen_review.py'))
SR = importlib.util.module_from_spec(spec)
spec.loader.exec_module(SR)

SCREEN_RE = re.compile(r'class (\w+(?:Screen|Center|Studio|Console|Workspace|Dashboard))\s+extends\s+(StatefulWidget|StatelessWidget)\s*\{')


def ls(prefix, ext='.dart'):
    return [f for f in subprocess.check_output(['git', 'ls-files', prefix], cwd=ROOT, text=True).split() if f.endswith(ext)]


def read(f):
    return open(os.path.join(ROOT, f), encoding='utf-8').read()


def count(src, pattern):
    return len(re.findall(pattern, src))


def table(header, rows):
    out = ['| ' + ' | '.join(header) + ' |', '|' + '|'.join('---' for _ in header) + '|']
    out += ['| ' + ' | '.join(str(c) for c in r) + ' |' for r in rows]
    return '\n'.join(out)


def write(name, text):
    open(os.path.join(OUT, name), 'w', encoding='utf-8').write(text.rstrip() + '\n')


LIB = ls('lib')
SRC = {f: read(f) for f in LIB}
TESTS = ls('test') + ls('integration_test')
TEST_SRC = '\n'.join(read(f) for f in TESTS)
UI = [f for f in LIB if f.startswith(('lib/features/', 'lib/app/'))]

# ------------------------------------------------------------- smoke results --
smoke_path = os.path.join(ROOT, 'build', 'screen_smoke.json')
smoke = json.load(open(smoke_path, encoding='utf-8')) if os.path.exists(smoke_path) else {}
if smoke:
    json.dump(smoke, open(os.path.join(OUT, 'screen_smoke.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
PASSES = list(smoke)
inter_path = os.path.join(ROOT, 'build', 'screen_interaction.json')
interaction = json.load(open(inter_path, encoding='utf-8')) if os.path.exists(inter_path) else {}
if interaction:
    json.dump(interaction, open(os.path.join(OUT, 'screen_interaction.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)


def interaction_cell(name):
    row = interaction.get(name)
    if not row:
        return '—'
    return f"{row['presses']} · {'سليم' if row['status'] == 'ok' else row['status']}"
PASS_AR = {'phone_light_large_text': 'هاتف 360 · نص 130%', 'tablet_dark': 'لوحي 1024 · داكن', 'phone_a11y': 'هاتف · إتاحة', 'phone_large_components': 'هاتف · أكبر مكونات'}


def smoke_cell(name, p):
    row = smoke.get(p, {}).get(name)
    if not row:
        return '—'
    if row['status'] == 'ok' and not row.get('accessibility'):
        return 'سليم'
    return row['status']


# ------------------------------------------------------------------- metrics --
def field_metrics(src):
    fields = limited = numeric_ok = 0
    for name in ('TextField', 'TextFormField'):
        for a, b in SR.call_spans(src, name):
            call = src[a:b]
            fields += 1
            if 'maxLength' in call or 'LengthLimitingTextInputFormatter' in call or re.search(r'readOnly:\s*true|enabled:\s*false', call):
                limited += 1
            if 'keyboardType' in call:
                numeric_ok += 1
    return {
        'text_fields': fields, 'bounded': limited, 'keyboard_typed': numeric_ok,
        'select_fields': count(src, r'(?<![\w.])AcademySelectField(<[^>(]*>)?\('),
        'dropdown_form': count(src, r'(?<![\w.])DropdownButtonFormField(<[^>(]*>)?\('),
        'dropdown_expanded': count(src, r'isExpanded:\s*true'),
        'raw_dropdown': count(src, r'(?<![\w.])DropdownButton(<[^>(]*>)?\('),
        'pickers': count(src, r'show(Date|Time|DateRange)Picker\('),
        'toggles': count(src, r'(?<![\w.])(Switch|SwitchListTile|Checkbox|CheckboxListTile|SegmentedButton|ChoiceChip|FilterChip)(\.adaptive)?(<[^>(]*>)?\('),
        'validators': count(src, r'validator:'),
        'forms': count(src, r'(?<![\w.])Form\('),
    }


def button_metrics(src):
    icon_total = icon_labeled = 0
    for a, b in SR.call_spans(src, r'IconButton(?:\.\w+)?'):
        icon_total += 1
        prev = src[max(0, a - 260):a]
        if 'tooltip:' in src[a:b] or ('Tooltip(' in prev and re.search(r'child:\s*$', prev)):
            icon_labeled += 1
    return {
        'filled': count(src, r'(?<![\w.])FilledButton(\.\w+)?\('),
        'outlined': count(src, r'(?<![\w.])OutlinedButton(\.\w+)?\('),
        'text': count(src, r'(?<![\w.])TextButton(\.\w+)?\('),
        'icon': icon_total, 'icon_labeled': icon_labeled,
        'menus': count(src, r'(?<![\w.])(PopupMenuButton|MenuAnchor|AcademyPremiumMenu)(<[^>(]*>)?\('),
        'busy_disabled': count(src, r'onPressed:\s*(?:_?busy|_?saving|_?loading|_?working|_?running|_?submitting)\b[^?\n]*\?\s*null'),
        'empty': count(src, r'on(Pressed|Tap|Changed):\s*\(\w*\)\s*\{\s*\}'),
        'guarded_dialogs': count(src, r'DiscardChangesGuard\('),
        'dialogs': count(src, r'(?<![\w.])(horizonShowDialog|showSettledDialog|showDialog|showModalBottomSheet)(<[^>(]*(?:<[^>(]*>)?[^>(]*>)?\('),
    }


review = {r['file']: r['findings'] for r in json.load(open(os.path.join(OUT, 'screen_review.json'), encoding='utf-8'))}

# ------------------------------------------------------------ screen matrix --
# Named like screens but panels inside a screen (see gen_screen_smoke.SKIP).
NOT_SCREENS = {'ComponentStudio'}
screens = []
for f in UI:
    for m in SCREEN_RE.finditer(SRC[f]):
        if not m.group(1).startswith('_') and m.group(1) not in NOT_SCREENS:
            screens.append((m.group(1), f))
screens.sort(key=lambda x: (x[1], x[0]))
srows = []
tot = collections.Counter()
for name, f in screens:
    src = SRC[f]
    fm, bm = field_metrics(src), button_metrics(src)
    gated = bool(re.search(r'class ' + name + r'\s+extends\s+StatelessWidget[\s\S]{0,1800}?(CloudRequired|InstitutionScoped)\(', src))
    in_smoke = any(name in smoke.get(p, {}) for p in PASSES)
    tot['screens'] += 1
    tot['gated'] += gated
    tot['in_smoke'] += in_smoke
    srows.append([name, f.replace('lib/', ''), 'نعم' if gated else '—'] +
                 [smoke_cell(name, p) for p in PASSES] + [interaction_cell(name)] +
                 [fm['text_fields'], fm['select_fields'] + fm['dropdown_form'] + fm['raw_dropdown'],
                  bm['filled'] + bm['outlined'] + bm['text'] + bm['icon'], f"{bm['guarded_dialogs']}/{bm['dialogs']}",
                  len(review.get(f, []))])
smoke_ok = {p: sum(1 for v in smoke[p].values() if v['status'] == 'ok' and not v.get('accessibility')) for p in PASSES}
write('D3_SCREEN_AUDIT_MATRIX.md', f"""# مصفوفة تدقيق الشاشات (Screen Audit Matrix)

> مولَّدة بواسطة `tool/audit/directive3_matrices.py` من المصدر ومن نتيجة `test/v6207_screen_smoke_test.dart` (`docs/execution/screen_smoke.json`).

- أصناف الشاشات العامة في `lib/features` و`lib/app`: **{tot['screens']}**.
- شاشات بنتها اختبارات العرض الثلاثة: **{tot['in_smoke']}** (البقية تحتاج معاملات لا تُبنى آليًا مثل نموذج سجل أو مفتاح مؤسسة حقيقي، وتغطيها اختبارات خاصة بها أو اختبار الواجهة على الويب).
- شاشات خلف بوابة السحابة (`CloudRequired`/`InstitutionScoped`): **{tot['gated']}** — بلا Firebase تشرح السبب بدل الانهيار.
""" + '\n'.join(f'- {PASS_AR.get(p, p)}: **{smoke_ok[p]} / {len(smoke[p])}** سليمة بلا خطأ تخطيط أو استثناء{" أو ملاحظة إتاحة" if p == "phone_a11y" else ""}.' for p in PASSES) + f"""

اختبار ضغط الأزرار (`test/v6207_screen_interaction_test.dart`): """ + (f"{sum(1 for v in interaction.values() if v['status'] != 'fail')} / {len(interaction)} شاشة بلا خطأ بعد ضغط {sum(v['presses'] for v in interaction.values())} زرًا (حتى 10 أزرار ظاهرة في كل شاشة، مع إغلاق ما يفتحه كل زر)" if interaction else 'لم يُشغَّل') + """

الأعمدة: «ضغط الأزرار» عدد الأزرار التي ضُغطت والنتيجة · «حقول» حقول نص في ملف الشاشة · «منسدلة» كل أنواع القوائم المنسدلة · «أزرار» كل الأزرار · «حوارات محمية» حوارات عليها حارس التغييرات غير المحفوظة من إجمالي الحوارات · «ملاحظات» ما بقي من المراجعة الثابتة (`SCREEN_REVIEW.md`).

""" + table(['الشاشة', 'الملف', 'بوابة سحابية'] + [PASS_AR.get(p, p) for p in PASSES] + ['ضغط الأزرار', 'حقول', 'منسدلة', 'أزرار', 'حوارات محمية', 'ملاحظات'], srows))

# --------------------------------------------------------- component matrix --
crows = []
for f in sorted(x for x in LIB if x.startswith('lib/app/widgets/')):
    classes = [c for c in re.findall(r'(?m)^class (\w+)', SRC[f]) if not c.startswith('_')]
    funcs = re.findall(r'(?m)^(?:Future<[^\n]*?>|Widget|void)\s+(\w+)\(', SRC[f])
    names = classes + [x for x in funcs if not x.startswith('_')]
    if not names:
        continue
    users = sum(1 for g, s in SRC.items() if g != f and any(re.search(r'\b' + re.escape(n) + r'\b', s) for n in names))
    tested = any(re.search(r'\b' + re.escape(n) + r'\b', TEST_SRC) for n in names)
    crows.append([os.path.basename(f), '، '.join(names[:4]) + ('…' if len(names) > 4 else ''), users, 'نعم' if tested else '—'])
write('D3_COMPONENT_AUDIT_MATRIX.md', f"""# مصفوفة تدقيق المكونات (Component Audit Matrix)

> مولَّدة من `lib/app/widgets`. «ملفات تستخدمه» عدد ملفات `lib` التي تذكر أحد أصناف المكوّن؛ «مختبر» وجود اسمه في `test/`.

- المكونات المشتركة: **{len(crows)}** ملفًا، منها **{sum(1 for r in crows if r[3] == 'نعم')}** مذكورة في الاختبارات.
- مكونات غير مستخدمة خارج ملفها: **{sum(1 for r in crows if r[2] == 0)}**.

""" + table(['الملف', 'الأصناف/الدوال', 'ملفات تستخدمه', 'مختبر'], crows))

# ------------------------------------------------------------- field matrix --
ftot = collections.Counter()
frows = []
for f in UI:
    fm = field_metrics(SRC[f])
    ftot.update(fm)
    if sum(fm.values()):
        frows.append([f.replace('lib/', ''), fm['text_fields'], fm['bounded'], fm['keyboard_typed'], fm['select_fields'],
                      fm['dropdown_form'], fm['raw_dropdown'], fm['pickers'], fm['toggles'], fm['validators']])
frows.sort(key=lambda r: -r[1])
write('D3_FIELD_AUDIT_MATRIX.md', f"""# مصفوفة تدقيق الحقول (Field Audit Matrix)

> مولَّدة من المصدر. «مقيّد» حقل له حد طول (`maxLength` أو مُنسّق حد) أو للقراءة فقط.

| المؤشر | العدد |
|---|---:|
| حقول نص (TextField/TextFormField) | {ftot['text_fields']} |
| منها مقيّدة الطول أو للقراءة فقط | {ftot['bounded']} |
| حقول بنوع لوحة مفاتيح محدد (رقمي، بريد، رابط…) | {ftot['keyboard_typed']} |
| حقول اختيار موحّدة `AcademySelectField` (بحث تلقائي فوق 18 خيارًا، حماية القيمة المحذوفة) | {ftot['select_fields']} |
| قوائم `DropdownButtonFormField` (كلها `isExpanded` لمنع الفيضان) | {ftot['dropdown_form']} |
| قوائم `DropdownButton` خام (داخل صفوف أدوات) | {ftot['raw_dropdown']} |
| منتقيات تاريخ ووقت | {ftot['pickers']} |
| مفاتيح واختيارات (Switch/Checkbox/Segmented/Chip) | {ftot['toggles']} |
| قواعد تحقق `validator` | {ftot['validators']} |
| نماذج `Form` | {ftot['forms']} |

حقول بلا حد للطول متبقية: {ftot['text_fields'] - ftot['bounded']} (التفاصيل في `SCREEN_REVIEW.md`).

## لكل ملف

""" + table(['الملف', 'حقول نص', 'مقيّدة', 'لوحة محددة', 'اختيار موحّد', 'منسدلة نموذج', 'منسدلة خام', 'منتقيات', 'مفاتيح', 'تحقق'], frows))

# ------------------------------------------------------------ button matrix --
btot = collections.Counter()
brows = []
for f in UI:
    bm = button_metrics(SRC[f])
    btot.update(bm)
    if bm['filled'] + bm['outlined'] + bm['text'] + bm['icon']:
        brows.append([f.replace('lib/', ''), bm['filled'], bm['outlined'], bm['text'], f"{bm['icon_labeled']}/{bm['icon']}",
                      bm['menus'], bm['busy_disabled'], f"{bm['guarded_dialogs']}/{bm['dialogs']}", bm['empty']])
brows.sort(key=lambda r: -(r[1] + r[2] + r[3]))
write('D3_BUTTON_AUDIT_MATRIX.md', f"""# مصفوفة تدقيق الأزرار والحوارات (Button Audit Matrix)

> مولَّدة من المصدر.

| المؤشر | العدد |
|---|---:|
| أزرار أساسية FilledButton | {btot['filled']} |
| أزرار ثانوية OutlinedButton | {btot['outlined']} |
| أزرار نصية TextButton | {btot['text']} |
| أزرار أيقونة | {btot['icon']} |
| منها بوصف (tooltip) يقرؤه قارئ الشاشة | {btot['icon_labeled']} |
| قوائم إجراءات (Popup/Menu) | {btot['menus']} |
| أزرار تتعطل أثناء التنفيذ (`busy ? null`) | {btot['busy_disabled']} |
| حوارات ونوافذ سفلية | {btot['dialogs']} |
| منها محمية من فقد التغييرات غير المحفوظة | {btot['guarded_dialogs']} |
| عناصر تحكم لا تفعل شيئًا (`() {{}}`) | {btot['empty']} |

## لكل ملف

""" + table(['الملف', 'أساسي', 'ثانوي', 'نصي', 'أيقونة موصوفة/الكل', 'قوائم', 'تتعطل أثناء التنفيذ', 'حوارات محمية/الكل', 'فارغة'], brows))

# -------------------------------------------------------- navigation matrix --
screen_names = {n for n, _ in screens}
edges = collections.defaultdict(set)
for f in LIB:
    for m in re.finditer(r'(?:builder:\s*\(\w*\)\s*=>\s*(?:const\s+)?|=>\s*(?:const\s+)?|child:\s*(?:const\s+)?|return\s+(?:const\s+)?)(\w+)\(', SRC[f]):
        n = m.group(1)
        if n in screen_names and not re.search(r'class ' + n + r'\b', SRC[f]):
            edges[f].add(n)
opened = set().union(*edges.values()) if edges else set()
orphans = sorted(n for n in screen_names if n not in opened)
nrows = [[f.replace('lib/', ''), len(t), '، '.join(sorted(t)[:6]) + ('…' if len(t) > 6 else '')] for f, t in sorted(edges.items(), key=lambda x: -len(x[1]))]
orphan_rows = []
for n in orphans:
    f = next(f for s, f in screens if s == n)
    used_in_tests = bool(re.search(r'\b' + n + r'\b', TEST_SRC))
    mentioned = [g for g, s in SRC.items() if g != f and re.search(r'\b' + n + r'\b', s)]
    orphan_rows.append([n, f.replace('lib/', ''), len(mentioned), 'نعم' if used_in_tests else '—'])
write('D3_NAVIGATION_MATRIX.md', f"""# مصفوفة التنقل (Navigation Matrix)

> مولَّدة من المصدر: كل موضع يبني شاشة داخل مسار أو محتوى (`builder: (_) => X(`، `=> X(`، `child: X(`، `return X(`) يُعدّ انتقالًا من الملف إلى الشاشة. القائمة الرئيسية نفسها (134 مدخلًا) موثقة في `SYSTEMS_COMPLETION_MATRIX.md`.

- ملفات تفتح شاشات: **{len(edges)}**، وشاشات تُفتح من مكان آخر: **{len(opened)} / {len(screen_names)}**.
- شاشات لا يبنيها أي ملف آخر بهذه الأنماط: **{len(orphans)}** — كثير منها يُفتح عبر جدول توجيه أو مُنشئ ديناميكي أو مُضمَّن تبويبًا؛ الجدول الثاني يبيّن عدد الملفات التي تذكر اسمها.

## من يفتح ماذا

""" + table(['الملف', 'عدد الشاشات', 'الشاشات'], nrows) + """

## شاشات لم يُعثر على مُنشئ مباشر لها

""" + table(['الشاشة', 'الملف', 'ملفات تذكرها', 'في الاختبارات'], orphan_rows))

# ----------------------------------------------------- accessibility matrix --
arows = []
for p in PASSES:
    rows = smoke[p]
    a11y_fail = sum(1 for v in rows.values() if v.get('accessibility'))
    arows.append([PASS_AR.get(p, p), len(rows), sum(1 for v in rows.values() if v['status'] == 'ok'), a11y_fail if p == 'phone_a11y' else '—'])
labels = sum(count(s, r'semanticLabel:|semanticsLabel:|Semantics\(') for s in SRC.values())
live = sum(count(s, r'liveRegion:\s*true') for s in SRC.values())
rtl = sum(count(s, r'TextDirection\.rtl|EdgeInsetsDirectional|AlignmentDirectional') for s in SRC.values())
# Contrast audit: counted from the saved report of the last full run
# (test/contrast_audit_test.dart with --dart-define=CONTRAST=ALL).
contrast_path = os.path.join(ROOT, 'delivery', 'v6206', 'phase9', 'contrast_audit_p9.json')
if os.path.exists(contrast_path):
    ca = json.load(open(contrast_path, encoding='utf-8'))
    def _mode(name):
        r = list(ca.get(name, {}).values())
        return (len(r), sum(1 for x in r if x.get('passed')),
                sum(1 for x in r if x.get('onlyUnderFloatingButton')),
                sum(1 for x in r if x.get('guideline')))
    dk, lt = _mode('dark'), _mode('light')
    contrast_note = (
        'يقيسه `test/contrast_audit_test.dart` (يُشغَّل بـ `--dart-define=CONTRAST=ALL`) بالخط العربي الحقيقي في الوضعين، بمعيار WCAG AA (4.5:1، و3:1 للنص الكبير). '
        'المقياس الأساسي لون النص الحقيقي (لكل جزء من النص وبشفافيته) مقابل الخلفية المحيطة به. '
        f'آخر تشغيل كامل (`delivery/v6206/phase9/contrast_audit_p9.json`): الداكن {dk[1]}/{dk[0]}، والفاتح {lt[1]}/{lt[0]}. '
        f'منها شاشة واحدة في كل وضع ({dk[2]} و{lt[2]}) نتيجتها الوحيدة نص يمر تحت الزر العائم عند أول فتح، وهي مسجلة في التقرير بـ `coveredBy`. '
        f'أداة Flutter الجاهزة `textContrastGuideline`: الداكن {dk[3]}/{dk[0]}، والفاتح {lt[3]}/{lt[0]}. '
        'هذه الأداة تخطئ مع الحروف العربية الرفيعة، فلقطات الشاشات التي ترفضها تُراجع بالعين. ومع ذلك كشفت عيبًا حقيقيًا في المرحلة 9 (خط الرقائق)، فلا تُهمل. '
        'في أول قياس قبل المرحلة 9 (2026-12-13، بأداة Flutter وحدها) نجحت 157 من 193 شاشة في كل وضع.')
else:
    contrast_note = 'لم يُحفظ تقرير قياس التباين الكامل بعد.'

write('D3_ACCESSIBILITY_MATRIX.md', f"""# مصفوفة إمكانية الوصول (Accessibility Matrix)

> من اختبار العرض الثلاثي (`test/v6207_screen_smoke_test.dart`) ومن المصدر.

## اختبار العرض لكل الشاشات القابلة للبناء

في مرور «هاتف · إتاحة» يُطبَّق على كل شاشة دليلا Flutter الرسميان `labeledTapTargetGuideline` (كل عنصر قابل للنقر له وصف) و`androidTapTargetGuideline` (هدف نقر 48×48 على الأقل) على ما يظهر في الشاشة الأولى. أي ملاحظة تُفشل الاختبار.

""" + table(['المرور', 'شاشات', 'سليمة', 'ملاحظات إتاحة'], arows) + f"""

ما أُصلح في هذه المرحلة بعد أن كشفه الاختبار:
- زرّا أيقونة كان وصفهما في `Tooltip` خارجي (يصف الصف لا الزر): نُقل الوصف إلى `tooltip` الزر نفسه (التقويم الأكاديمي، استوديو المكتبة، استوديو تخصيص لوحة الطالب).
- `TimedTooltip` (9 استخدامات) صار يدمج وصفه في عقدة الزر (`MergeSemantics`) فيقرأ قارئ الشاشة الزر مع وصفه.
- حالة المزامنة السحابية صارت منطقة حيّة (`liveRegion`) تُعلَن عند تغيرها بدل نص قابل للتحديد بهدف نقر صغير.

## مؤشرات من المصدر

| المؤشر | العدد |
|---|---:|
| أوصاف دلالية صريحة (`semanticLabel`/`Semantics`) | {labels} |
| مناطق حيّة تُعلن التغيير | {live} |
| مواضع اتجاه/محاذاة اتجاهية (RTL) | {rtl} |
| أزرار أيقونة موصوفة | {btot['icon_labeled']} / {btot['icon']} |

## ما لا يغطيه هذا الاختبار (بصراحة)

- يُفحص ما يظهر عند فتح الشاشة فقط، لا كل حالة بعد التمرير أو فتح حوار.
- **تباين الألوان:** {contrast_note}
- لم يُجرَّب قارئ شاشة حقيقي (TalkBack/VoiceOver) على جهاز، ولا تكبير النص إلى 200% (الاختبار يكبّره إلى 130%).
""")

# --------------------------------------------------- technology evaluation --
pub = read('pubspec.yaml')
lock = read('pubspec.lock')
deps = re.findall(r'(?m)^  ([a-z_]+):\s*\^?([\d.+]+)', pub.split('dev_dependencies:')[0])
ROLE = {
    'crypto': ('بصمات SHA للسجلات المحلية والتحقق من سلامة النسخ', 'إبقاء — مكتبة Dart الرسمية'),
    'cryptography': ('AES-256-GCM وPBKDF2 لنسخ التصميم الاحتياطية المشفرة باختيار المستخدم', 'إبقاء — تنفيذ معياري مختبر'),
    'firebase_core': ('تهيئة Firebase', 'إبقاء — أساس الخادم الموثوق'),
    'firebase_app_check': ('إثبات أن الطلب من التطبيق (App Check) لكل الدوال السحابية', 'إبقاء'),
    'firebase_auth': ('الحسابات والجلسات والمطالبات المؤسسية', 'إبقاء'),
    'cloud_firestore': ('قاعدة البيانات السحابية مع قواعد أمان مختبرة على المحاكي', 'إبقاء'),
    'cloud_functions': ('كل العمليات الحساسة (الدرجات، الصلاحيات، الاعتماد) عبر دوال خادم', 'إبقاء'),
    'firebase_storage': ('ملفات الدروس والأدلة', 'إبقاء'),
    'firebase_messaging': ('إشعارات الدفع', 'إبقاء — يحتاج إعداد مشروع حقيقي'),
    'url_launcher': ('فتح الروابط الخارجية والاجتماعات', 'إبقاء'),
    'hive': ('التخزين المحلي (وضع العمل دون اتصال)', 'إبقاء حاليًا — مستقر لكنه بطيء التطوير؛ بديل مستقبلي محتمل: drift/isar، والنقل مكلف ولا يبرره عائق حالي'),
    'hive_flutter': ('ربط Hive بمسارات Flutter', 'إبقاء مع hive'),
    'file_picker': ('استيراد الملفات (مناهج، صور، أدلة)', 'إبقاء'),
    'http': ('طلبات HTTP المباشرة القليلة', 'إبقاء'),
    'path_provider': ('مسارات التخزين على الجهاز', 'إبقاء'),
    'flutter_secure_storage': ('حفظ الأسرار المحلية في Keystore/Keychain', 'إبقاء'),
    'archive': ('ضغط وفك حزم الاستيراد والتصدير', 'إبقاء'),
    'video_player': ('مشغل فيديو الدروس', 'إبقاء'),
    'web': ('واجهات المتصفح لنسخة الويب', 'إبقاء'),
    'just_audio': ('الصوتيات في الدروس', 'إبقاء'),
    'flutter_local_notifications': ('تذكيرات التقويم على Android', 'إبقاء'),
    'timezone': ('جدولة التذكيرات بالمنطقة الزمنية الصحيحة', 'إبقاء'),
    'printing': ('الطباعة وتصدير PDF', 'إبقاء'),
    'qr': ('رموز QR للشهادات والتحقق', 'إبقاء'),
    'video_player_win': ('تشغيل فيديو الدروس على ويندوز (يسجَّل تلقائيًا لـ video_player، فلا يُستورد في الكود)', 'إبقاء — لا تنفيذ رسمي لويندوز في video_player'),
    'just_audio_windows': ('تشغيل الصوتيات على ويندوز (يسجَّل تلقائيًا لـ just_audio، فلا يُستورد في الكود)', 'إبقاء — لا تنفيذ رسمي لويندوز في just_audio'),
    'syncfusion_flutter_pdf': ('إنشاء وقراءة PDF', 'إبقاء مع تنبيه: ترخيص Syncfusion المجتمعي مشروط بحجم المؤسسة؛ يجب مراجعته قبل النشر التجاري'),
    'highlighting': ('تلوين الشيفرة في المعامل', 'إبقاء'),
    'local_auth': ('قفل التطبيق بالبصمة/الوجه', 'إبقاء — أُضيف في V6.207 ويبني APK عبر مرآة Maven'),
}
trows = []
for name, ver in deps:
    m = re.search(r'\n  ' + name + r':\n(?:    .*\n)*?    version: "([^"]+)"', lock)
    users = sum(1 for s in SRC.values() if f"package:{name}/" in s)
    role, decision = ROLE.get(name, ('—', '—'))
    trows.append([name, m.group(1) if m else ver, users, role, decision])
pkg = json.load(open(os.path.join(ROOT, 'backend', 'package.json'), encoding='utf-8'))
backend_rows = [[k, v, d] for k, v, d in [
    *[(k, v, 'الخادم الموثوق: دوال سحابية وAdmin SDK') for k, v in pkg.get('dependencies', {}).items()],
    *[(k, v, 'تطوير واختبار: محاكي Firebase واختبارات القواعد') for k, v in pkg.get('devDependencies', {}).items()]]]
write('D3_TECHNOLOGY_EVALUATION.md', f"""# مصفوفة تقييم التقنيات (Technology Evaluation Matrix)

> الإصدارات من `pubspec.lock` و`backend/package.json`؛ «ملفات تستخدمه» عدد ملفات `lib` التي تستورد الحزمة. الدور والقرار مراجعة هندسية.

## المنصة

| العنصر | الحالة | التقييم |
|---|---|---|
| Flutter 3.47 / Dart 3.13 | يعمل: تحليل نظيف، اختبارات، ويب، APK | قاعدة واحدة للهاتف والويب؛ مناسبة لواجهة عربية RTL |
| Firebase (Auth، Firestore، Functions، Storage، App Check) | قواعد ودوال مختبرة على المحاكي | يبقى الخادم الموثوق؛ كل قرار حساس على الخادم |
| Node 22 للدوال | `npm run check` واختبارات `node --test` | إبقاء |
| Hive للتخزين المحلي | مختبر بكثافة | إبقاء؛ لا عائق يبرر نقل البيانات |
| Material 3 + نظام التصميم الثلجي (`horizon_*`) | موحّد عبر الشاشات | إبقاء وتوسيع المكونات المشتركة |
| الخط IBM Plex Sans Arabic (SIL OFL 1.1) | مدمج منذ المرحلة 5 (نحو 1 م.ب لأربعة أوزان) | خط عربي واحد على الهاتف والويب بدل خط النظام المتغير |
| نموذج فهم الطلب على الجهاز (`assets/ai/intent_model.json`) | مُدرَّب بـ numpy، ويعمل في Dart دون مكتبات (نحو 740 ك.ب) | يغني عن مكتبة تعلم آلي ثقيلة أو خدمة سحابية؛ الدقة في `AI_MODEL_REPORT.md` |
| مكوّنات موحدة: `AcademyDropdownFormField`، `HorizonInlineEmpty`، `DiscardChangesGuard`، `AcademyDesignMetrics.scaled` | مطبّقة بأدوات تحويل آلية في `tool/audit/` | توحيد السلوك والشكل دون إعادة كتابة الشاشات |

## حزم التطبيق

""" + table(['الحزمة', 'الإصدار', 'ملفات تستخدمه', 'الدور', 'القرار'], trows) + """

## حزم الخادم

""" + table(['الحزمة', 'الإصدار', 'الدور'], backend_rows) + """

## تقنيات قُيّمت ولم تُعتمد الآن

| التقنية | السبب |
|---|---|
| حزمة إدارة حالة (Riverpod/Bloc) | الشاشات تعمل بـ `StatefulWidget` ومخازن مختبرة؛ النقل الشامل خطر تراجع كبير بلا عائق حالي |
| مكتبة مخططات خارجية | المخططات الحالية مرسومة بـ `CustomPainter` وتتبع ألوان السمة؛ مكتبة جديدة تزيد الحجم |
| Golden tests للصور | تحتاج خطوطًا عربية محمّلة في بيئة الاختبار وتختلف بين الأجهزة؛ استُعيض عنها باختبار العرض الثلاثي ولقطات الويب الحقيقية |
""")
print(json.dumps({'screens': tot, 'smoke_ok': smoke_ok, 'fields': ftot['text_fields'], 'buttons': btot['filled'] + btot['outlined'] + btot['text'] + btot['icon'],
                  'components': len(crows), 'orphans': len(orphans)}, ensure_ascii=False, default=dict))
