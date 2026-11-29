'use strict';
// Versioned extension: ordinary policy values only; no secrets, consent, jobs,
// live security emergency state or student records may be restored from a bundle.
const A=require('./academy_assistant_policy.cjs');
const C=require('./academy_calendar_push_policy.cjs');
const R=require('./academy_recommendation_policy_contract.cjs');
const S=require('./academy_recommendation_policy_store.cjs');
const H=require('./academy_recommendation_policy_history.cjs');
const {digest}=require('./academy_report_archive_contract.cjs');
const names=['assistant','calendarPush','recommendations'];
function validate(p){if(!p||!Number.isSafeInteger(p.recommendations?.revision)||p.recommendations.revision<0||Object.keys(p.recommendations).length!==5)throw Error('invalid_recognition_bundle_settings');return {assistant:A.validate(p.assistant),calendarPush:C.validate(p.calendarPush),recommendations:{revision:p.recommendations.revision,...R.values(p.recommendations)}};}
async function read(tx,root){const assistant=await A.readPolicy(tx,root),calendarPush=await C.read(tx,root),head=await tx.get(S.ref(root)),recommendations=S.decode(head,root.id);const previous=recommendations.revision?await H.read(tx,root,recommendations.revision):null;if(previous&&previous.digest!==head.data().digest)throw Error('invalid_recognition_bundle_recommendation_history');return {settings:validate({assistant,calendarPush,recommendations}),head:head.exists?H.validate(head.data(),root.id,recommendations.revision):null,previous};}
function restore(tx,db,root,before,b,actor,reason,timestamp,now){const p=before.settings.recommendations;if(p.revision===Number.MAX_SAFE_INTEGER||!Number.isSafeInteger(now)||now<1)throw Error('invalid_recognition_bundle_revision');const rec={revision:p.revision+1,...R.values(b.recommendations)},body={institutionId:root.id,...rec,actor,reason,updatedAtMs:now},sealed=H.validate({...body,digest:digest(body)},root.id,rec.revision);if(p.revision&&!before.previous)tx.create(H.ref(root,p.revision),before.head);tx.create(H.ref(root,rec.revision),sealed);tx.set(S.ref(root),sealed);tx.create(db.collection('foundation_audit').doc(),{institutionId:root.id,actor,action:'recommendation_policy_bundle_restored',before:p,after:rec,reason,createdAt:timestamp()});return {assistant:A.write(tx,db,root,before.settings.assistant,b.assistant,actor,reason,timestamp,'assistant_policy_bundle_restored'),calendarPush:C.write(tx,db,root,before.settings.calendarPush,b.calendarPush,actor,reason,timestamp),recommendations:rec};}
module.exports={names,validate,read,restore};
