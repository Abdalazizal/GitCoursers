#!/usr/bin/env python3
"""V5.78 evidence-only release gate.
Local PASS never implies production approval if cloud, Flutter, devices or
institution identity have not been independently verified. No secrets printed.
"""
import datetime as dt
import json
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT/'verification_logs'/'v578_release_gate.json'
OUT.parent.mkdir(parents=True, exist_ok=True)
checks = []

def record(key,status,detail):
    checks.append({'check':key,'status':status,'detail':detail})

def run(key,command,cwd=ROOT,timeout=180):
    try:
        p = subprocess.run(command,cwd=cwd,text=True,capture_output=True,
                           timeout=timeout)
        output=(p.stdout+'\n'+p.stderr).strip().splitlines()
        # Logs are bounded and never include environmental secrets.
        record(key,'PASS' if p.returncode==0 else 'FAIL',
               {'exitCode':p.returncode,'tail':output[-12:]})
    except FileNotFoundError:
        record(key,'BLOCKED',f'Missing command: {command[0]}')
    except subprocess.TimeoutExpired:
        record(key,'FAIL','Command timed out')

required = [
    'lib/core/home/studio_design_sync.dart',
    'lib/core/cloud/studio_encrypted_design_backup.dart',
    'lib/features/home/home_layout_editor_screen.dart',
    'test/v577_design_sync_test.dart',
    'backend/functions/official_import_transaction.cjs',
    'backend/functions/role_change_journal.cjs',
    'backend/functions/metrics_health.cjs',
    'backend/test/official_import_transaction.test.cjs',
    'backend/test/role_change_journal.test.cjs',
    'backend/test/metrics_health.test.cjs',
    'backend/emulator-tests/storage_rules.test.cjs',
    '.github/workflows/studio_v578_quality.yml',
    'firestore.rules','storage.rules',
]
missing=[x for x in required if not (ROOT/x).is_file()]
record('source-manifest','PASS' if not missing else 'FAIL',{'missing':missing})
pubspec=(ROOT/'pubspec.yaml').read_text(encoding='utf8')
record('source-version','PASS' if 'version: 5.78.0+178' in pubspec else 'FAIL',
       'Expected V5.78.0+177')
run('node-unit-tests',['npm','test'],ROOT/'backend')
run('node-syntax',['npm','run','check'],ROOT/'backend')
try:
    import yaml
    workflow=yaml.safe_load((ROOT/'.github/workflows/studio_v578_quality.yml').read_text())
    jobs=workflow.get('jobs',{})
    record('ci-workflow-shape','PASS' if {'backend','flutter'}<=jobs.keys() else 'FAIL',
           {'jobs':sorted(jobs)})
except Exception as exc:
    record('ci-workflow-shape','FAIL',f'Invalid CI YAML: {exc.__class__.__name__}')
if shutil.which('flutter'):
    for key,command,timeout in [
        ('flutter-pub-get',['flutter','pub','get'],300),
        ('flutter-analyze',['flutter','analyze'],300),
        ('flutter-tests',['flutter','test'],360),
        ('flutter-web-build',['flutter','build','web','--release'],600),
        ('flutter-android-build',['flutter','build','apk','--debug'],600),
    ]: run(key,command,timeout=timeout)
else:
    for key in ('flutter-pub-get','flutter-analyze','flutter-tests',
                'flutter-web-build','flutter-android-build'):
        record(key,'BLOCKED','Flutter/Dart SDK unavailable on this host')
if (ROOT/'backend/node_modules/firebase-tools').exists() and shutil.which('java'):
    run('firebase-emulator',['npm','run','test:rules'],ROOT/'backend',360)
else:
    record('firebase-emulator','BLOCKED','Firebase CLI test dependencies not installed')
for key,reason in (
    ('firebase-production-deployment','No authorized production Firebase project/deploy evidence'),
    ('verified-school-data','No real approved school dataset attached to deployment'),
    ('android-chrome-devices','No real-device run evidence or test logs'),
    ('privacy-and-security-signoff','No external role/retention/security acceptance signoff'),
): record(key,'BLOCKED',reason)
summary={x:sum(c['status']==x for c in checks) for x in ('PASS','FAIL','BLOCKED')}
result={'format':'shca-verified-release-v2','version':'V5.78',
        'generatedAt':dt.datetime.now(dt.timezone.utc).isoformat(),
        'checks':checks,'summary':summary,
        'productionApproved':summary['FAIL']==0 and summary['BLOCKED']==0}
OUT.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
print(json.dumps({'report':str(OUT),'summary':summary,
                  'productionApproved':result['productionApproved']},ensure_ascii=False))
raise SystemExit(0 if result['productionApproved'] else 2)
