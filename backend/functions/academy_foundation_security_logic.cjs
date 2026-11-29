'use strict';
const PREF_KEYS = new Set(['securityAlerts','productAnalytics','profileDiscoverable']);
function assertSignedIn(auth) {
  if (!auth || typeof auth.uid !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(auth.uid)) throw Error('foundation_auth_required');
  return auth.uid;
}
function validatePreferences(data,auth) {
  const uid=assertSignedIn(auth);
  if (!data || typeof data !== 'object' || Array.isArray(data)) throw Error('invalid_preferences');
  const keys=Object.keys(data);
  if (!keys.length || keys.length>PREF_KEYS.size || keys.some(k=>!PREF_KEYS.has(k)||typeof data[k]!=='boolean')) throw Error('invalid_preferences');
  // Security alerts for critical account events cannot be disabled by the user.
  if (data.securityAlerts===false) throw Error('foundation_security_alerts_required');
  return {uid,patch:Object.fromEntries(keys.map(k=>[k,data[k]]))};
}
function validateSessionRevocation(data,auth) {
  const uid=assertSignedIn(auth);
  if (data && (typeof data!=='object'||Array.isArray(data)||Object.keys(data).length)) throw Error('invalid_session_request');
  return uid;
}
function safePreferences(value) {
  return {securityAlerts:true,productAnalytics:value?.productAnalytics===true,profileDiscoverable:value?.profileDiscoverable===true};
}
module.exports={assertSignedIn,validatePreferences,validateSessionRevocation,safePreferences};

// V6.98: bounded, privacy-safe event feed and server-side consent revisions.
function validateEventPage(data,auth){
 const uid=assertSignedIn(auth);
 if(!data||typeof data!=='object'||Array.isArray(data))throw Error('invalid_event_page');
 const keys=Object.keys(data);
 if(keys.some(k=>!['limit','cursor'].includes(k)))throw Error('invalid_event_page');
 const limit=data.limit===undefined?20:data.limit;
 if(!Number.isInteger(limit)||limit<1||limit>50)throw Error('invalid_event_limit');
 const cursor=data.cursor;
 if(cursor!==undefined&&(typeof cursor!=='string'||cursor.length>128||!/^[A-Za-z0-9_-]+$/.test(cursor)))throw Error('invalid_event_cursor');
 return {uid,limit,cursor:cursor||null};
}
function validateConsentRevision(data,auth){
 const {uid,patch}=validatePreferences(data,auth);
 if(!Object.hasOwn(patch,'productAnalytics')&&!Object.hasOwn(patch,'profileDiscoverable'))throw Error('invalid_consent_revision');
 return {uid,patch};
}
module.exports.validateEventPage=validateEventPage;
module.exports.validateConsentRevision=validateConsentRevision;
