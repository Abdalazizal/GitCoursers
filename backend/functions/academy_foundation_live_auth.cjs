'use strict';
// Check live account state for foundation callables, including stale role claims.
function verifyAccountState(auth,user){
 if(!auth?.uid||!user||user.uid!==auth.uid||user.disabled)throw Error('foundation_auth_required');
 if((auth.token?.platformRoot===true||auth.token?.email_verified===true)&&user.emailVerified!==true)throw Error('foundation_email_unverified');
 const issued=auth.token?.auth_time;
 const revoked=Date.parse(user.tokensValidAfterTime);
 if(!Number.isSafeInteger(issued)||issued<=0||!Number.isFinite(revoked)||issued*1000<revoked)throw Error('foundation_session_revoked');
 for(const key of ['platformRoot','role'])if(auth.token?.[key]!==user.customClaims?.[key])throw Error('foundation_claims_stale');
 if(auth.token?.platformRoot!==true&&auth.token?.institutionId!==user.customClaims?.institutionId)throw Error('foundation_claims_stale');
}
async function verifyLiveAuth(auth){
 if(!auth?.uid)throw Error('foundation_auth_required');
 const {getAuth}=require('firebase-admin/auth');
 const user=await getAuth().getUser(auth.uid);verifyAccountState(auth,user);
}
module.exports={verifyAccountState,verifyLiveAuth};
