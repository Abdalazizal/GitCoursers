'use strict';
const C=require('./academy_completion_certificate.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const Receipt=require('./academy_prerequisite_receipt.cjs');
const {randomBytes,createHash}=require('node:crypto');
const SCOPE='private_certificate_verification_grant';
const tokenPattern=/^[a-f0-9]{64}$/;
const hash=v=>createHash('sha256').update(v).digest('hex');
const grants=root=>root.collection('academy_completion_certificate_grants');
const MAX_MS=7*86400000;
const DAILY_LIMIT=10; // legacy default
const Policy=require('./academy_certificate_share_policy.cjs');
const Emergency=require('./academy_certificate_emergency.cjs');
const controlRef=(root,uid)=>root.collection('academy_certificate_grant_controls').doc(hash(uid));
function control(snap,root,uid,now){
 const day=Math.floor(now/86400000);
 if(!Number.isSafeInteger(now)||now<1)throw Error('invalid_certificate_grant_clock');
 if(!snap.exists)return {institutionId:root.id,studentUid:uid,day,count:0,epoch:0};
 const r=snap.data();
 if(r.institutionId!==root.id||r.studentUid!==uid||!Number.isSafeInteger(r.day)||r.day<0||r.day>day||!Number.isSafeInteger(r.count)||r.count<0||r.count>100||!Number.isSafeInteger(r.epoch)||r.epoch<0)throw Error('certificate_grant_control_integrity_failed');
 return {institutionId:root.id,studentUid:uid,day,count:r.day===day?r.count:0,epoch:r.epoch};
}
const grantKey=token=>{if(typeof token!=='string'||!tokenPattern.test(token))throw Error('invalid_certificate_grant');return hash(token);};
function grantRow(row,root,id){if(!row||row.institutionId!==root.id||row.grantHash!==id||!tokenPattern.test(id)||!L.UID.test(row.studentUid||'')||!Number.isSafeInteger(row.createdAtMs)||row.createdAtMs<1||!Number.isSafeInteger(row.expiresAtMs)||row.expiresAtMs<=row.createdAtMs||row.expiresAtMs-row.createdAtMs>MAX_MS||!['active','revoked'].includes(row.status))throw Error('certificate_grant_integrity_failed');C.code(row.certificateCode);if(row.epoch!==undefined&&(!Number.isSafeInteger(row.epoch)||row.epoch<0))throw Error('certificate_grant_integrity_failed');if(row.institutionEpoch!==undefined&&(!Number.isSafeInteger(row.institutionEpoch)||row.institutionEpoch<0))throw Error('certificate_grant_integrity_failed');return row;}
function audit(tx,db,root,actor,action,target,timestamp){tx.create(db.collection('foundation_audit').doc(),{actor,action,institutionId:root.id,target,createdAt:timestamp()});}
// Multiple independently revocable grants are allowed; raw secret is returned only once.
async function createGrant({db,auth,input,now=Date.now(),timestamp,makeToken=()=>randomBytes(32).toString('hex'),ancestry,proofCheck,decorate}){
 C.exact(input,['institutionId','code','validHours']);const root=C.rootFor(db,input.institutionId);L.member(auth,root.id,['student']);const code=C.code(input.code);
 if(!Number.isSafeInteger(input.validHours)||input.validHours<1||input.validHours>168||!Number.isSafeInteger(now)||now<1)throw Error('invalid_certificate_grant');
 const token=makeToken(),id=grantKey(token),ref=grants(root).doc(id);
 return db.runTransaction(async tx=>{const check=await C.verifyInTx({tx,root,id:code,uid:auth.uid,ancestry,proofCheck});if(check.status!=='verified')throw Error('certificate_grant_not_current');
 const emergency=Emergency.state(await tx.get(Emergency.ref(root)),root);if(emergency.frozen)throw Error('certificate_grant_policy_restricted');
 const policy=Policy.fromSnapshot(await tx.get(Policy.ref(root)));if(!policy.enabled||input.validHours>policy.maxHours)throw Error('certificate_grant_policy_restricted');
 const guard=controlRef(root,auth.uid),c=control(await tx.get(guard),root,auth.uid,now);if(c.count>=policy.dailyLimit)throw Error('certificate_grant_daily_limit');
 const row=grantRow({institutionId:root.id,grantHash:id,certificateCode:code,studentUid:auth.uid,createdAtMs:now,expiresAtMs:now+input.validHours*3600000,status:'active',epoch:c.epoch,...(emergency.epoch?{institutionEpoch:emergency.epoch}:{})},root,id);
 const extra=decorate?await decorate({certificate:check.certificate,grantHash:id,expiresAtMs:row.expiresAtMs,tx,root}):{};
 tx.set(guard,{...c,count:c.count+1});
 tx.create(ref,row);audit(tx,db,root,auth.uid,'completion_certificate_grant_created',id,timestamp);return {scope:SCOPE,token,grantId:id,expiresAtMs:row.expiresAtMs,remainingToday:policy.dailyLimit-c.count-1,...extra};});
}
async function verifyGrant({db,auth,input,now=Date.now(),ancestry,proofCheck,lookupOwner,guard}){
 C.exact(input,['institutionId','token']);const root=C.rootFor(db,input.institutionId);L.member(auth,root.id);const id=grantKey(input.token);
 return db.runTransaction(async tx=>{const snap=await tx.get(grants(root).doc(id));if(!snap.exists)return {scope:C.SCOPE,status:'not_verified'};const row=grantRow(snap.data(),root,id);if(row.status!=='active'||now>=row.expiresAtMs)return {scope:C.SCOPE,status:'not_verified'};if(guard&&!await guard({tx,root,row}))return {scope:C.SCOPE,status:'not_verified'};const c=control(await tx.get(controlRef(root,row.studentUid)),root,row.studentUid,now);const emergency=Emergency.state(await tx.get(Emergency.ref(root)),root);if(!Emergency.eligible(row,emergency)||(row.epoch??0)!==c.epoch)return {scope:C.SCOPE,status:'not_verified'};if(lookupOwner){const owner=await lookupOwner(row.studentUid);if(!owner||owner.uid!==row.studentUid||owner.disabled!==false||owner.emailVerified!==true||owner.customClaims?.institutionId!==root.id||owner.customClaims?.role!=='student')return {scope:C.SCOPE,status:'not_verified'};}return C.verifyInTx({tx,root,id:row.certificateCode,uid:row.studentUid,ancestry,proofCheck});});
}
async function listGrants({db,auth,input,now=Date.now()}){C.exact(input,['institutionId','cursor']);const root=C.rootFor(db,input.institutionId);L.member(auth,root.id,['student']);let q=grants(root).where('studentUid','==',auth.uid).orderBy('__name__');if(input.cursor!==null){if(typeof input.cursor!=='string'||!tokenPattern.test(input.cursor))throw Error('invalid_certificate_grant');q=q.startAfter(input.cursor);}return db.runTransaction(async tx=>{const c=control(await tx.get(controlRef(root,auth.uid)),root,auth.uid,now);const policy=Policy.fromSnapshot(await tx.get(Policy.ref(root)));const emergency=Emergency.state(await tx.get(Emergency.ref(root)),root);const page=await tx.get(q.limit(21));const items=page.docs.slice(0,20).map(d=>{const r=grantRow(d.data(),root,d.id);if(r.studentUid!==auth.uid)throw Error('certificate_grant_integrity_failed');return {grantId:d.id,certificateCode:r.certificateCode,status:(!Emergency.eligible(r,emergency)||(r.epoch??0)!==c.epoch)?'revoked':r.status,createdAtMs:r.createdAtMs,expiresAtMs:r.expiresAtMs};});return {scope:SCOPE,items,nextCursor:page.size>20?items.at(-1).grantId:null,remainingToday:policy.enabled&&!emergency.frozen?Math.max(0,policy.dailyLimit-c.count):0,dailyLimit:policy.dailyLimit,issuanceEnabled:policy.enabled&&!emergency.frozen,maxHours:policy.maxHours};});}
async function revokeGrant({db,auth,input,timestamp}){C.exact(input,['institutionId','grantId']);const root=C.rootFor(db,input.institutionId);L.member(auth,root.id,['student']);if(typeof input.grantId!=='string'||!tokenPattern.test(input.grantId))throw Error('invalid_certificate_grant');const ref=grants(root).doc(input.grantId);return db.runTransaction(async tx=>{const s=await tx.get(ref);if(!s.exists)throw Error('certificate_grant_not_found');const r=grantRow(s.data(),root,ref.id);if(r.studentUid!==auth.uid)throw Error('certificate_grant_not_found');if(r.status==='revoked')return {scope:SCOPE,revoked:false};tx.set(ref,{...r,status:'revoked'});audit(tx,db,root,auth.uid,'completion_certificate_grant_revoked',ref.id,timestamp);return {scope:SCOPE,revoked:true};});}
// O(1) revocation of all existing grants including pre-V6.161 grants.
// Future grants use the new epoch; old secrets never become valid again.
async function revokeAll({db,auth,input,now=Date.now(),timestamp}){
 C.exact(input,['institutionId']);const root=C.rootFor(db,input.institutionId);L.member(auth,root.id,['student']);const ref=controlRef(root,auth.uid);
 return db.runTransaction(async tx=>{const c=control(await tx.get(ref),root,auth.uid,now);if(c.epoch===Number.MAX_SAFE_INTEGER)throw Error('certificate_grant_control_integrity_failed');tx.set(ref,{...c,epoch:c.epoch+1});audit(tx,db,root,auth.uid,'completion_certificate_grants_revoked_all',ref.id,timestamp);return {scope:SCOPE,revokedAll:true};});
}
// Root incident response: revoke all grants for one explicitly identified student.
// CAS protects against stale administrative previews; issue counter is never reset.
async function adminControl({db,auth,input,lookupStudent,now=Date.now(),timestamp,revoke=false}){
 const actor=assertRoot(auth);C.exact(input,revoke?['institutionId','studentUid','expectedEpoch','reason']:['institutionId','studentUid']);const root=C.rootFor(db,input.institutionId),uid=input.studentUid;
 if(typeof uid!=='string'||!L.UID.test(uid)||/^__.*__$/.test(uid))throw Error('invalid_certificate_grant_owner');
 const user=await lookupStudent(uid);if(!user||user.uid!==uid||user.customClaims?.institutionId!==root.id||user.customClaims?.role!=='student')throw Error('invalid_certificate_grant_owner');
 if(revoke&&(!Number.isSafeInteger(input.expectedEpoch)||input.expectedEpoch<0||typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>500||/[\u0000-\u001f\u007f<>]/u.test(input.reason)))throw Error('invalid_certificate_grant_admin_request');
 const ref=controlRef(root,uid);return db.runTransaction(async tx=>{const c=control(await tx.get(ref),root,uid,now),policy=Policy.fromSnapshot(await tx.get(Policy.ref(root)));if(!revoke){const emergency=Emergency.state(await tx.get(Emergency.ref(root)),root);return {scope:SCOPE,epoch:c.epoch,issuedToday:c.count,dailyLimit:policy.dailyLimit,issuanceEnabled:policy.enabled&&!emergency.frozen};}if(c.epoch!==input.expectedEpoch||c.epoch===Number.MAX_SAFE_INTEGER)throw Error('invalid_certificate_grant_admin_conflict');tx.set(ref,{...c,epoch:c.epoch+1});tx.create(db.collection('foundation_audit').doc(),{actor,action:'completion_certificate_grants_admin_revoked_all',institutionId:root.id,studentUid:uid,beforeEpoch:c.epoch,afterEpoch:c.epoch+1,reason:input.reason.trim(),createdAt:timestamp()});return {scope:SCOPE,revokedAll:true,epoch:c.epoch+1};});
}
async function registry({db,auth,input}){
 assertRoot(auth);C.exact(input,['institutionId','status','cursor']);const root=C.rootFor(db,input.institutionId);if(![null,'active','revoked'].includes(input.status))throw Error('invalid_certificate_request');const col=C.certs(root);let q=input.status?col.where('status','==',input.status):col;q=q.orderBy('__name__');
 return db.runTransaction(async tx=>{if(input.cursor!==null){const cursor=await C.audited(tx,root,C.code(input.cursor));if(!cursor||(input.status&&cursor.status!==input.status))throw Error('invalid_certificate_cursor');q=q.startAfter(input.cursor);}const page=await tx.get(q.limit(21)),items=[];for(const d of page.docs.slice(0,20)){const row=await C.audited(tx,root,d.id);if(!row||(input.status&&row.status!==input.status))throw Error('certificate_integrity_failed');items.push(C.view(row));}return {scope:C.SCOPE,items,nextCursor:page.size>20?items.at(-1).code:null};});
}
async function history({db,auth,input}){assertRoot(auth);C.exact(input,['institutionId','code']);const root=C.rootFor(db,input.institutionId),id=C.code(input.code);return db.runTransaction(async tx=>{const row=await C.audited(tx,root,id);if(!row)throw Error('certificate_not_found');const {revokedBy,revokedAtMs,revocationReason,...rest}=row;const original={...rest,status:'active',revision:1};const entries=[];for(let rev=1;rev<=row.revision;rev++){const snap=await tx.get(C.events(root).doc(`${id}_r${rev}`));const e=snap.exists?snap.data():null;if(!e||e.code!==id||e.revision!==rev||e.digest!==Receipt.digest(rev===1?original:row)||e.action!==(rev===1?'issued':'revoked')||!L.UID.test(e.actor||'')||(rev===1?e.actor!==row.studentUid:e.actor!==revokedBy))throw Error('certificate_audit_integrity_failed');entries.push({revision:rev,action:e.action,actor:e.actor,atMs:rev===1?row.issuedAtMs:revokedAtMs,reason:rev===2?revocationReason:null});}return {scope:C.SCOPE,certificate:C.view(row),entries};});}
// Cleanup retains the creation/revocation audit, never deletes certificates.
// Expired grants remain unavailable even before cleanup runs.
async function removeExpired({db,ref,root,now}){return db.runTransaction(async tx=>{const snap=await tx.get(ref);if(!snap.exists)return false;const row=grantRow(snap.data(),root,ref.id);if(row.expiresAtMs>now)return false;tx.delete(ref);return true;});}
async function sweep({db,now=Date.now(),institutionId=null,limit=200}){
 if(!Number.isSafeInteger(now)||now<1||!Number.isSafeInteger(limit)||limit<1||limit>200)throw Error('invalid_certificate_cleanup');
 const query=institutionId?grants(C.rootFor(db,institutionId)):db.collectionGroup('academy_completion_certificate_grants');
 const page=await query.where('expiresAtMs','<=',now).orderBy('expiresAtMs').limit(limit).get();let deleted=0,failed=0;
 for(const d of page.docs){const p=d.ref.path.split('/');if(p.length!==4||p[0]!=='institutions'||p[2]!=='academy_completion_certificate_grants'||(institutionId&&p[1]!==institutionId)){failed++;continue;}try{if(await removeExpired({db,ref:d.ref,root:C.rootFor(db,p[1]),now}))deleted++;}catch(_){failed++;}}
 return {scanned:page.size,deleted,failed,mayHaveMore:page.size===limit};
}
async function manualCleanup({db,auth,input}){assertRoot(auth);C.exact(input,['institutionId']);return sweep({db,institutionId:L.identifier(input.institutionId,L.INST)});}
module.exports={SCOPE,createGrant,verifyGrant,listGrants,revokeGrant,registry,history,removeExpired,sweep,manualCleanup,revokeAll,DAILY_LIMIT,adminControl};
