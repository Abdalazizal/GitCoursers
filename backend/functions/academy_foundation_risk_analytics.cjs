'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const G=require('./academy_foundation_governance_policy.cjs');
const SEVERITIES=['low','medium','high','critical'];
const ACTIVE=['open','in_review'];
const scope='whole_register_independent_counts';
const count=async query=>{const n=(await query.count().get()).data().count;if(!Number.isSafeInteger(n)||n<0)throw Error('invalid_risk_count');return n;};
async function analyze({db,auth,input,now=Date.now()}){
 assertRoot(auth);if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).length||!Number.isSafeInteger(now)||now<1)throw Error('invalid_risk_analytics_request');
 const policy=G.fromSnapshot(await G.ref(db).get()),col=db.collection('foundation_incidents');
 const active=col.where('status','in',ACTIVE),risks=active.where('type','==','risk');
 const [activeRisks,overdue]=await Promise.all([count(risks),count(active.where('dueAtMs','>',0).where('dueAtMs','<=',now))]);
 const cells=[];for(const severity of SEVERITIES){
  const row=await Promise.all(Array.from({length:5},(_,i)=>count(risks.where('severity','==',severity).where('likelihood','==',i+1))));
  cells.push(...row.map((n,i)=>({severity,likelihood:i+1,score:G.score({type:'risk',severity,likelihood:i+1},policy),count:n})));
 }
 const evaluated=cells.reduce((sum,c)=>sum+c.count,0),priority=cells.filter(c=>c.score>=policy.riskThreshold).reduce((sum,c)=>sum+c.count,0);
 // Counts use separate aggregation queries, not one transaction/snapshot. Never
 // report a negative unevaluated total if concurrent updates are detected.
 return {scope,generatedAtMs:now,policyRevision:policy.revision,riskThreshold:policy.riskThreshold,activeRisks,overdue,evaluated,priority,unevaluated:evaluated<=activeRisks?activeRisks-evaluated:null,countsMayReflectConcurrentChanges:true,cells};
}
module.exports={analyze,scope};
