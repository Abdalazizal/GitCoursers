'use strict';
const C=require('./academy_backfill_cleanup_contract.cjs'),S=require('./academy_backfill_cleanup_store.cjs');
async function run({db,auth,input,verifyActor,clock=Date.now,timestamp}){const p=C.request(auth,input);await verifyActor(auth);const root=db.collection('institutions').doc(p.institutionId);if(!(await root.get()).exists)throw Error('invalid_backfill_cleanup_institution');const at=clock();if(!Number.isSafeInteger(at)||at<C.GRACE)throw Error('invalid_backfill_cleanup_clock');const result=await (p.action==='preview'?S.preview({db,root,p,at}):S.remove({db,root,p,at,auth,timestamp}));await verifyActor(auth);return {scope:'institution_backfill_plan_cleanup',institutionId:root.id,...result};}
module.exports={run};
