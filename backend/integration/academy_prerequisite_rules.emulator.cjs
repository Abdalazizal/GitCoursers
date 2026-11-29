'use strict';
/** Executes ONLY against a running Firestore emulator; not part of npm test. */
const {test,after}=require('node:test');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const assert=require('node:assert/strict');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
let environment;
after(async()=>{if(environment)await environment.cleanup();});
test('every client role is denied direct prerequisite policy, reports and audit access',async()=>{
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST,'Requires Firestore emulator');
  environment=await initializeTestEnvironment({projectId:'demo-smart-horizons-v655',
    firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
  const paths=[
    'academy_prerequisite_policies/pr_0123456789ABCDEFGHIJKL',
    'academy_prerequisite_audit/one_r1',
    'academy_prerequisite_cohort_scans/scan_1',
    'academy_prerequisite_cohort_audit/scan_1_r1',
    'academy_prerequisite_exemptions/ex_1',
    'academy_prerequisite_exemption_audit/ex_1_r1',
    'academy_prerequisite_recognitions/prc_1',
    'academy_prerequisite_recognition_audit/prc_1_r1',
    'academy_prerequisite_evidence_epochs/global',
    'academy_prerequisite_evidence_epoch_audit/global_r1',
    'academy_prerequisite_unlock_subscriptions/pru_1',
    'academy_prerequisite_unlock_audit/pru_1_r1',
    'academy_prerequisite_graph_layouts/pgl_1',
    'academy_prerequisite_graph_layout_audit/pgl_1_r1',
  ];
  await environment.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore();
    for(const path of paths)await db.doc(`institutions/academy_inst/${path}`).set({test:true});
  });
  for(const role of ['student','teacher','admin']){
    const db=environment.authenticatedContext(`actor_${role}`,{
      role,institutionId:'academy_inst',email_verified:true}).firestore();
    for(const path of paths){const ref=db.doc(`institutions/academy_inst/${path}`);
      await assertFails(ref.get());await assertFails(ref.set({test:false}));
      await assertFails(ref.delete());
    }
  }
});
