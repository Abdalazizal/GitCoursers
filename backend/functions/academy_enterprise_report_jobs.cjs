'use strict';
const Q=require('./academy_enterprise_report_query.cjs');
const J=require('./academy_wallet_audit_jobs.cjs');
const STATES=['running','complete','cancelled','stale','repaired','invalid'];
async function report(root,range){const col=root.collection('academy_wallet_audit_jobs'),running=col.where('status','==','running');const values=await Q.counts({total:col,...Q.statusQueries(col,STATES),automatic:running.where('automatic','==',true),pastDeadline:running.where('startedAtMs','<=',range.toMs-J.TTL).where('startedAtMs','>',0)});const p=Q.partition(values.total,STATES.map(s=>values[s]));return {values:{...values,unclassified:p.unclassified},inconsistent:p.inconsistent||values.automatic>values.running||values.pastDeadline>values.running};}
module.exports={report,STATES};
