'use strict';
const C=require('./academy_report_delegation_contract.cjs');
const S=require('./academy_report_delegation_store.cjs');
const {exact}=require('./academy_enterprise_report_query.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const PAGE=20;
function request(auth,input){assertRoot(auth);if(!exact(input,['institutionId','uid','beforeRevision'])||input.beforeRevision!==null&&(!Number.isSafeInteger(input.beforeRevision)||input.beforeRevision<1))throw Error('invalid_delegation_history_request');return {institutionId:C.inst(input.institutionId),uid:C.uid(input.uid),beforeRevision:input.beforeRevision};}
async function run({db,auth,input,verifyActor}){const p=request(auth,input);await verifyActor(auth);const current=await S.current(db,p.institutionId,p.uid);let q=S.ref(db,p.institutionId,p.uid).collection('revisions').orderBy('revision','desc');if(p.beforeRevision!==null)q=q.startAfter(p.beforeRevision);const page=await q.limit(PAGE+1).get();const items=page.docs.slice(0,PAGE).map(d=>{const r=C.validate(d.data(),p.institutionId,p.uid);if(String(r.revision)!==d.id||!current||r.revision>current.revision||p.beforeRevision!==null&&r.revision>=p.beforeRevision)throw Error('invalid_delegation_history_record');return r;});await verifyActor(auth);return {scope:'institution_report_delegation_history',institutionId:p.institutionId,uid:p.uid,items,nextCursor:page.docs.length>PAGE?items.at(-1).revision:null};}
module.exports={request,run,PAGE};
