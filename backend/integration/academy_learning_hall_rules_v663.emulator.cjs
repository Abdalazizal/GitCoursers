'use strict';
const {test,after}=require('node:test');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
const {doc,getDoc,setDoc,deleteDoc}=require('firebase/firestore');
let env;after(async()=>{if(env)await env.cleanup();});
test('V6.63 approved settings, review requests, audit and URL quotas are callable-only',async()=>{
  if(!process.env.FIRESTORE_EMULATOR_HOST)throw Error('Requires Firestore Emulator');
  env=await initializeTestEnvironment({projectId:'demo-shca-hall-v663',
    firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
  const groups=['academy_learning_hall_policies','academy_learning_hall_policy_requests',
    'academy_learning_hall_policy_audit','academy_learning_hall_download_quotas'];
  for(const name of groups){
    await env.withSecurityRulesDisabled(async ctx=>{
      await setDoc(doc(ctx.firestore(),`institutions/school123/${name}/example_1`),{safe:true});
    });
    for(const role of ['student','teacher','admin']){
      const ctx=env.authenticatedContext('test_'+role,{
        institutionId:'school123',email_verified:true,role});
      const ref=doc(ctx.firestore(),`institutions/school123/${name}/example_1`);
      await assertFails(getDoc(ref));await assertFails(setDoc(ref,{changed:true}));
      await assertFails(deleteDoc(ref));
    }
    const anon=doc(env.unauthenticatedContext().firestore(),
      `institutions/school123/${name}/example_1`);
    await assertFails(getDoc(anon));
  }
});
