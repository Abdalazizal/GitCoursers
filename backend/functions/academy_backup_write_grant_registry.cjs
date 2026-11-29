'use strict';
const C=require('./academy_backup_write_grant_contract.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const {exact}=require('./academy_institution_participation_policy.cjs');
const PAGE=25;
function request(auth,input,history=false){
 assertRoot(auth);
 if(!exact(input,history?['institutionId','uid','beforeRevision']:['institutionId','cursor']))throw Error('invalid_backup_grant_registry_request');
 const institutionId=C.inst(input.institutionId);
 if(history){if(input.beforeRevision!==null&&(!Number.isSafeInteger(input.beforeRevision)||input.beforeRevision<1))throw Error('invalid_backup_grant_registry_cursor');return {institutionId,uid:C.uid(input.uid),beforeRevision:input.beforeRevision};}
 return {institutionId,cursor:input.cursor===null?null:C.uid(input.cursor)};
}
function status(row,now){return !row.active?'revoked':C.active(row,now)?'active':row.issuedAtMs>now?'not_yet_active':'expired';}
function clockValue(clock){const now=clock();if(!Number.isSafeInteger(now)||now<1)throw Error('invalid_backup_grant_clock');return now;}
async function directory({db,auth,input,verifyActor,clock=Date.now}){
 const p=request(auth,input);await verifyActor(auth);const root=db.collection('institutions').doc(p.institutionId);
 if(!(await root.get()).exists)throw Error('invalid_backup_grant_institution');
 let query=root.collection('academy_backup_write_grants').orderBy('__name__');if(p.cursor!==null)query=query.startAfter(p.cursor);
 const page=await query.limit(PAGE+1).get(),now=clockValue(clock),docs=page.docs.slice(0,PAGE);
 const items=docs.map(doc=>{const row=C.validate(doc.data(),p.institutionId,C.uid(doc.id));return {uid:row.uid,revision:row.revision,status:status(row,now),expiresAtMs:row.expiresAtMs,issuedAtMs:row.issuedAtMs};});
 await verifyActor(auth);
 return {scope:'backup_write_grant_directory',institutionId:p.institutionId,observedAtMs:now,items,nextCursor:page.docs.length>PAGE?docs.at(-1).id:null};
}
async function history({db,auth,input,verifyActor}){
 const p=request(auth,input,true);await verifyActor(auth);const root=db.collection('institutions').doc(p.institutionId);
 if(!(await root.get()).exists)throw Error('invalid_backup_grant_institution');
 const ref=root.collection('academy_backup_write_grants').doc(p.uid),current=await ref.get();
 const latest=current.exists?C.validate(current.data(),p.institutionId,p.uid):null;
 let query=ref.collection('history').orderBy('revision','desc');if(p.beforeRevision!==null)query=query.startAfter(p.beforeRevision);
 const page=await query.limit(PAGE+1).get();const items=page.docs.slice(0,PAGE).map(doc=>{
  const row=C.validate(doc.data(),p.institutionId,p.uid);
  if(doc.id!==String(row.revision)||!latest||row.revision>latest.revision||p.beforeRevision!==null&&row.revision>=p.beforeRevision||row.revision===latest.revision&&row.digest!==latest.digest)throw Error('invalid_backup_grant_history_record');
  return row;
 });
 const first=Math.min(latest?.revision??0,p.beforeRevision===null?Number.MAX_SAFE_INTEGER:p.beforeRevision-1);
 const expectedCount=Math.min(PAGE,first);
 if(items.length!==expectedCount||items.some((row,index)=>row.revision!==first-index)||(page.docs.length>PAGE)!==(first>PAGE))throw Error('invalid_backup_grant_history_record');
 // Refuse a changed current grant rather than misrepresent a mixed revision view.
 const after=await ref.get();if(after.exists!==current.exists||after.exists&&C.validate(after.data(),p.institutionId,p.uid).digest!==latest.digest)throw Error('backup_write_grant_conflict');
 await verifyActor(auth);
 return {scope:'backup_write_grant_history',institutionId:p.institutionId,uid:p.uid,currentRevision:latest?.revision??0,items,nextCursor:page.docs.length>PAGE?items.at(-1).revision:null};
}
module.exports={PAGE,request,status,clockValue,directory,history};
