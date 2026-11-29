'use strict';
/** V6.44 source integration contract: two independent development lines must
 * coexist. It is NOT an emulator or Flutter compilation test. */
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const root=path.join(__dirname,'../..');
const read=p=>fs.readFileSync(path.join(root,p),'utf8');

test('both independent function tracks are registered exactly once',()=>{
  const source=read('backend/functions/index.cjs');
  for(const mod of ['academy_week_control','academy_daily_schedule',
    'academy_calendar_connect','academy_calendar_push','academy_attendance_insights',
    'academy_lesson_studio']){
    const needle=`require('./${mod}.cjs')`;
    assert.equal(source.split(needle).length-1,1,`${mod} missing/duplicate`);
  }
});
test('both the visual timetable and lesson studio remain reachable',()=>{
  const course=read('lib/features/academy/academy_course_directory_screen.dart');
  assert.match(course,/AcademyLessonStudioScreen\(/);
  assert.match(course,/AcademyWeekControlScreen\(/);
  const timetable=read('lib/features/academy/academy_daily_schedule_screen.dart');
  for(const capability of ['AcademyTimetableGrid','AcademyCalendarConnectScreen',
    '_saveFormat(\'xlsx\')','_openOfficialAttendance','_preflight']){
    assert.ok(timetable.includes(capability),`missing ${capability}`);
  }
  assert.equal(timetable.split('AcademyCalendarConnectScreen(').length-1,1,
    'no duplicate calendar connection entry');
});
test('XLSX is implemented on the approved plan, along with calendar sync',()=>{
  const t=read('backend/functions/academy_daily_schedule_transaction.cjs');
  assert.match(t,/Xlsx\.workbook\(row\.plan,/);
  assert.match(t,/Resources\.reconcile\(/);
  assert.match(t,/Official\.check\(/);
  assert.match(t,/publishedLessonCheck\(/);
  const calendar=read('backend/functions/academy_calendar_connect.cjs');
  assert.match(calendar,/academyCalendarOAuthCallback/);
  assert.match(calendar,/academyCalendarBackgroundReconcile/);
  const push=read('backend/functions/academy_calendar_push.cjs');
  assert.match(push,/academyCalendarMaterializeReminders/);
  assert.match(push,/academyCalendarDeliverReminders/);
});
test('lesson access, revision history, reporting and import coexist',()=>{
  const s=read('backend/functions/academy_lesson_studio.cjs');
  for(const capability of ['portfolioScan','bulkImport','gatePropose',
    'versions','versionDetail','restoreVersion'])assert.ok(s.includes(`'${capability}'`));
  const code=read('backend/functions/academy_lesson_access_logic.cjs');
  assert.match(code,/lesson_not_available/);
});
test('private integration collections remain denied by Firestore rules',()=>{
  const rules=read('firestore.rules');
  const groups=['academy_schedule_resource_days','academy_daily_schedule_requests',
    'academy_calendar_connections','academy_calendar_managed_events',
    'academy_calendar_change_reviews','academy_calendar_push_devices',
    'academy_lesson_versions','academy_lesson_gate_requests'];
  for(const group of groups){
    const pattern=new RegExp(`match [^\\n]*\\/${group}\\/[^\\n]*\\{[^}]*allow read, write: if false`, 's');
    assert.match(rules,pattern,`Direct access control missing for ${group}`);
  }
});
test('all merged Firestore index JSON entries remain parseable',()=>{
  const file=JSON.parse(read('firestore.indexes.json'));
  assert.ok(file.indexes.length>5);
  assert.ok(file.fieldOverrides);
});
test('Flutter project version and all merged required libraries are retained',()=>{
  const yaml=read('pubspec.yaml');
  const match=yaml.match(/^version: (\d+)\.(\d+)\.(\d+)\+(\d+)$/m);
  assert.ok(match,'Flutter version must be semver+build');
  assert.equal(Number(match[1]),6);
  assert.ok(Number(match[2])>=44,'unified integration must not regress before V6.44');
  for(const packageName of ['firebase_messaging','cloud_functions','cryptography',
    'printing','file_picker','firebase_storage'])assert.match(yaml,
      new RegExp(`^  ${packageName}:`,'m'));
});
