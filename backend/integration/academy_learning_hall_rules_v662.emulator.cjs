'use strict';
const {test,after}=require('node:test');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
const {doc,getDoc,setDoc,deleteDoc}=require('firebase/firestore');
let env;
after(async()=>{if(env)await env.cleanup();});
test('V6.62 private journal and immutable audits deny direct student/teacher/admin access',async()=>{
  if(!process.env.FIRESTORE_EMULATOR_HOST)throw Error('Requires Firestore Emulator');
  env=await initializeTestEnvironment({projectId:'demo-shca-hall-v662',
    firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
  const inst='school_01';
  for(const group of ['academy_learning_hall_private','academy_learning_hall_private_audit']){
    await env.withSecurityRulesDisabled(async ctx=>{
      await setDoc(doc(ctx.firestore(),`institutions/${inst}/${group}/note_1`),{id:'note_1'});
    });
    for(const role of ['student','teacher','admin']){
      const ctx=env.authenticatedContext('user_'+role,{
        email_verified:true,role,institutionId:inst});
      const ref=doc(ctx.firestore(),`institutions/${inst}/${group}/note_1`);
      await assertFails(getDoc(ref));await assertFails(setDoc(ref,{private:true}));
      await assertFails(deleteDoc(ref));
    }
    const anon=doc(env.unauthenticatedContext().firestore(),
      `institutions/${inst}/${group}/note_1`);
    await assertFails(getDoc(anon));
  }
});
