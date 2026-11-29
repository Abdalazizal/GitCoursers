'use strict';
const L=require('./institution_visual_profile_logic.cjs');
async function read({ref,authorize}){const snap=await ref.get();await authorize();return L.current(snap.data());}
async function mutate({db,ref,data,authorize,timestamp,restore=false}){
 return db.runTransaction(async tx=>{
  await authorize();
  const snap=await tx.get(ref);let plan;
  if(restore){if(!L.exact(data,['expectedRevision','historyRevision'])||L.revision(data.historyRevision)<1)throw Error('invalid');const old=await tx.get(ref.collection('history').doc(String(data.historyRevision)));plan=L.restore(snap.data(),old.data(),data);}
  else plan=L.prepare(snap.data(),data);
  await authorize();
  if(plan.changed){if(snap.exists){const old=L.checked(snap.data());tx.create(ref.collection('history').doc(String(old.revision)),{...old,archivedAt:timestamp()});}tx.set(ref,{...plan.row,updatedAt:timestamp()});}
  return plan.row;
 });
}
async function history({ref,authorize,data}){
 const input=data??{beforeRevision:null};if(!L.exact(input,['beforeRevision'])||(input.beforeRevision!==null&&L.revision(input.beforeRevision)<1))throw Error('invalid');
 let query=ref.collection('history').orderBy('revision','desc');if(input.beforeRevision!==null)query=query.startAfter(input.beforeRevision);
 const result=await query.limit(21).get(),rows=result.docs.map(d=>{const row=L.checked(d.data());if(String(row.revision)!==d.id)throw Error('corrupt');return row;});
 const items=rows.slice(0,20);await authorize();return {items,nextCursor:rows.length>20?items.at(-1).revision:null};
}
module.exports={read,mutate,history};
