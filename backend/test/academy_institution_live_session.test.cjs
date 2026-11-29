'use strict';
const test=require('node:test'),a=require('node:assert/strict');
const {checkInstitutionSession,requireInstitutionSession}=require('../functions/academy_institution_live_session.cjs');
const auth={uid:'u1',token:{role:'teacher',institutionId:'instA',email_verified:true,auth_time:100}};
const user={uid:'u1',emailVerified:true,disabled:false,customClaims:{role:'teacher',institutionId:'instA'},tokensValidAfterTime:new Date(90000).toISOString()};
test('institution live session uses one identity lookup and preserves domain authority',async()=>{let n=0;const u=await requireInstitutionSession(auth,async uid=>{n++;a.equal(uid,'u1');return user;});a.equal(n,1);a.equal(u,user);});
test('revocation, stale institution, stale role, and withdrawn email fail closed',()=>{for(const u of [{...user,tokensValidAfterTime:new Date(101000).toISOString()},{...user,customClaims:{...user.customClaims,institutionId:'instB'}},{...user,customClaims:{...user.customClaims,role:'admin'}},{...user,emailVerified:false},{...user,disabled:true},{...user,uid:'other'}])a.throws(()=>checkInstitutionSession(auth,u),/^Error: permission_denied$/);});
test('unauthenticated and failed Auth lookups are rejected without leaking account details',async()=>{let called=false;await a.rejects(requireInstitutionSession(null,async()=>{called=true;}),/permission_denied/);a.equal(called,false);await a.rejects(requireInstitutionSession(auth,async()=>{throw Error('private identity service error');}),/^Error: permission_denied$/);});
