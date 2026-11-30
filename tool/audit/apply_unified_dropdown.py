#!/usr/bin/env python3
"""Codemod (V6.207 unification): every dropdown in lib/ uses the app's one
dropdown component.

  DropdownButtonFormField<T>(...)  ->  AcademyDropdownFormField<T>(...)
  DropdownButton<T>(...)           ->  AcademyDropdown<T>(...)

Both components take the same parameters as the Flutter widgets they wrap
(lib/app/widgets/academy_dropdown.dart), so only the name and an import
change. The wrapper files themselves are skipped.

    python3 tool/audit/apply_unified_dropdown.py && dart format <files>
"""
import os
import re
import subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SKIP = {'lib/app/widgets/academy_dropdown.dart', 'lib/app/widgets/academy_select_field.dart'}


def main():
    files = [f for f in subprocess.check_output(['git', 'ls-files', 'lib'], cwd=ROOT, text=True).split()
             if f.endswith('.dart') and f not in SKIP]
    changed = 0
    for f in files:
        path = os.path.join(ROOT, f)
        src = open(path, encoding='utf-8').read()
        out = re.sub(r'(?<![\w.])DropdownButtonFormField(?=\s*[<(])', 'AcademyDropdownFormField', src)
        out = re.sub(r'(?<![\w.])DropdownButton(?=\s*[<(])', 'AcademyDropdown', out)
        if out == src:
            continue
        if 'academy_dropdown.dart' not in out:
            rel = os.path.relpath(os.path.join(ROOT, 'lib/app/widgets/academy_dropdown.dart'), os.path.dirname(path))
            i = out.index('import ')
            out = out[:i] + f"import '{rel}';\n" + out[i:]
        open(path, 'w', encoding='utf-8').write(out)
        changed += 1
        print(f)
    print('files', changed)


if __name__ == '__main__':
    main()
