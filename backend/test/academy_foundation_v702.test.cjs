const test=require('node:test');const assert=require('node:assert/strict');
const {verifyAccountState}=require('../functions/academy_foundation_live_auth.cjs');
const auth={uid:'u',token:{auth_time:100,role:'student'}};
const user={uid:'u',disabled:false,tokensValidAfterTime:new Date(90000).toISOString(),customClaims:{role:'student'}};
test('live account accepts current identity',()=>assert.doesNotThrow(()=>verifyAccountState(auth,user)));
test('disabled and mismatched identities denied',()=>{assert.throws(()=>verifyAccountState(auth,{...user,disabled:true}));assert.throws(()=>verifyAccountState(auth,{...user,uid:'other'}));});
test('revoked and malformed timestamps denied',()=>{assert.throws(()=>verifyAccountState(auth,{...user,tokensValidAfterTime:new Date(101000).toISOString()}));assert.throws(()=>verifyAccountState(auth,{...user,tokensValidAfterTime:'bad'}));});
test('stale role and root claims denied',()=>{assert.throws(()=>verifyAccountState(auth,{...user,customClaims:{role:'teacher'}}));assert.throws(()=>verifyAccountState({...auth,token:{...auth.token,platformRoot:true}},user));});

test('live institution change and withdrawn verified email deny ordinary sessions',()=>{const a={...auth,token:{...auth.token,institutionId:'instA',email_verified:true}},u={...user,emailVerified:true,customClaims:{...user.customClaims,institutionId:'instA'}};assert.doesNotThrow(()=>verifyAccountState(a,u));assert.throws(()=>verifyAccountState(a,{...u,customClaims:{...u.customClaims,institutionId:'instB'}}),/claims_stale/);assert.throws(()=>verifyAccountState(a,{...u,emailVerified:false}),/email_unverified/);});
test('fractional or zero authentication time is refused',()=>{for(const issued of [0,100.5])assert.throws(()=>verifyAccountState({...auth,token:{...auth.token,auth_time:issued}},user),/session_revoked/);});
test('archived root session remains cross institution when role and authorization are live',()=>{const a={...auth,token:{...auth.token,platformRoot:true,email_verified:true}},u={...user,emailVerified:true,customClaims:{...user.customClaims,platformRoot:true,institutionId:'instB'}};assert.doesNotThrow(()=>verifyAccountState(a,u));});
