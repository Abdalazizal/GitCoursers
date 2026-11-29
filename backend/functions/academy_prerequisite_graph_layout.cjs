'use strict';
/** Personal arrangement only. No graph layout may mutate academic policy. */
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const Receipt=require('./academy_prerequisite_receipt.cjs');
const Course=require('./academy_course_progress_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
function key(courseId,uid){return 'pgl_'+createHash('sha256')
  .update(JSON.stringify([courseId,uid])).digest('hex').slice(0,48);}
function normalize(points){
  if(!points||typeof points!=='object'||Array.isArray(points)||
    Object.keys(points).length>120)throw Error('invalid_prerequisite_layout');
  const result={};
  for(const [node,v] of Object.entries(points)){
    const parts=node.split(':');
    if(parts.length!==2||!['lesson','unit','course'].includes(parts[0]))
      throw Error('invalid_prerequisite_layout_node');
    L.identifier(parts[1]);
    if(!v||typeof v!=='object'||Array.isArray(v)||
      Object.keys(v).some(k=>!['x','y'].includes(k))||
      !Number.isSafeInteger(v.x)||!Number.isSafeInteger(v.y)||
      v.x<0||v.y<0||v.x>6000||v.y>6000)throw Error('invalid_prerequisite_layout_position');
    result[node]={x:v.x,y:v.y};
  }
  return result;
}
async function run({db,input,auth,serverTimestamp=()=>null}){
  const inst=L.identifier(input.institutionId,L.INST),courseId=L.identifier(input.courseId),
    action=input.action;
  L.member(auth,inst,['teacher','admin']);
  if(!['graphLayoutGet','graphLayoutSave'].includes(action))throw Error('invalid_graph_action');
  const root=db.collection('institutions').doc(inst),id=key(courseId,auth.uid),
    ref=root.collection('academy_prerequisite_graph_layouts').doc(id),
    audit=root.collection('academy_prerequisite_graph_layout_audit');
  return db.runTransaction(async tx=>{
    const anc=await Course.courseAncestry(tx,root,inst,courseId);
    await Cohort.permission(tx,root,anc,auth,action==='graphLayoutSave'?'edit':'view');
    const snap=await tx.get(ref),old=snap.exists?snap.data():null;
    if(old){
      if(old.recordId!==id||old.institutionId!==inst||old.courseId!==courseId||
        old.ownerUid!==auth.uid||!Number.isSafeInteger(old.revision)||old.revision<1)
        throw Error('prerequisite_graph_audit_failed');
      normalize(old.points);
      const receipt=await tx.get(audit.doc(`${id}_r${old.revision}`));
      if(!receipt.exists||receipt.data()?.digest!==Receipt.digest(old)||
        receipt.data()?.revision!==old.revision)throw Error('prerequisite_graph_audit_failed');
    }
    if(action==='graphLayoutGet')return {points:old?.points||{},revision:old?.revision||0,
      visualizationOnly:true,noAccessChanges:true};
    L.revision(input.expectedRevision,old?.revision||0);
    const points=normalize(input.points);
    const next={recordId:id,institutionId:inst,courseId,ownerUid:auth.uid,
      revision:(old?.revision||0)+1,points};
    if(old)tx.set(ref,{...next,createdAt:old.createdAt,updatedAt:serverTimestamp()});
    else tx.create(ref,{...next,createdAt:serverTimestamp(),updatedAt:serverTimestamp()});
    tx.create(audit.doc(`${id}_r${next.revision}`),{recordId:id,revision:next.revision,
      actorUid:auth.uid,digest:Receipt.digest(next),action:'layoutSave',at:serverTimestamp()});
    return {points,revision:next.revision,visualizationOnly:true};
  });
}
module.exports={key,normalize,run};
