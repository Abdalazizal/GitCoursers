'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const base=path.join(__dirname,'../..');
const source=p=>fs.readFileSync(path.join(base,p),'utf8');
test('all three institutional cohort scanning collections are callable-only',()=>{
  const rules=source('firestore.rules');
  for(const name of ['academy_competency_cohort_scans','academy_competency_cohort_scan_audit',
    'academy_competency_evidence_epochs'])
    assert.match(rules,new RegExp(`match /institutions/\\{institutionId\\}/${name}/\\{[^}]+\\} \\{\\s*allow read, write: if false;`));
});
test('composite indexes cover active cohort memberships and scoped cohort directory',()=>{
  const indexes=JSON.parse(source('firestore.indexes.json')).indexes;
  for(const [name,fields]of [['academy_department_memberships','cohortId,active,__name__'],
    ['academy_department_records','departmentId,type,__name__']])
    assert.ok(indexes.some(x=>x.collectionGroup===name&&x.queryScope==='COLLECTION'&&
      x.fields.map(f=>f.fieldPath).join(',')===fields),name);
});
test('real attempt transaction bumps the exact cohort evidence epoch atomically',()=>{
  const text=source('backend/functions/academy_practice_quizzes_transaction.cjs');
  assert.match(text,/bumpEvidenceEpoch\([\s\S]+?anc\.course\.recordId,input\.cohortId/);
  assert.match(source('backend/functions/academy_competency_cohort_transaction.cjs'),
    /old\.quizEvidenceEpoch===quizEvidenceEpoch/);
});
test('server route and admin/member Flutter clients are connected to real callable actions',()=>{
  assert.match(source('backend/functions/academy_competencies.cjs'),/action\.startsWith\('cohort'\)\?Cohort\.run/);
  assert.match(source('lib/features/academy/academy_competencies_screen.dart'),
    /AcademyCompetencyCohortRateScreen/);
  assert.match(source('lib/features/academy/academy_competency_assessment_screen.dart'),
    /chooseAuthorized\(\{required bool students\}\)/);
  assert.match(source('lib/features/academy/academy_competency_cohort_rate_screen.dart'),
    /cohortRateStart/);
});
test('no incomplete formative mastery percentage can leak to clients',()=>{
  const text=source('backend/functions/academy_competency_cohort_logic.cjs');
  assert.match(text,/const complete=row\.status==='completed'&&current/);
  assert.match(text,/const visible=complete&&row\.eligible>=5/);
  assert.match(text,/officialGrades:false/);
});
