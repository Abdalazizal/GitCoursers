#!/usr/bin/env python3
"""Static per-screen review (V6.207 phase 4).

For every screen file under lib/features and lib/app it checks the patterns
that most often hurt real users, and writes docs/execution/SCREEN_REVIEW.md
plus a JSON with every finding (file, line, rule):

  field_no_limit      TextField/TextFormField without maxLength or an
                      inputFormatters length limit (unbounded input)
  numeric_no_keyboard a field whose label asks for a number but which does
                      not set a numeric keyboardType
  icon_no_tooltip     IconButton without tooltip (no accessible label)
  hard_color          Color(0x...) literals outside brand/palette files
  empty_handler       onPressed/onTap: () {} (control that does nothing)
  fixed_width         SizedBox/Container width >= 500 without constraints
                      (may overflow phones); dialog content and children of
                      horizontal scroll views are clamped/intended and skipped

A field can be exempted from the keyboard rule (never from the length limit)
with a justified `// review-ok: <reason>` comment inside its call (for example
comma-separated numbers that need a comma key).

    python3 tool/audit/screen_review.py
"""
import json
import os
import re
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
OUT = os.path.join(ROOT, 'docs', 'execution')

# Files that define palettes or brand colours on purpose.
COLOR_ALLOWED = (
    'lib/app/design_tokens.dart', 'lib/app/brand/', 'lib/app/appearance.dart',
    'lib/app/institution_visual', 'lib/core/catalog/catalog_visuals.dart',
    'lib/app/widgets/institution_snow', 'lib/features/home/widgets/student_customization_studio.dart',
)
# Colour literals reviewed by hand (V6.207 phase 4) and kept on purpose.
REVIEWED_PALETTES = {
    'lib/features/academy/widgets/academy_program_visual_identity.dart': 'هوية البرامج: لوحة ألوان التصميم المؤسسي',
    'lib/features/home/widgets/academic_appointments_hub.dart': 'لوحة ألوان مركز المواعيد (ثوابت التصميم)',
    'lib/features/calendar/widgets/calendar_pro_ui.dart': 'تدرج البطل الداكن ممزوجًا بألوان السمة',
    'lib/app/widgets/horizon_mountain_art.dart': 'رسم توضيحي (جبال) بألوانه',
    'lib/features/academy/academy_daily_schedule_screen.dart': 'ألوان فئات الجدول التي يختارها المستخدم',
    'lib/features/academy/widgets/academy_timetable_grid.dart': 'ألوان فئات الجدول التي يختارها المستخدم',
    'lib/features/home/widgets/day_plan_design.dart': 'لوحة ألوان خطة اليوم (ثوابت التصميم)',
    'lib/features/home/widgets/student_dashboard_premium.dart': 'تدرج البطل الداكن ممزوجًا بألوان السمة',
    'lib/features/calendar/academic_calendar_screen.dart': 'ألوان أحداث التقويم المختارة',
    'lib/features/administration/foundation_design.dart': 'لوحة ألوان واجهة الإدارة الداكنة',
    'lib/app/horizon_theme_extension.dart': 'تعريف ألوان السمة نفسها',
    'lib/features/academy/lesson_video_panel.dart': 'طبقة تحكم الفيديو الداكنة فوق الصورة',
    'lib/features/academy/academy_competencies_screen.dart': 'نص فاتح فوق بطل البرنامج الداكن الثابت',
    'lib/features/academy/academy_prerequisites_screen.dart': 'نص فاتح فوق بطل البرنامج الداكن الثابت',
    'lib/features/administration/foundation_report_design.dart': 'لوحة ألوان تقارير الإدارة',
    'lib/features/home/learner_dashboard_screen.dart': 'ألوان المؤشرات التي يختارها المستخدم',
    'lib/features/library/library_studio_screen.dart': 'ألوان أنواع ملفات المكتبة',
    'lib/features/academy/academy_competency_assessment_screen.dart': 'نص فاتح فوق بطل البرنامج الداكن الثابت',
    'lib/features/academy/academy_competency_cohort_rate_screen.dart': 'نص فاتح فوق بطل البرنامج الداكن الثابت',
    'lib/features/academy/academy_competency_evidence_screen.dart': 'نص فاتح فوق بطل البرنامج الداكن الثابت',
    'lib/features/academy/academy_competency_history_screen.dart': 'نص فاتح فوق بطل البرنامج الداكن الثابت',
    'lib/features/calendar/widgets/calendar_insight_strip.dart': 'لون تحذير الأولوية العالية (كهرماني)',
    'lib/features/academy/academy_program_week_screen.dart': 'نص فاتح فوق بطل البرنامج الداكن الثابت',
    'lib/features/home/widgets/premium_today_summary.dart': 'لون تقدم فوق بطل داكن ثابت',
}
NUMERIC_LABEL = re.compile(r"labelText:\s*'[^']*(عدد|المدة|بالثواني|بالدقائق|بالساعات|الدقائق|الساعات|الدرجة|درجة|رقم|نسبة|الحد الأقصى|السعة|الحد الأسبوعي|المبلغ|الميزانية|السنة|الترتيب|العمر|الوزن|limit|count|minutes|seconds)[^']*'")


def files():
    out = subprocess.check_output(['git', 'ls-files', 'lib/features', 'lib/app'], cwd=ROOT, text=True).split()
    return [f for f in out if f.endswith('.dart')]


def call_spans(src, name):
    """Yield (start, end) of each `name(` call with balanced parentheses."""
    for m in re.finditer(r'(?<![\w.])' + name + r'\(', src):
        depth, i = 0, m.end() - 1
        while i < len(src):
            c = src[i]
            if c == '(':
                depth += 1
            elif c == ')':
                depth -= 1
                if depth == 0:
                    yield m.start(), i + 1
                    break
            elif c in '\'"':
                q = c
                i += 1
                while i < len(src) and src[i] != q:
                    if src[i] == '\\':
                        i += 1
                    i += 1
            i += 1


def review(path):
    src = open(os.path.join(ROOT, path), encoding='utf-8').read()
    line = lambda pos: src.count('\n', 0, pos) + 1
    found = []
    for name in ('TextField', 'TextFormField'):
        for a, b in call_spans(src, name):
            call = src[a:b]
            readonly = re.search(r'readOnly:\s*true|enabled:\s*false', call)
            # `review-ok` excuses only the keyboard rule; every field needs a limit.
            if not readonly and 'maxLength' not in call and 'LengthLimitingTextInputFormatter' not in call:
                found.append(('field_no_limit', line(a)))
            if 'review-ok' in call:
                continue
            multiline = re.search(r'maxLines:\s*(null|[2-9]|\d{2,})', call)
            if NUMERIC_LABEL.search(call) and 'keyboardType' not in call and not readonly and not multiline:
                found.append(('numeric_no_keyboard', line(a)))
    for a, b in call_spans(src, 'IconButton'):
        # A Tooltip/TimedTooltip wrapping the button also labels it.
        prev = src[max(0, a - 260):a]
        wrapped = 'Tooltip(' in prev and re.search(r'child:\s*$', prev)
        if 'tooltip:' not in src[a:b] and not wrapped:
            found.append(('icon_no_tooltip', line(a)))
    if not path.startswith(COLOR_ALLOWED) and path not in REVIEWED_PALETTES:
        for m in re.finditer(r'Color\(0x[0-9A-Fa-f]{8}\)', src):
            found.append(('hard_color', line(m.start())))
    for m in re.finditer(r'on(Pressed|Tap|Changed):\s*\(\w*\)\s*\{\s*\}', src):
        found.append(('empty_handler', line(m.start())))
    for m in re.finditer(r'(?:SizedBox|Container)\(\s*width:\s*(\d{3,4})(?:\.0)?\s*,', src):
        if int(m.group(1)) >= 500:
            ctx = src[max(0, m.start() - 400):m.start()]
            before = src[max(0, m.start() - 160):m.start()]
            # A dialog clamps its content to the screen (Dialog/AlertDialog
            # constraints), and a child of a horizontal scroll view is meant
            # to be wider than the screen: neither can overflow
            # (test/v6207_dialog_width_test.dart checks the dialog case).
            in_dialog = re.search(r'(content:|Dialog\(\s*child:)\s*(const\s+)?$', before)
            in_hscroll = 'scrollDirection: Axis.horizontal' in before
            if 'ConstrainedBox' not in ctx and 'LayoutBuilder' not in ctx and not in_dialog and not in_hscroll:
                found.append(('fixed_width', line(m.start())))
    return found


def main():
    rows, total = [], {}
    for f in files():
        found = review(f)
        for rule, _ in found:
            total[rule] = total.get(rule, 0) + 1
        rows.append({'file': f, 'findings': [{'rule': r, 'line': l} for r, l in found]})
    json.dump(rows, open(os.path.join(OUT, 'screen_review.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    names = {
        'field_no_limit': 'حقل نص بلا حد للطول',
        'numeric_no_keyboard': 'حقل رقمي بلا لوحة أرقام',
        'icon_no_tooltip': 'زر أيقونة بلا وصف (إتاحة)',
        'hard_color': 'لون ثابت لا يتبع المظهر',
        'empty_handler': 'عنصر تحكم لا يفعل شيئًا',
        'fixed_width': 'عرض ثابت كبير قد يفيض على الهاتف',
    }
    lines = ['# مراجعة الشاشات الثابتة (حقول، تحقق، إتاحة، ألوان)', '',
             '> مولَّد بواسطة `tool/audit/screen_review.py` من المصدر. كل سطر نتيجة قاعدة آلية، وقد يحتاج حكمًا بشريًا.', '',
             f'- الملفات المفحوصة: **{len(rows)}**.',
             f'- الملفات التي فيها ملاحظات: **{sum(1 for r in rows if r["findings"])}**.', '',
             '| القاعدة | العدد |', '|---|---:|']
    palettes = ['', '## ألوان ثابتة رُوجعت وأُبقيت عمدًا', '', '| الملف | السبب |', '|---|---|'] + [
        f'| {k.replace("lib/", "")} | {v} |' for k, v in REVIEWED_PALETTES.items()]
    for k, v in names.items():
        lines.append(f'| {v} (`{k}`) | {total.get(k, 0)} |')
    lines += palettes
    lines += ['', '## الملاحظات المتبقية لكل ملف', '', '| الملف | الملاحظات |', '|---|---|']
    for r in rows:
        if r['findings']:
            counts = {}
            for x in r['findings']:
                counts[x['rule']] = counts.get(x['rule'], 0) + 1
            lines.append(f"| {r['file'].replace('lib/', '')} | " + '، '.join(f'{names[k]}: {v}' for k, v in counts.items()) + ' |')
    open(os.path.join(OUT, 'SCREEN_REVIEW.md'), 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
    print(json.dumps(total, ensure_ascii=False), len(rows))


if __name__ == '__main__':
    main()
