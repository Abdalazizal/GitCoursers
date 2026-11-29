'use strict';
// The caller provides the live Firebase Auth verifier. This is not an atomic
// revocation transaction across Auth and Firestore; it narrows the race window.
function guard(auth,verify){return async()=>{if(!auth?.uid||auth.token?.email_verified!==true)throw Error('knowledge_account_denied');try{await verify(auth);}catch{throw Error('knowledge_account_denied');}};}
async function withGuard(authorize,fn){await authorize();const result=await fn();await authorize();return result;}
module.exports={guard,withGuard};
