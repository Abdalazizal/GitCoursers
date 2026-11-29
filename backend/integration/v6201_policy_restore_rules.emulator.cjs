'use strict';
const {test,after}=require('node:test'),{readFileSync}=require('node:fs'),{join}=require('node:path'),A=require('node:assert/strict');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
let env;
after(async()=>{if(env)await env.cleanup();});
test('delegated restore records and audit events remain callable-only',async()=>{
 A.match(process.env.FIRESTORE_EMULATOR_HOST||'',/^(127\.0\.0\.1|localhost):\d+$/);
 env=await initializeTestEnvironment({projectId:'demo-shca-rules',firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
 const paths=['institutions/school_01/academy_policy_restore_delegations/delegate','institutions/school_01/academy_policy_restore_delegations/delegate/events/1-issued'];
 await env.withSecurityRulesDisabled(async ctx=>{for(const p of paths)await ctx.firestore().doc(p).set({uid:'delegate',revision:1});});
 for(const ctx of [env.unauthenticatedContext(),env.authenticatedContext('delegate',{email_verified:true,institutionId:'school_01',role:'admin'}),env.authenticatedContext('other',{email_verified:true}),env.authenticatedContext('root',{platformRoot:true,email_verified:true})])for(const p of paths){const ref=ctx.firestore().doc(p);await assertFails(ref.get());await assertFails(ref.set({revision:2}));await assertFails(ref.delete());}
});
