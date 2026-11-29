'use strict';
const C=require('./academy_report_delegation_contract.cjs');
const S=require('./academy_report_delegation_store.cjs');
const Q=require('./academy_enterprise_report_query.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
async function manage({db,auth,input,lookupUser,verifyActor,timestamp,now=Date.now()}){assertRoot(auth);C.uid(auth.uid);const p=C.request(input);await verifyActor(auth);if(p.uid===auth.uid)throw Error('invalid_report_delegation_self');if(p.action==='grant'&&!C.eligible(await lookupUser(p.uid),p.uid,p.institutionId))throw Error('report_delegation_target_ineligible');await verifyActor(auth);const grant=p.action==='get'?await S.current(db,p.institutionId,p.uid):await S.change({db,auth,p,now,timestamp});await verifyActor(auth);return {scope:'institution_report_delegation',grant,active:C.active(grant,now)};}
async function access({db,auth,input,verifyActor,clock=Date.now,aggregate}){const range=Q.parseRange(input,clock());L.member(auth,range.institutionId,['admin']);if(auth.token.platformRoot===true)throw Error('permission_denied');C.uid(auth.uid);await verifyActor(auth);const initial=await S.current(db,range.institutionId,auth.uid);if(!C.active(initial,clock()))throw Error('report_delegation_required');if(range.days>initial.maxReportDays)throw Error('report_delegation_period');const result=await aggregate({db,range,allowedGroups:initial.groups});await verifyActor(auth);const final=await S.current(db,range.institutionId,auth.uid);if(!C.active(final,clock())||final.digest!==initial.digest)throw Error('report_delegation_changed');return {...result,delegatedGroups:initial.groups,maxReportDays:initial.maxReportDays};}
module.exports={manage,access};
