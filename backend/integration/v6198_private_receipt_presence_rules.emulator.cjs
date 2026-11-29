'use strict';
const {test,after}=require('node:test'),{readFileSync}=require('node:fs'),{join}=require('node:path'),A=require('node:assert/strict');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
let environment;
after(async()=>{if(environment)await environment.cleanup();});
test('receipt history, presence and visual revisions remain callable-only',async()=>{
 A.match(process.env.FIRESTORE_EMULATOR_HOST||'',/^(127\.0\.0\.1|localhost):\d+$/);
 environment=await initializeTestEnvironment({projectId:'demo-shca-rules',firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
 const paths=['knowledge_collaboration/share/edit_receipts/hash/history/old','knowledge_collaboration/share/presence/owner','institution_private_visual_profiles/owner/history/1'];
 await environment.withSecurityRulesDisabled(async ctx=>{for(const p of paths)await ctx.firestore().doc(p).set({uid:'owner',revision:1});});
 for(const ctx of [environment.unauthenticatedContext(),environment.authenticatedContext('owner',{email_verified:true}),environment.authenticatedContext('other',{email_verified:true}),environment.authenticatedContext('root',{platformRoot:true,email_verified:true})])for(const p of paths){const ref=ctx.firestore().doc(p);await assertFails(ref.get());await assertFails(ref.set({revision:2}));await assertFails(ref.delete());}
});
