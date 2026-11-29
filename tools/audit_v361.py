#!/usr/bin/env python3
"""Static repository audit. NOT a substitute for Dart analyzer or Flutter tests."""
import csv
import json
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parents[1]
lib = root / 'lib'
all_dart = sorted((*lib.rglob('*.dart'), *(root / 'test').rglob('*.dart')))
issues = []
json_count = 0
for f in (root / 'assets').rglob('*.json'):
    try:
        json.loads(f.read_text(encoding='utf-8-sig'))
        json_count += 1
    except Exception as exc:
        issues.append(f'Invalid JSON {f.relative_to(root)}: {exc}')

seed = json.loads((root / 'assets/data/sections_seed.json').read_text(encoding='utf-8'))
sections = seed.get('sections', [])
keys = [(s.get('id'), c.get('id')) for s in sections for c in s.get('children', [])]
if len(sections) != 15 or len(keys) != 134 or len(set(keys)) != 134:
    issues.append(f'Unexpected catalog: {len(sections)} / {len(keys)} / {len(set(keys))}')
with (root / 'docs/TRACEABILITY_AR.csv').open(encoding='utf-8-sig', newline='') as f:
    trace = list(csv.DictReader(f))
if {r['Requirement ID'] for r in trace} != {cid for _, cid in keys}:
    issues.append('Traceability IDs disagree with seed catalog')
if 'version: 3.61.0+61' not in (root / 'pubspec.yaml').read_text():
    issues.append('Wrong manifest version')

# Parse local import URIs: doesn't fetch packages; cannot verify SDK API usage.
local_imports = 0
for dart in all_dart:
    text = dart.read_text(encoding='utf-8')
    for uri in re.findall(r"\b(?:import|export|part)\s+['\"]([^'\"]+)['\"]", text):
        if uri.startswith('dart:') or uri.startswith('package:flutter') or uri.startswith('package:firebase'):
            continue
        if uri.startswith('package:'):
            prefix = 'package:smart_horizons_academy/'
            if uri.startswith(prefix):
                target = lib / uri[len(prefix):]
            else:
                # Other external package imports are validated by flutter pub get.
                continue
        else:
            target = dart.parent / uri
        local_imports += 1
        if not target.is_file():
            issues.append(f'Missing import in {dart.relative_to(root)}: {uri}')

# Bounded delimiter pass for new/modified files. Strings/comments are skipped.
# Delimiter balance alone is not a Dart grammar check.
changed = [
    'lib/features/home/home_screen.dart',
    'lib/features/home/section_content_screen.dart',
    # catalog_insights.dart uses nested Dart string interpolation that this
    # lightweight tokenizer cannot parse; Flutter analyzer must check it.
    'lib/core/catalog/section_records.dart',
    'lib/core/security/access_policy.dart',
    'lib/core/storage/backup_codec.dart',
    'lib/core/storage/extended_backup_validation.dart',
    'lib/features/workspace/study_workspace.dart',
    'lib/core/assessments/objective_quiz.dart',
    'lib/core/labs/network_link_model.dart',
    'lib/features/assessments/objective_quiz_screen.dart',
    'lib/features/labs/network_link_lab_screen.dart',
]

def delimiters(src):
    stack = []
    i, n = 0, len(src)
    pairs = {')': '(', '}': '{', ']': '['}
    while i < n:
        if src.startswith('//', i):
            k = src.find('\n', i + 2)
            i = n if k == -1 else k + 1
            continue
        if src.startswith('/*', i):
            depth = 1
            i += 2
            while i < n and depth:
                if src.startswith('/*', i):
                    depth += 1; i += 2
                elif src.startswith('*/', i):
                    depth -= 1; i += 2
                else: i += 1
            if depth: return 'unterminated block comment'
            continue
        raw = src[i] in 'rR' and i + 1 < n and src[i + 1] in "'\""
        qpos = i + 1 if raw else i
        if src[qpos] in "'\"":
            quote = src[qpos]
            triple = src.startswith(quote * 3, qpos)
            i = qpos + (3 if triple else 1)
            closing = quote * (3 if triple else 1)
            while i < n and not src.startswith(closing, i):
                if src[i] == '\\' and not raw: i += 2
                else: i += 1
            if i >= n: return 'unterminated string'
            i += len(closing)
            continue
        c = src[i]
        if c in '({[': stack.append((c,i))
        elif c in ')}]':
            if not stack or stack[-1][0] != pairs[c]:
                return f'unmatched {c} offset {i}'
            stack.pop()
        i += 1
    return f'unclosed {stack[-1]}' if stack else None

for path in changed:
    file = root / path
    if not file.is_file():
        issues.append(f'Missing changed file: {path}')
    else:
        problem = delimiters(file.read_text(encoding='utf-8'))
        if problem: issues.append(f'{path}: {problem}')

backup = (lib/'features/workspace/study_workspace.dart').read_text(encoding='utf-8')
for item in ['ObjectiveQuiz.questionsKey', 'ObjectiveQuiz.attemptsKey',
             "'network_link_scenarios_v1'"]:
    if backup.count(item) < 3:
        issues.append(f'Backup key not wired for export/import/cloud: {item}')

# Independent reference calculation (not execution of Dart implementation).
reference_total_ms = (1500 * 8 / (10 * 1000)) + (200 / 200000 * 1000) + 2
if abs(reference_total_ms - 4.2) > 1e-12:
    issues.append('Independent networking reference calculation failed')

report = {
  'audit_type': 'STATIC_ONLY_NO_FLUTTER_RUNTIME',
  'manifest_version': '3.61.0+61',
  'catalog_main': len(sections), 'catalog_children': len(keys),
  'traceability_rows': len(trace), 'json_assets_parsed': json_count,
  'dart_source_and_tests_files': len(all_dart),
  'local_import_references_checked': local_imports,
  'changed_dart_files_delimiter_checked': len(changed),
  'flutter_analyze': 'NOT_RUN_FLUTTER_SDK_MISSING',
  'flutter_test': 'NOT_RUN_FLUTTER_SDK_MISSING',
  'android_and_web_build': 'NOT_RUN_FLUTTER_SDK_MISSING',
  'issues': issues, 'result': 'PASS_STATIC' if not issues else 'FAIL_STATIC'
}
(root/'docs/STATIC_CHECK_V361.json').write_text(
    json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(json.dumps(report, ensure_ascii=False, indent=2))
sys.exit(1 if issues else 0)
