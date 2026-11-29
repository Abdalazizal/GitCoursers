'use strict';
// Institution-wide epoch; a freeze invalidates prior grants and blocks issuance.
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const ref=root=>root.collection('academy_certificate_emergency').doc('current');
function state(s,root){if(!s.exists)return {institutionId:root.id,epoch:0,frozen:false};const r=s.data();if(r.institutionId!==root.id||!Number.isSafeInteger(r.epoch)||r.epoch<0||typeof r.frozen!=='boolean')throw Error('certificate_emergency_integrity_failed');return {institutionId:root.id,epoch:r.epoch,frozen:r.frozen};}
function eligible(grant,control){return !control.frozen&&(grant.institutionEpoch??0)===control.epoch;}
async function run({db,auth,input,timestamp}){
 const actor=assertRoot(auth),action=input?.action,keys=action==='get'?['institutionId','action']:['institutionId','action','expectedEpoch','expectedFrozen','reason'];
 if(!input||typeof input!=='object'||Array.isArray(input)||!['get','freeze','resume','invalidate'].includes(action)||Object.keys(input).length!==keys.length||keys.some(k=>!Object.hasOwn(input,k))||(action!=='get'&&(!Number.isSafeInteger(input.expectedEpoch)||input.expectedEpoch<0||typeof input.expectedFrozen!=='boolean'||typeof input.reason!=='string'||input.reason.trim().length<12||input.reason.length>500||/[\x00-\x1f\x7f<>]/.test(input.reason))))throw Error('invalid_certificate_emergency_request');
 const root=db.collection('institutions').doc(L.identifier(input.institutionId,L.INST)),r=ref(root);
 return db.runTransaction(async tx=>{const old=state(await tx.get(r),root);if(action==='get')return old;if(old.epoch!==input.expectedEpoch||old.frozen!==input.expectedFrozen)throw Error('invalid_certificate_emergency_conflict');if(action==='freeze'&&old.frozen||action==='resume'&&!old.frozen)throw Error('invalid_certificate_emergency_state');const next={...old,epoch:action==='resume'?old.epoch:old.epoch+1,frozen:action==='freeze'?true:action==='resume'?false:old.frozen};if(!Number.isSafeInteger(next.epoch))throw Error('certificate_emergency_integrity_failed');tx.set(r,next);tx.create(db.collection('foundation_audit').doc(),{actor,institutionId:root.id,action:'certificate_emergency_'+action,before:old,after:next,reason:input.reason.trim(),createdAt:timestamp()});return next;});
}
module.exports={ref,state,eligible,run};
