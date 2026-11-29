'use strict';
const {test,after}=require('node:test'),{readFileSync}=require('node:fs'),{join}=require('node:path'),A=require('node:assert/strict');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');let environment;
after(async()=>{if(environment)await environment.cleanup();});
test('drafts and edit receipts are callable-only even for owner and root',async()=>{
 A.ok(process.env.FIRESTORE_EMULATOR_HOST);environment=await initializeTestEnvironment({projectId:'demo-shca-rules',firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
 const paths=['knowledge_private_share_drafts/hash/private_drafts/share','knowledge_collaboration/share/edit_receipts/hash'];
 await environment.withSecurityRulesDisabled(async ctx=>{for(const p of paths)await ctx.firestore().doc(p).set({uid:'owner',revision:1});});
 for(const ctx of [environment.unauthenticatedContext(),environment.authenticatedContext('owner',{email_verified:true}),environment.authenticatedContext('other',{email_verified:true}),environment.authenticatedContext('root',{platformRoot:true,email_verified:true})])for(const p of paths){const ref=ctx.firestore().doc(p);await assertFails(ref.get());await assertFails(ref.set({revision:2}));await assertFails(ref.delete());}
});
