'use strict';
const R=require('./academy_learning_delivery_record.cjs');
const P=require('./academy_learning_delivery_policy.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
async function run({db,auth,input,now=Date.now}){assertRoot(auth);if(!P.exact(input,['institutionId']))throw Error('invalid_learning_delivery_report');const inst=L.identifier(input.institutionId,L.INST),root=db.collection('institutions').doc(inst),col=R.jobs(root),at=now();async function count(q){const n=(await q.count().get()).data().count;if(!Number.isSafeInteger(n)||n<0)throw Error('learning_delivery_count_invalid');return n;}const channels={};await Promise.all(R.CHANNELS.map(async channel=>{const q=col.where('channel','==',channel),statuses=[...R.ACTIVE,...R.TERMINAL];const [total,...counts]=await Promise.all([count(q),...statuses.map(s=>count(q.where('status','==',s)))]);channels[channel]={total,states:Object.fromEntries(statuses.map((s,i)=>[s,counts[i]])),consistent:counts.reduce((a,b)=>a+b,0)===total};}));return {scope:'institution_learning_delivery_aggregate_only',institutionId:inst,observedAtMs:at,channels};}
module.exports={run};
