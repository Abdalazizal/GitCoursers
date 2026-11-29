'use strict';
/** Static source wiring checks complement (do not replace) Firebase Emulator QA. */
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const root=path.join(__dirname,'../..');
const get=p=>fs.readFileSync(path.join(root,p),'utf8');
test('cohort rate and audit collections are server-only and roster query has its composite index',()=>{
  const rules=get('firestore.rules');
  for(const collection of ['academy_unit_cohort_rate_scans','academy_unit_cohort_rate_audit']){
    assert.match(rules,new RegExp(`match /institutions/\\{institutionId\\}/${collection}/\\{[^}]+\\} \\{\\s*allow read, write: if false;`));
  }
  const indexes=JSON.parse(get('firestore.indexes.json')).indexes;
  assert.ok(indexes.some(index=>index.collectionGroup==='academy_department_memberships'&&
    index.queryScope==='COLLECTION'&&
    index.fields.map(f=>f.fieldPath).join(',')==='cohortId,active,__name__'));
});
test('server callable, admin UI, cohort/learner/content epoch hooks are wired',()=>{
  assert.match(get('backend/functions/academy_unit_availability.cjs'),/case 'unitCohortRate'/);
  assert.match(get('backend/functions/academy_department_enterprise_transaction.cjs'),/enrollmentReportEpoch\+1/);
  assert.match(get('backend/functions/academy_program_admissions_transaction.cjs'),/admissionReportEpoch\+1/);
  assert.match(get('backend/functions/academy_lesson_completion_transaction.cjs'),/UnitRate\.cohortEpochId/);
  assert.match(get('backend/functions/academy_unit_batch_proof_transaction.cjs'),/B\.writeEpoch\(tx,root,courseId,rateEpochKey,rateEpoch\)/);
  assert.match(get('lib/features/academy/academy_unit_cohort_rate_screen.dart'),/unitCohortRate/);
  assert.match(get('backend/functions/academy_unit_cohort_rate_transaction.cjs'),/R\.LESSON_PAGE/);
  assert.match(get('lib/features/academy/academy_unit_report_screen.dart'),/AcademyUnitCohortRateScreen/);
});
