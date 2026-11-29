'use strict';
/** Security rules test. Must be run against real Firebase Emulator. */
const {test,after}=require('node:test');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
let environment;
after(async()=>{if(environment)await environment.cleanup();});
test('V6.57 all clients are denied import-job and immutable-receipt access',async()=>{
  if(!process.env.FIRESTORE_EMULATOR_HOST)throw Error('Requires Firestore Emulator');
  environment=await initializeTestEnvironment({projectId:'demo-shca-v657',
    firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
  const paths=['academy_curriculum_import_batches/batch_1',
    'academy_curriculum_import_receipts/batch_1_r1',
    'academy_curriculum_import_jobs/job_1',
    'academy_curriculum_import_job_pages/job_1_p0',
    'academy_curriculum_import_job_receipts/job_1_r1',
    'academy_curriculum_import_job_errors/job_1_e1',
    'academy_curriculum_import_job_claims/job_1_cl_1'];
  await environment.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore();
    for(const path of paths)await db.doc(`institutions/school_1/${path}`).set({sample:1});
  });
  for(const role of ['student','teacher','admin']){
    const db=environment.authenticatedContext('actor_'+role,{
      role,institutionId:'school_1',email_verified:true}).firestore();
    for(const path of paths){
      const ref=db.doc(`institutions/school_1/${path}`);
      await assertFails(ref.get());
      await assertFails(ref.set({sample:2}));
      await assertFails(ref.delete());
    }
  }
});
