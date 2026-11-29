'use strict';
const Q=require('./academy_enterprise_report_query.cjs');
const {APPROVAL_TTL}=require('./academy_award_revocation_workflow.cjs');
const STATES=['pending','approved','rejected','cancelled','expired'];
async function report(root,range){const col=root.collection('academy_award_revocation_requests');const values=await Q.counts({total:col,...Q.statusQueries(col,STATES),pastDeadline:col.where('status','==','pending').where('requestedAtMs','<=',range.toMs-APPROVAL_TTL).where('requestedAtMs','>',0),requestedInRange:Q.within(col,'requestedAtMs',range)});const p=Q.partition(values.total,STATES.map(s=>values[s]));return {values:{...values,unclassified:p.unclassified},inconsistent:p.inconsistent||values.pastDeadline>values.pending||values.requestedInRange>values.total};}
module.exports={report};
