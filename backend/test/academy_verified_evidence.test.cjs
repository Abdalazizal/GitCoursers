'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {parseImport} = require('../functions/verified_records.cjs');
const {buildVerifiedAcademyReport, assertAnalyticsActor,assertEvidenceProvenance,
  evidenceId} =
  require('../functions/academy_verified_evidence.cjs');

const base = {schemaVersion:1, institutionId:'school_01',uid:'student_01',
  collection:'verified_academy_evidence'};
const assessment = {kind:'assessment',disciplineId:'spec_1',sourceSystem:'school_sis',
  sourceRecordId:'grade_42',percent:88,result:'passed'};
const achievement = {kind:'achievement',disciplineId:'spec_1',sourceSystem:'school_sis',
  sourceRecordId:'completion_42',status:'completed',completedAt:'2026-10-21T11:20:00Z'};
const input = records => JSON.stringify({...base,records});
const catalog = [
  {recordId:'field_1',type:'field',status:'published',title:'العلوم'},
  {recordId:'spec_1',type:'discipline',status:'published',parentId:'field_1',title:'الفيزياء'},
];
test('official evidence gets stable identity and validates official assessment and achievement',()=>{
  const batch = parseImport(input([assessment,achievement]));
  assert.equal(batch.documents.length,2);
  assert.match(batch.documents[0].id,/^e_[a-f0-9]{40}$/);
  assert.equal(batch.documents[0].fields.percent,88);
  assert.equal(parseImport(input([achievement,assessment])).sha256,batch.sha256);
  assert.equal(parseImport(input([assessment])).documents[0].id,batch.documents[0].id);
});
for(const [name,row] of [
  ['client-assigned record id',{...assessment,id:'handcrafted'}],
  ['unsupported event type',{...assessment,kind:'progress'}],
  ['score outside 0..100',{...assessment,percent:101}],
  ['unverified score',{...assessment,result:'pending'}],
  ['achievement missing completion',{...achievement,status:'started'}],
  ['impossible completion date',{...achievement,completedAt:'2026-02-31T11:20:00Z'}],
  ['invalid source',{...assessment,sourceSystem:'../../other'}],
  ['unknown value',{...assessment,verifiedByStudent:true}],
]) test(`reject ${name}`,()=>assert.throws(()=>parseImport(input([row]))));
test('duplicate official source IDs are rejected',()=>{
  assert.throws(()=>parseImport(input([assessment,assessment])));
});
test('only verified institution admins may receive aggregate evidence',()=>{
  assert.equal(assertAnalyticsActor({uid:'admin',token:{email_verified:true,
    institutionId:'school_01',role:'admin'}},'school_01'),'admin');
  for(const auth of [null,{uid:'admin',token:{email_verified:false,
    institutionId:'school_01',role:'admin'}},{uid:'teacher',token:{email_verified:true,
    institutionId:'school_01',role:'teacher'}},{uid:'admin',token:{email_verified:true,
    institutionId:'other',role:'admin'}}]) {
    assert.throws(()=>assertAnalyticsActor(auth,'school_01'));
  }
});
test('no verified evidence is unavailable, never a fabricated zero',()=>{
  const report=buildVerifiedAcademyReport({institutionId:'school_01',catalog,evidence:[]});
  assert.equal(report.status,'unavailable');
  assert.equal(report.schemaVersion,2);
  assert.equal(report.source,'institutional_approved_evidence');
  assert.equal(report.fields[0].metrics,null);
});
test('published track profiles cannot be mistaken for official student evidence',()=>{
  const tracks=[...catalog,{recordId:'track_1',type:'track',status:'published',
    parentId:'spec_1',title:'شبكات',plannedHours:40,learningOutcomes:['تركيب شبكة']},
    {recordId:'dept_1',type:'department',status:'published',parentId:'field_1',title:'قسم الحاسوب'}];
  const report=buildVerifiedAcademyReport({institutionId:'school_01',catalog:tracks,evidence:[]});
  assert.equal(report.fields.length,1);
  assert.equal(report.specializations.length,1);
  assert.equal(report.fields[0].metrics,null);
  assert.equal(Object.hasOwn(report,'tracks'),false);
  const evidence=Array.from({length:5},(_,i)=>({studentUid:`s_${i}`,
    institutionId:'school_01',fieldId:'field_1',...assessment,
    sourceRecordId:`grade_track_test_${i}`}));
  const proven=buildVerifiedAcademyReport({institutionId:'school_01',catalog:tracks,evidence});
  assert.equal(proven.specializations[0].metrics.students,5);
  assert.equal(Object.hasOwn(proven,'tracks'),false);
});
test('institution rollups count verified assessment and independent achievement, no local values',()=>{
  const evidence=[];
  for(let n=0;n<6;n++){
    const studentUid=`student_${n}`;
    evidence.push({studentUid,institutionId:'school_01',fieldId:'field_1',
      ...assessment,sourceRecordId:`g_${n}`});
    if(n<5) evidence.push({studentUid,institutionId:'school_01',...achievement,
      fieldId:'field_1',sourceRecordId:`c_${n}`});
  }
  const report=buildVerifiedAcademyReport({institutionId:'school_01',catalog,evidence});
  assert.equal(report.status,'available');
  assert.deepEqual(report.specializations[0].metrics,{
    students:6, assessments:6, passedAssessments:6, achievements:5,averageScore:88});
  assert.deepEqual(report.fields[0].metrics,report.specializations[0].metrics);
  assert.ok(!JSON.stringify(report).includes('student_1'));
});
test('small student samples are suppressed and mismapped evidence fails closed',()=>{
  const few=[{studentUid:'student_1',institutionId:'school_01',fieldId:'field_1',...assessment}];
  const report=buildVerifiedAcademyReport({institutionId:'school_01',catalog,evidence:few});
  assert.equal(report.specializations[0].status,'suppressed');
  assert.equal(report.specializations[0].metrics,null);
  assert.throws(()=>buildVerifiedAcademyReport({institutionId:'school_01',catalog,
    evidence:[{...few[0],disciplineId:'unknown'}]}),/unmapped/);
  assert.throws(()=>buildVerifiedAcademyReport({institutionId:'school_01',catalog,
    evidence:[{...few[0],institutionId:'other'}]}),/institution/);
});
test('official index must have a matching import receipt and canonical identity',()=>{
  const receiptId='imp_'+'f'.repeat(64);
  const row={studentUid:'student_01',institutionId:'school_01',fieldId:'field_1',
    ...assessment,auditReceiptId:receiptId};
  const docId=`student_01_${evidenceId({institutionId:'school_01',uid:'student_01',record:assessment})}`;
  const receipt={sha256:'f'.repeat(64),status:'committed',
    institutionId:'school_01',uid:'student_01',
    collection:'verified_academy_evidence',recordCount:2,changeTicket:'SHCA-SIGNED-001122'};
  assert.equal(assertEvidenceProvenance({institutionId:'school_01',documentId:docId,row,receipt}),true);
  assert.throws(()=>assertEvidenceProvenance({institutionId:'school_01',documentId:'arbitrary',row,receipt}),/identity/);
  assert.throws(()=>assertEvidenceProvenance({institutionId:'school_01',documentId:docId,row,
    receipt:{...receipt,uid:'student_02'}}),/receipt/);
  assert.throws(()=>assertEvidenceProvenance({institutionId:'school_01',documentId:docId,
    row:{...row,auditReceiptId:null},receipt}),/receipt/);
});
