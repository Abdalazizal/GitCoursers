#!/usr/bin/env python3
"""Generate a conservative, evidence-based delivery register for Smart Horizons V3.82.

This audit records specification coverage and the presence of listed source paths.
It deliberately does not infer runtime behavior, server authorization, or acceptance
from filenames, screen presence, or static checks.
"""
from __future__ import annotations
import csv
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / 'docs' / 'ENTERPRISE_MASTER_2026_11_15'
OUT = ROOT / 'docs' / 'DELIVERY_AUDIT_V382'
MATRIX = DOCS / 'MATRIX_270_FULL.csv'
BATCH_ACCEPT = DOCS / 'BATCH01_30_ACCEPTANCE.csv'


def read_csv(path: Path):
    with path.open('r', encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))


def write_csv(path: Path, rows, fields):
    with path.open('w', encoding='utf-8-sig', newline='') as f:
        w = csv.DictWriter(f, fieldnames=fields, extrasaction='ignore')
        w.writeheader()
        w.writerows(rows)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    modules = read_csv(MATRIX)
    batch1 = {r['module_id']: r for r in read_csv(BATCH_ACCEPT)}
    ids = [r['id'] for r in modules]
    if len(modules) != 270 or len(set(ids)) != 270:
        raise SystemExit(f'Expected 270 unique module IDs, got {len(modules)} rows / {len(set(ids))} unique')

    acceptance_rows = []
    trace_rows = []
    for m in modules:
        paths = [p.strip() for p in (m.get('evidence_paths') or '').split(';') if p.strip()]
        existing = [p for p in paths if (ROOT / p).is_file()]
        absent = [p for p in paths if not (ROOT / p).is_file()]
        b1 = batch1.get(m['id'])
        if b1:
            state = 'PARTIAL'
            blocker = 'الدفعة الأولى غير معتمدة: اختبارات Flutter غير منفذة، التفويض الخادمي غير مثبت، وأدلة التكامل/التشغيل غير مكتملة.'
            test_state = 'NOT_RUN'
            auth_state = 'NOT_VERIFIED'
        else:
            state = 'PARTIAL'
            blocker = 'لا يوجد سجل قبول تفصيلي أو مسارات دليل تنفيذ محددة لهذا النظام في مصفوفة V3.82؛ يلزم فحص الشيفرة وتنفيذ المتطلبات قبل تحديد الحالة الوظيفية.'
            test_state = 'NOT_ASSESSED'
            auth_state = 'NOT_VERIFIED'
        acceptance_rows.append({
            'batch': m.get('batch',''), 'position': m.get('position',''),
            'requirement_id': m['id'], 'section_id': m.get('section_id',''),
            'section': m.get('section',''), 'module': m.get('title',''),
            'status': state, 'accepted': 'NO',
            'listed_evidence_paths': ';'.join(paths),
            'existing_listed_paths': ';'.join(existing),
            'missing_listed_paths': ';'.join(absent),
            'code_presence_evidence': 'PATH_EXISTS_ONLY_NOT_FUNCTIONAL_PROOF' if existing else 'NO_PATH_EVIDENCE_IN_MATRIX',
            'test_status': test_state, 'server_authorization': auth_state,
            'blocker': blocker,
        })
        criteria = [
            ('PURPOSE_AND_WORKFLOW', 'purpose', 'workflow'),
            ('OPERATIONS_AND_BUSINESS_RULES', 'operations', 'lifecycle'),
            ('DATA_MODEL_AND_VALIDATION', 'data', 'controls'),
            ('SEARCH_AND_REPORTING', 'search', 'metrics'),
            ('INTEGRATION_AND_EVENTS', 'integration', 'access'),
            ('USER_INTERFACE_AND_ACCESSIBILITY', 'evidence_paths', 'acceptance'),
            ('SERVER_AUTHORIZATION_AND_TENANT_ISOLATION', 'access', 'acceptance'),
            ('AUTOMATED_AND_INTEGRATION_TESTS', 'acceptance', 'evidence_paths'),
            ('OFFLINE_SYNC_CONFLICT_RECOVERY', 'workflow', 'integration'),
        ]
        for key, a, b in criteria:
            trace_rows.append({
                'requirement_id': m['id'], 'batch': m.get('batch',''),
                'section': m.get('section',''), 'module': m.get('title',''),
                'criterion': key,
                'specification_reference': ' | '.join(x for x in [m.get(a,''), m.get(b,'')] if x),
                'implementation_status': 'NOT_VERIFIED',
                'test_evidence': 'NOT_RUN' if b1 else 'NOT_ASSESSED',
                'authorization_evidence': 'NOT_VERIFIED',
                'acceptance_evidence': 'NONE_RECORDED',
                'notes': 'وجود وصف أو مسار ملف لا يثبت تنفيذ الشرط أو اجتيازه.'
            })

    write_csv(OUT / 'MODULE_ACCEPTANCE_270.csv', acceptance_rows, list(acceptance_rows[0]))
    write_csv(OUT / 'REQUIREMENT_TRACEABILITY.csv', trace_rows, list(trace_rows[0]))

    # Hash all app source and test files so future work can identify regressions.
    hash_rows = []
    for folder in ('lib', 'test', 'android', 'web', 'assets'):
        base = ROOT / folder
        if not base.exists():
            continue
        for p in sorted(x for x in base.rglob('*') if x.is_file()):
            rel = p.relative_to(ROOT).as_posix()
            digest = hashlib.sha256(p.read_bytes()).hexdigest()
            hash_rows.append({'path': rel, 'sha256': digest, 'bytes': p.stat().st_size})
    write_csv(OUT / 'SOURCE_BASELINE_SHA256.csv', hash_rows, ['path','sha256','bytes'])

    report = {
        'project': 'Smart Horizons Comprehensive Academy',
        'version': '3.82.0+82',
        'modules': len(modules), 'unique_module_ids': len(set(ids)),
        'batch1_detailed_acceptance_records': len(batch1),
        'module_status_counts': {'PARTIAL': len(acceptance_rows)},
        'accepted_modules': sum(r['accepted'] == 'YES' for r in acceptance_rows),
        'traceability_rows': len(trace_rows),
        'source_files_hashed': len(hash_rows),
        'lib_dart_files': len(list((ROOT/'lib').rglob('*.dart'))),
        'test_dart_files': len(list((ROOT/'test').rglob('*.dart'))),
        'limitations': [
            'No Flutter or Dart SDK was available in the execution environment.',
            'No network/DNS access was available to install SDK dependencies.',
            'Flutter analyze, Flutter tests, Android/Web runtime, and APK build were not run.',
            'No trusted institutional backend configuration or production authorization evidence was supplied.',
            'Static source-path presence is not functional acceptance.'
        ]
    }
    (OUT / 'AUDIT_SUMMARY.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(report, ensure_ascii=False, indent=2))

if __name__ == '__main__':
    main()
