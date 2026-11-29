'use strict';
// MUST be run under Firestore Emulator; do not call this test without emulator.
const {test,after}=require('node:test');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
const {doc,getDoc,setDoc,deleteDoc}=require('firebase/firestore');
let env;after(async()=>{if(env)await env.cleanup();});
test('V6.64 discussion, moderation, live schedules and AI quotas require the callable',async()=>{
  if(!process.env.FIRESTORE_EMULATOR_HOST)throw Error('Requires Firestore Emulator');
  env=await initializeTestEnvironment({projectId:'demo-shca-hall-v664',
    firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
  const paths=[
    'academy_learning_hall_discussions/thread1',
    'academy_learning_hall_discussions/thread1/items/post1',
    'academy_learning_hall_discussion_audit/post_r1',
    'academy_learning_hall_discussion_quotas/day1',
    'academy_learning_hall_discussion_reports/report1',
    'academy_learning_hall_discussion_report_audit/report_r1',
    'academy_learning_hall_live_sessions/session1',
    'academy_learning_hall_live_session_audit/session_r1',
    'academy_learning_hall_ai_quotas/day1',
  ];
  for(const path of paths){
    await env.withSecurityRulesDisabled(async ctx=>{
      await setDoc(doc(ctx.firestore(),`institutions/school123/${path}`),{safe:true});
    });
    for(const role of ['student','teacher','admin']){
      const ctx=env.authenticatedContext(`test_${role}`,
        {institutionId:'school123',email_verified:true,role});
      const ref=doc(ctx.firestore(),`institutions/school123/${path}`);
      await assertFails(getDoc(ref));
      await assertFails(setDoc(ref,{tampered:true}));
      await assertFails(deleteDoc(ref));
    }
    const anon=doc(env.unauthenticatedContext().firestore(),`institutions/school123/${path}`);
    await assertFails(getDoc(anon));
  }
});
