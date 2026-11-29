'use strict';
// Reuse the live account already fetched by older domain callables; keep their
// domain-specific role, enrollment, grant and evidence checks unchanged.
const {verifyAccountState}=require('./academy_foundation_live_auth.cjs');
function checkInstitutionSession(auth,user){
 try{
  verifyAccountState(auth,user);
  if(auth.token?.email_verified!==true||user.emailVerified!==true||typeof auth.token.institutionId!=='string'||!auth.token.institutionId||auth.token.institutionId!==user.customClaims?.institutionId)throw Error('identity');
  return user;
 }catch(_){throw Error('permission_denied');}
}
async function requireInstitutionSession(auth,lookup=uid=>require('firebase-admin/auth').getAuth().getUser(uid)){
 if(!auth?.uid)throw Error('permission_denied');
 let user;try{user=await lookup(auth.uid);}catch(_){throw Error('permission_denied');}
 return checkInstitutionSession(auth,user);
}
module.exports={checkInstitutionSession,requireInstitutionSession};
