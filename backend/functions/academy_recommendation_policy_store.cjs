'use strict';
const C=require('./academy_recommendation_policy_contract.cjs');
const {digest}=require('./academy_report_archive_contract.cjs');
const {exact,integer}=require('./academy_enterprise_report_query.cjs');
const ref=root=>root.collection('academy_recommendation_policy').doc('current');
function decode(s,inst){if(!s.exists)return C.defaults();const r=s.data();if(!exact(r,['institutionId','revision','enabled','dailyStarts','retentionDays','automaticAllowed','actor','reason','updatedAtMs','digest'])||r.institutionId!==inst||!integer(r.revision)||r.revision<1||!integer(r.updatedAtMs)||typeof r.actor!=='string'||!r.actor||typeof r.reason!=='string'||r.reason.length<12||r.reason.length>500)throw Error('invalid_recommendation_policy_record');const {digest:hash,...body}=r;if(digest(body)!==hash)throw Error('invalid_recommendation_policy_digest');return {revision:r.revision,...C.values(r)};}
async function read(db,inst){return decode(await ref(db.collection('institutions').doc(inst)).get(),inst);}
async function inTx(tx,root){return decode(await tx.get(ref(root)),root.id);}
function enabled(p){if(!p.enabled)throw Error('recommendation_policy_paused');}
module.exports={ref,decode,read,inTx,enabled};
