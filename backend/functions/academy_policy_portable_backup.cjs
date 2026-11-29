'use strict';
// A portable copy is registered as a backup, never applied to current policies.
const B=require('./academy_institution_policy_bundle.cjs');
const I=require('./academy_institution_participation_policy.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const {digest}=require('./academy_prerequisite_receipt.cjs');
const MAX_BYTES=350000;
function validatePortable(root,portable){
 if(!I.exact(portable,['format','schema','institutionId','id','settings'])||portable.format!=='shca_policy_portable_v1'||portable.institutionId!==root.id||![1,2].includes(portable.schema)||typeof portable.id!=='string'||!/^[a-f0-9]{64}$/.test(portable.id)||Buffer.byteLength(JSON.stringify(portable))>MAX_BYTES)throw Error('invalid_recognition_bundle_portable');
 const settings=B.validate(portable.settings,portable.schema);
 if(digest({schema:portable.schema,institutionId:root.id,settings})!==portable.id)throw Error('invalid_recognition_bundle_integrity');
 return {...portable,settings};
}
function portableFrom(root,backup){return validatePortable(root,{format:'shca_policy_portable_v1',schema:backup.schema,institutionId:backup.institutionId,id:backup.id,settings:backup.settings});}
async function register({db,auth,input,timestamp,now=Date.now()}){
 const actor=assertRoot(auth);
 if(!I.exact(input,['institutionId','portable','reason'])||!I.validReason(input.reason)||!Number.isSafeInteger(now)||now<1)throw Error('invalid_recognition_bundle_request');
 const root=I.rootFor(db,input.institutionId),p=validatePortable(root,input.portable),ref=root.collection('academy_institution_policy_bundles').doc(p.id);
 return db.runTransaction(async tx=>{
  const institution=await tx.get(root),old=await tx.get(ref);
  if(!institution.exists)throw Error('invalid_recognition_bundle_institution');
  if(old.exists){B.check(root,p.id,old.data());return {id:p.id,existing:true};}
  const row={schema:p.schema,id:p.id,institutionId:root.id,settings:p.settings,createdAtMs:now,actor};
  tx.create(ref,B.check(root,p.id,row));
  tx.create(db.collection('foundation_audit').doc(),{institutionId:root.id,actor,action:'institution_policy_bundle_imported',target:p.id,reason:input.reason.trim(),createdAt:timestamp()});
  return {id:p.id,existing:false};
 });
}
module.exports={MAX_BYTES,validatePortable,portableFrom,register};
