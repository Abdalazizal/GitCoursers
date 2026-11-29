'use strict';
// Consistent institutional settings snapshot; never exports student data or secrets.
const I=require('./academy_institution_participation_policy.cjs');
const C=require('./academy_recognition_catalog.cjs');
const S=require('./academy_certificate_share_policy.cjs');
const V2=require('./academy_institution_policy_bundle_v2.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const {digest}=require('./academy_prerequisite_receipt.cjs');
const validHash=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
const col=root=>root.collection('academy_institution_policy_bundles');
function validate(v,schema=1){if(![1,2].includes(schema)||!I.exact(v,['catalog','share','participation',...(schema===2?V2.names:[])]))throw Error('invalid_recognition_bundle');return {catalog:C.validate(v.catalog),share:S.validate(v.share),participation:I.validate(v.participation),...(schema===2?V2.validate(v):{})};}
const hash=(root,settings,schema)=>digest({schema,institutionId:root.id,settings:validate(settings,schema)});
async function current(tx,db,root,schema){const catalog=C.fromSnapshot(await tx.get(C.policyRef(root))),share=S.fromSnapshot(await tx.get(S.ref(root))),participation=await I.state(tx,db,root),extension=schema===2?await V2.read(tx,root):null;const settings=validate({catalog,share,participation:participation.local,...(extension?.settings??{})},schema);return {settings,global:participation.global,effective:participation.effective,digest:digest({institutionId:root.id,settings,global:participation.global}),extension};}
function check(root,id,r){if(!r||r.institutionId!==root.id||r.id!==id||![1,2].includes(r.schema)||hash(root,r.settings,r.schema)!==id||!Number.isSafeInteger(r.createdAtMs)||r.createdAtMs<1||typeof r.actor!=='string')throw Error('invalid_recognition_bundle_integrity');return r;}
// A transaction guard may grant only the separate, limited backup creation path.
async function createSnapshot({db,root,actor,schema,timestamp,now,guard,finalGuard}){
 return db.runTransaction(async tx=>{
  const grant=guard?await guard(tx,root):null;
  const s=await current(tx,db,root,schema),id=hash(root,s.settings,schema),ref=col(root).doc(id),old=await tx.get(ref);
  if(finalGuard)await finalGuard(grant);
  if(old.exists){const backup=check(root,id,old.data());return {backup,existing:true};}
  const backup=check(root,id,{schema,id,institutionId:root.id,settings:s.settings,createdAtMs:now,actor});
  tx.create(ref,backup);tx.create(db.collection('foundation_audit').doc(),{actor,action:'institution_policy_bundle_created',institutionId:root.id,target:id,...(grant?{delegationRevision:grant.revision,delegationDigest:grant.digest}:{}),createdAt:timestamp()});
  return {backup,existing:false};
 });
}
async function create({db,auth,input,timestamp,now=Date.now()}){const actor=assertRoot(auth),schema=input?.schema??1;if(!I.exact(input,input?.schema===undefined?['institutionId']:['institutionId','schema'])||![1,2].includes(schema))throw Error('invalid_recognition_bundle_request');const root=I.rootFor(db,input.institutionId);return createSnapshot({db,root,actor,schema,timestamp,now});}
async function list({db,auth,input}){assertRoot(auth);if(!I.exact(input,['institutionId','cursor'])||(input.cursor!==null&&!validHash(input.cursor)))throw Error('invalid_recognition_bundle_request');const root=I.rootFor(db,input.institutionId);let q=col(root).orderBy('__name__');if(input.cursor!==null)q=q.startAfter(input.cursor);const s=await q.limit(21).get(),items=s.docs.slice(0,20).map(d=>{const r=check(root,d.id,d.data());return {id:r.id,schema:r.schema,createdAtMs:r.createdAtMs,actor:r.actor,revisions:Object.fromEntries(Object.entries(r.settings).map(([k,v])=>[k,v.revision]))};});return {items,nextCursor:s.size>20?items.at(-1).id:null};}
async function preview({db,auth,input}){assertRoot(auth);if(!I.exact(input,['institutionId','backupId'])||!validHash(input.backupId))throw Error('invalid_recognition_bundle_request');const root=I.rootFor(db,input.institutionId);return db.runTransaction(async tx=>{const s=await tx.get(col(root).doc(input.backupId));if(!s.exists)throw Error('invalid_recognition_bundle_not_found');const backup=check(root,input.backupId,s.data()),{extension,...state}=await current(tx,db,root,backup.schema);return {backup,current:state};});}
// Shared transaction primitives: callers must establish their own authority before applying.
async function prepareRestore(tx,db,root,backupId,expectedDigest){
 if(!validHash(backupId)||!validHash(expectedDigest))throw Error('invalid_recognition_bundle_request');
 const snap=await tx.get(col(root).doc(backupId));if(!snap.exists)throw Error('invalid_recognition_bundle_not_found');
 const backup=check(root,backupId,snap.data()),before=await current(tx,db,root,backup.schema);
 if(before.digest!==expectedDigest)throw Error('invalid_recognition_bundle_conflict');return {backup,before};
}
function applyRestore(tx,db,root,prepared,actor,reason,timestamp,now,delegation){
 const {backup,before}=prepared,b=backup.settings;
 const catalog=C.writeCatalog(tx,db,root,before.settings.catalog,b.catalog,actor,timestamp,backup.id),share=S.writePolicy(tx,db,root,before.settings.share,b.share,actor,reason,timestamp),participation=I.write(tx,db,root,before.settings.participation,b.participation.override,actor,reason,timestamp),extra=backup.schema===2?V2.restore(tx,db,root,before.extension,b,actor,reason,timestamp,now):{};
 tx.create(db.collection('foundation_audit').doc(),{actor,action:'institution_policy_bundle_restored',institutionId:root.id,target:backup.id,reason,...(delegation?{delegationRevision:delegation.revision,delegationIssuer:delegation.issuedBy,delegationDigest:delegation.digest}:{}),createdAt:timestamp()});return {settings:{catalog,share,participation,...extra}};
}
async function restore({db,auth,input,timestamp,now=Date.now(),verifyActor=async()=>{}}){const actor=assertRoot(auth);if(!I.exact(input,['institutionId','backupId','expectedDigest','reason'])||!validHash(input.backupId)||!validHash(input.expectedDigest)||!I.validReason(input.reason))throw Error('invalid_recognition_bundle_request');const root=I.rootFor(db,input.institutionId);return db.runTransaction(async tx=>{const p=await prepareRestore(tx,db,root,input.backupId,input.expectedDigest);await verifyActor(auth);return applyRestore(tx,db,root,p,actor,input.reason.trim(),timestamp,now);});}
module.exports={create,list,preview,restore,validate,check,createSnapshot,prepareRestore,applyRestore};
