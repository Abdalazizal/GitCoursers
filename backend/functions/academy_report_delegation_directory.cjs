'use strict';
const C=require('./academy_report_delegation_contract.cjs');
const Q=require('./academy_enterprise_report_query.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const PAGE=20;
function request(auth,input){assertRoot(auth);if(!Q.exact(input,['institutionId','cursor']))throw Error('invalid_delegation_directory_request');return {institutionId:C.inst(input.institutionId),cursor:input.cursor===null?null:C.uid(input.cursor)};}
async function run({db,auth,input,verifyActor,clock=Date.now}){const p=request(auth,input);await verifyActor(auth);const root=db.collection('institutions').doc(p.institutionId);if(!(await root.get()).exists)throw Error('invalid_delegation_directory_institution');let q=root.collection('academy_report_delegations').orderBy('__name__');if(p.cursor!==null)q=q.startAfter(p.cursor);const page=await q.limit(PAGE+1).get();const at=clock();const docs=page.docs.slice(0,PAGE);const items=docs.map(d=>{C.uid(d.id);const r=C.validate(d.data(),p.institutionId,d.id);return {uid:r.uid,revision:r.revision,status:!r.active?'revoked':C.active(r,at)?'active':'inactive_at_read',expiresAtMs:r.expiresAtMs,groups:r.groups,maxReportDays:r.maxReportDays,archiveRead:r.archiveRead===true,healthGroups:r.healthGroups??[]};});await verifyActor(auth);return {scope:'institution_report_delegation_directory',institutionId:p.institutionId,observedAtMs:at,items,nextCursor:page.docs.length>PAGE?docs.at(-1).id:null};}
module.exports={request,run,PAGE};
