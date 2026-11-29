#!/usr/bin/env python3
"""Focused source-level checks for the Home/StudyPlan continuation slice.
Not a substitute for dart analyze, flutter test, or device execution."""
from pathlib import Path
import sys
ROOT = Path(__file__).resolve().parents[1]
checks = []
def check(name, condition):
    checks.append((name, bool(condition)))

def read(path):
    return (ROOT / path).read_text(encoding='utf-8')

plan = read('lib/core/learning/study_plan.dart')
test = read('test/study_plan_test.dart')
coordinator = read('lib/core/home/home_plan_coordinator.dart')
store = read('lib/core/storage/local_store.dart')
sync = read('lib/core/learning/plan_session_sync.dart')
home_screen = read('lib/features/home/home_module_screen.dart')
check('strict canonical date parser exists', 'static DateTime? parseDateOnly(Object? raw)' in plan)
check('plan validation delegates to strict parser', 'if (parseDateOnly(date) == null)' in plan)
check('overflow day and month-zero tests exist', "'2026-02-31'" in test and "'2026-00-10'" in test)
check('leap-day valid and invalid tests exist', "'2024-02-29'" in test and "'2025-02-29'" in test)
check('plan-calendar sync validates both plans', 'StudyPlan.validate(previous)' in sync and 'StudyPlan.validate(updated)' in sync)
check('coordinator performs a guarded batch write', 'writeRecordsBatch' in coordinator and 'expectedRaw:' in coordinator)
check('LocalStore compare-and-set checks raw versions', "_box.get(entry.key) != entry.value" in store)
check('LocalStore rolls back partial batch writes', 'rollback incomplete' in store and 'written.reversed' in store)
check('Home revision events are retained during saves', 'refreshPending = true' in home_screen and 'void _finishSaving()' in home_screen)
check('pending Home refresh runs after save completion', 'if (mounted && !saving) setState(_load);' in home_screen and 'finally { _finishSaving(); }' in home_screen)

for name, ok in checks:
    print(('PASS' if ok else 'FAIL') + ': ' + name)
print(f'{sum(ok for _, ok in checks)}/{len(checks)} focused source checks')
sys.exit(0 if all(ok for _, ok in checks) else 1)
