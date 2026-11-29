'use strict';
const Logic=require('./academy_learning_hall_insights_logic.cjs');
const {member}=require('./academy_training_assignments_logic.cjs');
async function runInsights({db,auth,input,now=()=>new Date()}){
  const r=Logic.request(input);
  member(auth,r.institutionId,['admin']);
  const root=db.collection('institutions').doc(r.institutionId);
  const posts=db.collectionGroup('items');
  const sessions=root.collection('academy_learning_hall_live_sessions');
  const reports=root.collection('academy_learning_hall_discussion_reports');
  // Server-side aggregation: no student content, UID, private notes, or participant lists returned.
  const queries=[...Logic.STATUS.map(status=>posts.where('institutionId','==',r.institutionId)
    .where('scope','==','moderated_discussion_not_official_evidence')
    .where('status','==',status).count().get()),
    sessions.count().get(),reports.count().get()];
  const snapshots=await Promise.all(queries);
  const counts=Object.fromEntries([...Logic.STATUS,'sessions','reports'].map((key,i)=>[key,snapshots[i].data().count]));
  const stamp=now();if(!(stamp instanceof Date)||!Number.isFinite(stamp.getTime()))throw Error('invalid_server_clock');
  return Logic.result(counts,stamp.toISOString());
}
module.exports={runInsights};
