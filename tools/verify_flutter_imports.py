#!/usr/bin/env python3
"""Preflight: catch broken first-party Dart imports before flutter analyze.

Run from the project root: python tools/verify_flutter_imports.py
This is a narrow source-path check, NOT a replacement for Flutter analyzer/tests.
"""
from __future__ import annotations

from pathlib import Path
import re
import sys


URI_RE = re.compile(r"\b(?:import|export|part)\s+(['\"])([^'\"]+)\1")
NAME_RE = re.compile(r"(?m)^name:\s*([A-Za-z_][A-Za-z_0-9]*)\s*$")


def audit(root: Path) -> tuple[int, list[str]]:
    yaml = (root / 'pubspec.yaml').read_text(encoding='utf-8')
    match = NAME_RE.search(yaml)
    if match is None:
        return 0, ['pubspec.yaml: name is missing or invalid']
    package = match.group(1)
    scanned = 0
    errors: list[str] = []
    for folder in ('lib', 'test', 'integration_test'):
        source = root / folder
        if not source.exists():
            continue
        for file in sorted(source.rglob('*.dart')):
            scanned += 1
            contents = file.read_text(encoding='utf-8')
            for declaration in URI_RE.finditer(contents):
                uri = declaration.group(2)
                if uri.startswith('dart:'):
                    continue
                if uri.startswith('package:'):
                    package_path = uri[len('package:'):]
                    imported_pkg, _, path = package_path.partition('/')
                    if imported_pkg != package:
                        if imported_pkg.startswith('smart_horizons'):
                            errors.append(f'{file.relative_to(root)}: wrong self-package import: {uri}')
                        continue  # External dependencies have their own package resolution.
                    if not path or not (root / 'lib' / path).is_file():
                        errors.append(f'{file.relative_to(root)}: missing local package target: {uri}')
                    continue
                # Dart conditional exports use more than one URI; this checks the first.
                if '://' not in uri and uri.endswith('.dart'):
                    target = (file.parent / uri).resolve()
                    if not target.is_relative_to(root.resolve()) or not target.is_file():
                        errors.append(f'{file.relative_to(root)}: missing relative target: {uri}')
    return scanned, errors


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    scanned, errors = audit(root)
    print(f'Flutter local-import preflight: {scanned} Dart files checked')
    if errors:
        for error in errors:
            print(f'ERROR: {error}', file=sys.stderr)
        return 1
    print('PASS: first-party package paths and relative imports resolved')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
