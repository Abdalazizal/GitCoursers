'use strict';
const {weekStart}=require('./academy_recognition_catalog.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
function expired(row,cutoff){return Number.isSafeInteger(row?.week)&&row.week>=0&&row.week<cutoff;}
async function removeExpired({db,ref,cutoff}){return db.runTransaction(async tx=>{const s=await tx.get(ref);if(!s.exists||!expired(s.data(),cutoff))return false;tx.delete(ref);return true;});}
async function sweep({db,now=Date.now(),institutionId=null,limit=200}){
 if(!Number.isSafeInteger(now)||now<3*86400000||!Number.isSafeInteger(limit)||limit<1||limit>200)throw Error('invalid_recognition_cleanup');
 const cutoff=weekStart(now),q=institutionId?db.collection('institutions').doc(L.identifier(institutionId,L.INST)).collection('academy_recognition_board'):db.collectionGroup('academy_recognition_board');
 const page=await q.where('week','<',cutoff).orderBy('week').limit(limit).get();let deleted=0,failed=0;
 for(const doc of page.docs){const parts=doc.ref.path.split('/');if(parts.length!==4||parts[0]!=='institutions'||parts[2]!=='academy_recognition_board'||(institutionId&&parts[1]!==institutionId)){failed++;continue;}try{if(await removeExpired({db,ref:doc.ref,cutoff}))deleted++;}catch(_){failed++;}}
 return {scanned:page.size,deleted,failed,mayHaveMore:page.size===limit,cutoff};
}
async function manual({db,auth,input}){assertRoot(auth);if(!input||Object.keys(input).length!==1||!Object.hasOwn(input,'institutionId'))throw Error('invalid_recognition_cleanup');return sweep({db,institutionId:L.identifier(input.institutionId,L.INST)});}
module.exports={expired,removeExpired,sweep,manual};
