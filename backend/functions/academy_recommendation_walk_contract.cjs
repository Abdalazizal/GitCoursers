'use strict';
const D=require('./academy_discovery_contract.cjs'),L=require('./academy_training_assignments_logic.cjs');
const {exact,integer}=require('./academy_enterprise_report_query.cjs');
const TTL=86400000,MAX_STEPS=5000;
const jobId=v=>{if(typeof v!=='string'||!/^j_[a-f0-9]{32}$/.test(v))throw Error('invalid_walk_id');return v;};
function request(auth,v){const fields={get:[],start:['jobId','expectedRevision'],step:['jobId','expectedRevision'],cancel:['jobId','expectedRevision']}[v?.action];if(!Array.isArray(fields)||!exact(v,['action','institutionId',...fields]))throw Error('invalid_walk_request');const institutionId=D.id(v.institutionId,L.INST);L.member(auth,institutionId,['student']);const p={...v,institutionId};if(p.action!=='get'){if(!integer(p.expectedRevision))throw Error('invalid_walk_revision');if(p.action==='start'&&p.jobId===null){if(p.expectedRevision!==0)throw Error('invalid_walk_revision');}else jobId(p.jobId);}return p;}
module.exports={TTL,MAX_STEPS,jobId,request};
