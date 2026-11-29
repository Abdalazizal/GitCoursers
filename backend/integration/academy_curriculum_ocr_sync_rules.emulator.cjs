'use strict';
const {test,after}=require('node:test');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
let environment;
after(async()=>{if(environment)await environment.cleanup();});
test('V6.59 only Admin SDK can read/write private sync snapshots and OCR quotas',async()=>{
  if(!process.env.FIRESTORE_EMULATOR_HOST)throw Error('Requires Firestore Emulator');
  environment=await initializeTestEnvironment({projectId:'demo-shca-v659',
    firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
  const paths=[
    'academy_curriculum_workspaces/actor_admin',
    'academy_curriculum_workspace_backups/actor_admin_r1',
    'academy_curriculum_ocr_quota/actor_admin_2026-11-22',
  ];
  await environment.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore();for(const p of paths)
      await db.doc(`institutions/school_1/${p}`).set({value:1});
  });
  for(const role of ['student','teacher','admin']){
    const db=environment.authenticatedContext('actor_'+role,{
      role,institutionId:'school_1',email_verified:true}).firestore();
    for(const p of paths){
      const ref=db.doc(`institutions/school_1/${p}`);
      await assertFails(ref.get());await assertFails(ref.set({value:2}));await assertFails(ref.delete());
    }
  }
});
