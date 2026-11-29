"""Offline source-integrity gate. Not a replacement for flutter analyze/test."""
from pathlib import Path
import re
root = Path(__file__).resolve().parent.parent
appearance = (root / 'lib/app/appearance.dart').read_text(encoding='utf-8')
app = (root / 'lib/app/app.dart').read_text(encoding='utf-8')
ui = root / 'lib/app/widgets'
checks = {
    'known unsupported ThemeData parameters absent':
        'dropdownButtonTheme:' not in appearance and
        'textStyle: WidgetStatePropertyAll(TextStyle(color: foreground))' not in appearance,
    'library selection persisted as exact identity':
        "'activeDesignName': activeDesignName" in appearance and
        'selected: a.activeDesignName == design.key' in appearance,
    'central scroll behavior installed':
        'AcademyScrollBehavior()' in app and
        (ui / 'academy_scroll_behavior.dart').exists(),
    'dropdown reads central shape':
        'AcademyDesignMetrics.borderRadius(context)' in
        (ui / 'academy_select_field.dart').read_text(),
    'menus read central shape':
        'AcademyDesignMetrics.borderRadius(context)' in
        (ui / 'academy_premium_menu.dart').read_text(),
    'toolbar reads central shape':
        'AcademyDesignMetrics.borderRadius(context)' in
        (ui / 'academy_action_toolbar.dart').read_text(),
    'dashboard double intrinsics removed':
        'rows.add(IntrinsicHeight' not in
        (root / 'lib/features/home/home_module_screen.dart').read_text(),
    'color picker throttles global app rebuilds':
        '_openColorPicker(' in appearance and
        'Duration(milliseconds: 100)' in appearance,
    'new regression widget tests exist':
        (root / 'test/v437_global_visual_identity_test.dart').is_file(),
}
for label, passed in checks.items():
    print(('PASS' if passed else 'FAIL'), label)
if not all(checks.values()):
    raise SystemExit(1)
print(f'Source-level gate: {sum(checks.values())}/{len(checks)}; Flutter compilation NOT tested.')
