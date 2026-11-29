'use strict';
const C=require('./academy_discovery_contract.cjs'),E=require('./academy_discovery_enrollment.cjs'),K=require('./academy_discovery_catalog.cjs');
async function run({db,auth,input,verifyActor,enrollment=E,catalog=K}){const p=C.request(auth,input);await verifyActor(auth,p.institutionId);const root=db.collection('institutions').doc(p.institutionId);const result=await db.runTransaction(async tx=>{if(p.action==='cohorts')return enrollment.cohorts(tx,root,auth,p);const cohort=await enrollment.verifiedCohort(tx,root,auth,p.departmentId,p.cohortId);return catalog[p.action](tx,root,auth,p,cohort);});await verifyActor(auth,p.institutionId);return {scope:'own_verified_learning_directory',institutionId:p.institutionId,action:p.action,...result};}
module.exports={run};
