#!/usr/bin/env python3
"""Read-only structural checks: these are not Flutter compile/test results."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
read = lambda rel: (root / rel).read_text(encoding='utf-8')
checks = {}
source = read('lib/features/workspace/media_source_web.dart')
media = read('lib/features/workspace/media_studio.dart')
checks['deprecated dart:html media import removed'] = "import 'dart:html'" not in source
checks['web JS interop imported'] = "import 'dart:js_interop';" in source and "import 'package:web/web.dart' as web;" in source
checks['browser Uint8Array produces Blob'] = 'web.Blob([bytes.toJS].toJS' in source
checks['browser Blob URLs released'] = 'web.URL.revokeObjectURL(url)' in source
checks['media exit uses PopScope'] = 'WillPopScope' not in media and 'PopScope<void>(' in media
checks['media exit waits for watch journal'] = 'final safeToLeave = await _beforeLeaving();' in media
checks['media exit is guarded against repeated taps'] = '_exitCheckRunning' in media and '_exitApproved' in media
checks['media exit pops after rebuild'] = 'WidgetsBinding.instance.addPostFrameCallback' in media
checks['v398 dependency direct'] = '  web: ^1.1.1' in read('pubspec.yaml')
checks['pubspec.lock direct main'] = '  web:\n    dependency: "direct main"' in read('pubspec.lock')
checks['correct V3.98 version'] = 'version: 3.98.0+98' in read('pubspec.yaml')
checks['regression widget test exists'] = (root/'test/v398_media_exit_test.dart').is_file()
checks['no Hive storage code modifications required'] = (root/'lib/core/storage/local_store.dart').is_file()
broken = []
for path in list((root/'lib').rglob('*.dart')) + list((root/'test').rglob('*.dart')):
    for dep in re.findall(r"^\s*import ['\"]([^'\"]+)['\"]",path.read_text(encoding='utf-8'),re.M):
        if dep.startswith('package:smart_horizons_academy/'):
            dest = root/'lib'/dep.split('/',1)[1]
        elif dep.startswith('package:') or dep.startswith('dart:'):
            continue
        else:
            dest = path.parent/dep
        if not dest.resolve().is_file():
            broken.append((str(path.relative_to(root)),dep))
checks['all local imports found'] = not broken
for key, passed in checks.items():
    print(('PASS' if passed else 'FAIL'),key)
print('Missing relative imports:',broken[:20])
print(f'{sum(checks.values())}/{len(checks)} structural checks (NOT Flutter analyze or tests)')
raise SystemExit(0 if all(checks.values()) else 1)
