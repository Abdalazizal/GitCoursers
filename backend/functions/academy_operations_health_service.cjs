'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const C=require('./academy_report_delegation_contract.cjs');
const Q=require('./academy_enterprise_report_query.cjs');
const {DOMAINS}=require('./academy_operations_health_catalog.cjs');
async function domain(root,spec){
 const col=root.collection(spec.collection);
 const values=await Q.counts({total:col,...Q.statusQueries(col,spec.states)});
 const partition=Q.partition(values.total,spec.states.map(s=>values[s]));
 return {status:partition.inconsistent||partition.unclassified!==0?'inconsistent':'available',total:values.total,states:Object.fromEntries(spec.states.map(s=>[s,values[s]])),unclassified:partition.unclassified,attention:partition.inconsistent||partition.unclassified!==0?null:spec.attention.reduce((n,s)=>n+values[s],0)};
}
async function run({db,auth,input,verifyActor,clock=Date.now,delegated=false}){
 if(!delegated)assertRoot(auth);if(!Q.exact(input,['institutionId']))throw Error('invalid_operations_health_request');const inst=C.inst(input.institutionId),root=db.collection('institutions').doc(inst);
 const S=require('./academy_report_delegation_store.cjs');
 if(delegated){require('./academy_training_assignments_logic.cjs').member(auth,inst,['admin']);C.uid(auth.uid);if(auth.token.platformRoot===true)throw Error('permission_denied');}
 await verifyActor(auth);
 const grant=delegated?await S.current(db,inst,auth.uid):null;
 if(delegated&&(!C.active(grant,clock())||!grant.healthGroups?.length))throw Error('health_delegation_required');
 if(!(await root.get()).exists)throw Error('invalid_operations_health_institution');
 const observedAtMs=clock();if(!Number.isSafeInteger(observedAtMs)||observedAtMs<=0)throw Error('invalid_operations_health_clock');
 const groups=Object.fromEntries(await Promise.all(Object.entries(DOMAINS).map(async([k,s])=>{if(delegated&&!grant.healthGroups.includes(k))return [k,{status:'unavailable'}];try{return [k,await domain(root,s)];}catch(_){return [k,{status:'unavailable'}];}})));
 await verifyActor(auth);if(delegated){const current=await S.current(db,inst,auth.uid);if(!C.active(current,clock())||current.digest!==grant.digest)throw Error('health_delegation_changed');}return {scope:'institution_operations_health_stored_counts',institutionId:inst,observedAtMs,groups,partial:Object.values(groups).some(g=>g.status!=='available')};
}
module.exports={run,domain};
