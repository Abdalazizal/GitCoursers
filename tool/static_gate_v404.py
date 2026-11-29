#!/usr/bin/env python3
"""Static-only integrity checks for V4.04. Does not run or replace Flutter."""
from pathlib import Path
import json
import re
import sys

root = Path(__file__).resolve().parents[1]
checks = []

def check(title, ok):
    ok = bool(ok)
    checks.append((title, ok))
    print(('PASS' if ok else 'FAIL') + ': ' + title)

def read(name):
    return (root / name).read_text(encoding='utf-8')

check('version 4.4.0+104', 'version: 4.4.0+104' in read('pubspec.yaml'))
requirements = json.loads(read('assets/data/enterprise_requirements.json'))
check('270 requirement identifiers unchanged', len(requirements) == 270 and
    len({r['id'] for r in requirements}) == 270)

original = json.loads(read('assets/data/sections_seed.json'))
extra = json.loads(read('assets/data/enterprise_extension_catalog.json'))
check('32 section roots preserved', len(original['sections']) == 15 and len(extra['sections']) == 17)

local_import_errors = []
for p in (root / 'lib').rglob('*.dart'):
    for imp in re.findall(r'''(?m)^import ['"](\.{1,2}/[^'"]+)['"]''', p.read_text(encoding='utf-8')):
        if not (p.parent / imp).resolve().is_file():
            local_import_errors.append((str(p), imp))
check('relative imports resolve', not local_import_errors)
if local_import_errors: print(local_import_errors[:15])

# Reuse the historical lexical checker from the repository, not a Dart parser.
legacy = read('tools/static_gate_v388.py')
fragment = legacy[legacy.index('def delimiters_ok(source):'):
                  legacy.index('for file in [engine_path,ui_path,test_path]:')]
namespace = {}
exec(fragment, namespace)
changed = [
    'lib/core/calendar/calendar_reminder_rules.dart',
    'lib/core/calendar/calendar_attachments.dart',
    'lib/core/calendar/academic_calendar.dart',
    'lib/core/notifications/local_reminders.dart',
    'lib/features/calendar/academic_calendar_screen.dart',
    'lib/features/calendar/widgets/calendar_reminder_strip.dart',
    'lib/features/notifications/notification_center.dart',
    'test/v404_calendar_reminders_test.dart',
]
for f in changed:
    check('lexical structure ' + f, namespace['delimiters_ok'](read(f)))

calendar = read('lib/core/calendar/academic_calendar.dart')
check('legacy calendar schema version unchanged', "'schemaVersion': 1" in calendar)
check('validation accepts legacy null reminder/attachment fields',
      "CalendarReminderRules.valid(row['reminderMinutes'])" in calendar and
      "CalendarAttachments.valid(row['attachmentIds'])" in calendar)
check('iCalendar event export includes opt-in VALARM',
      'BEGIN:VALARM' in calendar and 'TRIGGER:-PT${minutes}M' in calendar)
check('ICS export copies bytes from authoritative calendar',
      'utf8.encode(AcademicCalendar.toIcs(events))' in read('lib/features/calendar/academic_calendar_screen.dart'))
reminders = read('lib/core/notifications/local_reminders.dart')
check('Android notifications owned by distinct calendar payload',
      "academy:calendar:" in reminders and '55000000' in reminders and '58999999' in reminders)
check('native reminders require explicit consent',
      'initializeAndRequestPermission()' in reminders)
check('old session notification channel untouched',
      "'academy:session:'" in reminders and 'ReminderSchedule.notificationId' in reminders)
ui = read('lib/features/calendar/academic_calendar_screen.dart')
check('calendar reminder selection and persistent preference exist',
      'CalendarReminderRules.choices.entries' in ui and '_androidReminderKey' in ui)
check('offline attachment choices use scrollable searchable list',
      'ListView.builder' in ui and 'CalendarAttachments.maxPerEvent' in ui)
check('source library file IDs linked without duplicate bytes',
      "CalendarAttachments.libraryKey" in ui and "'attachmentIds':" in ui and
      'LocalFilesScreen(store: widget.store' in ui)
check('notification center exposes actual reminder entries',
      "'calendar-reminder:${alarm.identity}'" in read('lib/features/notifications/notification_center.dart'))
check('new unit/widget tests present',
      read('test/v404_calendar_reminders_test.dart').count("  test('") >= 6 and
      'testWidgets(' in read('test/v404_calendar_reminders_test.dart'))

print(f'{sum(ok for _,ok in checks)}/{len(checks)} STATIC checks (NOT Flutter execution)')
sys.exit(0 if all(ok for _, ok in checks) else 1)
