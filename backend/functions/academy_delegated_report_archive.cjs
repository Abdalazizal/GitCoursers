'use strict';
const C=require('./academy_report_delegation_contract.cjs');
const S=require('./academy_report_delegation_store.cjs');
const A=require('./academy_report_archive_contract.cjs');
const Store=require('./academy_report_archive_store.cjs');
const D=require('./academy_report_archive_compare.cjs');
const {exact}=require('./academy_enterprise_report_query.cjs');
const L=require('./academy_training_assignments_logic.cjs');
function request(auth,input){
 const fields={list:['days','cursor'],get:['id'],compare:['beforeId','afterId'],permissions:[]};
 if(!input||typeof input.action!=='string'||!Object.hasOwn(fields,input.action)||!exact(input,['institutionId','action',...fields[input.action]]))throw Error('invalid_delegated_archive_request');
 const p={...input,institutionId:C.inst(input.institutionId)};
 L.member(auth,p.institutionId,['admin']);C.uid(auth.uid);
 if(auth.token.platformRoot===true)throw Error('permission_denied');
 if(p.action==='list'){if(![7,30,90].includes(p.days))throw Error('invalid_delegated_archive_period');if(p.cursor!==null)A.snapshotId(p.cursor);}
 if(p.action==='get')A.snapshotId(p.id);
 if(p.action==='compare'){A.snapshotId(p.beforeId);A.snapshotId(p.afterId);if(p.beforeId===p.afterId)throw Error('invalid_delegated_archive_compare');}
 return p;
}
function restrictGroups(value,allowed){const groups=Object.fromEntries(Object.keys(A.METRICS).map(k=>[k,allowed.includes(k)?value.groups[k]:{status:'unavailable'}]));return {...value,groups,partial:Object.values(groups).some(g=>g.status!=='available'||g.inconsistent===true)};}
function checkPeriod(days,grant){if(days>grant.maxReportDays)throw Error('report_delegation_period');}
// Do not expose original digest, reason or actor. A view digest covers only
// the redacted payload, and is not the archive's original integrity proof.
function view(row,grant){checkPeriod(row.days,grant);const report=restrictGroups(row.report,grant.groups);const body={schema:1,id:row.id,institutionId:row.institutionId,days:row.days,createdAtMs:row.createdAtMs,reason:'عرض مفوض محدود',report};return {...body,digest:A.digest(body)};}
async function run({db,auth,input,verifyActor,clock=Date.now,archive=Store}){
 const p=request(auth,input);await verifyActor(auth);const grant=await S.current(db,p.institutionId,auth.uid);
 if(!C.active(grant,clock()))throw Error('report_delegation_required');
 const root=db.collection('institutions').doc(p.institutionId);let result;
 if(p.action==='permissions')result={groups:grant.groups,maxReportDays:grant.maxReportDays,archiveRead:grant.archiveRead===true,healthGroups:grant.healthGroups??[],expiresAtMs:grant.expiresAtMs};
 else {
  if(grant.archiveRead!==true)throw Error('report_archive_delegation_required');
  if(p.action==='list'){
   checkPeriod(p.days,grant);const raw=await archive.list(root,p);
   // The list returns original metadata. Read each snapshot and build a
   // filtered entry; reject if removed or changed between reads.
   const items=await Promise.all(raw.items.map(async e=>{const row=await archive.get(root,e.id);if(row.digest!==e.digest)throw Error('report_archive_changed');const v=view(row,grant);return {id:v.id,days:v.days,createdAtMs:v.createdAtMs,toMs:v.report.toMs,partial:v.report.partial,reason:v.reason,digest:v.digest};}));
   result={items,nextCursor:raw.nextCursor};
  }else if(p.action==='get')result={snapshot:view(await archive.get(root,p.id),grant)};
  else {const before=await archive.get(root,p.beforeId),after=await archive.get(root,p.afterId);checkPeriod(before.days,grant);checkPeriod(after.days,grant);result={comparison:restrictGroups(D.compare(before,after),grant.groups)};}
 }
 await verifyActor(auth);const current=await S.current(db,p.institutionId,auth.uid);
 if(!C.active(current,clock())||current.digest!==grant.digest)throw Error('report_delegation_changed');
 return {scope:'institution_delegated_report_archive',institutionId:p.institutionId,...result};
}
module.exports={request,restrictGroups,view,run};
