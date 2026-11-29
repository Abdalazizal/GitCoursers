'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const {exact,integer}=require('./academy_enterprise_report_query.cjs');
const C=require('./academy_report_schedule_contract.cjs');
const PAGE=20,WINDOW=10*60000;
function request(auth,v){assertRoot(auth);const keys={preview:[],apply:['cutoffMs','digest','reason'],move:['cutoffMs','digest','reason']}[v?.action];if(!keys||!exact(v,['action','institutionId','days',...keys])||!C.validDays(v.days))throw Error('invalid_report_retention_request');const p={...v,institutionId:C.institution(v.institutionId)};if(p.action==='apply'||p.action==='move'){if(!integer(p.cutoffMs)||typeof p.digest!=='string'||!(/^[0-9a-f]{64}$/.test(p.digest)))throw Error('invalid_report_retention_preview');p.reason=C.reason(p.reason);}return p;}
function cutoff(policy,now){if(!policy.retentionDays)throw Error('report_retention_disabled');return now-policy.retentionDays*C.DAY;}
function verifyCutoff(policy,now,at){const max=cutoff(policy,now);if(at>max||at<max-WINDOW)throw Error('report_retention_preview_expired');}
module.exports={PAGE,WINDOW,request,cutoff,verifyCutoff};
