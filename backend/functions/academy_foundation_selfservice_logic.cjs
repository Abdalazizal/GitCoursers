'use strict';
const {assertSignedIn}=require('./academy_foundation_security_logic.cjs');
function validatePage(data,auth){
 const uid=assertSignedIn(auth);
 if(!data||typeof data!=='object'||Array.isArray(data)||Object.keys(data).some(k=>!['limit','cursor'].includes(k)))throw Error('invalid_selfservice_page');
 const limit=data.limit===undefined?25:data.limit;
 if(!Number.isInteger(limit)||limit<1||limit>50)throw Error('invalid_selfservice_limit');
 if(data.cursor!==undefined&&(typeof data.cursor!=='string'||!/^[A-Za-z0-9_-]{1,128}$/.test(data.cursor)))throw Error('invalid_selfservice_cursor');
 return {uid,limit,cursor:data.cursor||null};
}
function validateEmpty(data,auth){const uid=assertSignedIn(auth);if(data&&(!data||typeof data!=='object'||Array.isArray(data)||Object.keys(data).length))throw Error('invalid_selfservice_request');return uid;}
function sanitizeAudit(d){return {id:d.id,action:String(d.data().action||'').slice(0,100),createdAt:d.data().createdAt?.toDate?.()?.toISOString()||null};}
function safeAccountExport(user,security){return {uid:user.uid,email:user.email||null,emailVerified:!!user.emailVerified,disabled:!!user.disabled,createdAt:user.metadata?.creationTime||null,lastSignInAt:user.metadata?.lastSignInTime||null,privacy:{securityAlerts:true,productAnalytics:security?.productAnalytics===true,profileDiscoverable:security?.profileDiscoverable===true}};}
module.exports={validatePage,validateEmpty,sanitizeAudit,safeAccountExport};
