#!/usr/bin/env python3
"""Evidence-based release gate. Runs checks available in the current host.
Never marks production approved without Flutter, emulator, builds and device QA.
This is not a substitute for the CI workflow and a responsible Firebase owner.
"""
import datetime
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'verification_logs'/'v576_release_gate.json'
OUT.parent.mkdir(parents=True,exist_ok=True)
checks=[]
def record(name,status,details):
    checks.append({'name':name,'status':status,'details':details})

def run(name,args,cwd=ROOT,timeout=180):
    try:
        proc=subprocess.run(args,cwd=cwd,capture_output=True,text=True,timeout=timeout)
        msg=(proc.stdout+'\n'+proc.stderr).strip()
        record(name,'PASS' if proc.returncode==0 else 'FAIL',
               {'exit_code':proc.returncode,'last_lines':msg.splitlines()[-18:]})
    except FileNotFoundError:
        record(name,'BLOCKED',f'Command missing: {args[0]}')
    except subprocess.TimeoutExpired:
        record(name,'FAIL','Timed out')

required=['backend/functions/verified_records.cjs','backend/scripts/import-verified-records.cjs',
 'backend/functions/media_integrity.cjs','backend/functions/role_policy.cjs',
 'test/v576_enterprise_hardening_test.dart','lib/core/home/studio_component_canvas.dart',
 'lib/core/home/studio_requirement_audit.dart','firestore.rules','storage.rules']
missing=[f for f in required if not (ROOT/f).is_file()]
record('required-source-files','PASS' if not missing else 'FAIL',{'missing':missing})
pubspec=(ROOT/'pubspec.yaml').read_text()
record('version-contract','PASS' if 'version: 5.76.0+176' in pubspec else 'FAIL',
       'Version must be 5.76.0+176')
run('node-tests',['node','--test',*sorted(str(p) for p in (ROOT/'backend'/'test').glob('*.test.cjs'))])
run('node-syntax',['npm','run','check'],ROOT/'backend')
if shutil.which('flutter'):
    run('flutter-pub-get',['flutter','pub','get'],timeout=240)
    run('flutter-analyze',['flutter','analyze'],timeout=240)
    run('flutter-tests',['flutter','test'],timeout=300)
    run('flutter-web-build',['flutter','build','web','--release'],timeout=420)
    run('flutter-android-build',['flutter','build','apk','--debug'],timeout=420)
else:
    for stage in ['flutter-pub-get','flutter-analyze','flutter-tests',
                  'flutter-web-build','flutter-android-build']:
        record(stage,'BLOCKED','Flutter SDK is not installed on this host')
if (ROOT/'backend'/'node_modules'/'firebase-tools').exists() and shutil.which('java'):
    # Emulator tests use only demo-shca-rules, never a production project.
    run('firestore-emulator',['npm','run','test:rules'],ROOT/'backend',timeout=240)
else:
    record('firestore-emulator','BLOCKED','Firebase CLI dependencies or Java are missing')
record('real-device-qa','BLOCKED','Physical Android/browser results must be attached by an operator')
record('firebase-deployment','BLOCKED','No production credentials, real institution data or deployment approval available in this host')
approved=all(c['status']=='PASS' for c in checks)
summary={'schema':'shca-evidence-release-v1',
  'version':'V5.76','generatedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),
  'checks':checks,'productionApproved':approved,
  'summary':{state:sum(c['status']==state for c in checks) for state in ['PASS','FAIL','BLOCKED']}}
OUT.write_text(json.dumps(summary,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({'report':str(OUT), 'summary':summary['summary'],
                  'productionApproved':approved},ensure_ascii=False))
sys.exit(0 if approved else 2)
