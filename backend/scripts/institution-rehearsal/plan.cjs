'use strict';
const M=require('../institution-recovery/manifest.cjs'),P=require('../institution-recovery/metadata.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs'),{graph}=require('../../functions/institution_migration_plan/dependencies.cjs'),{order}=require('../../functions/institution_migration_plan/order.cjs'),{sections}=require('../../functions/institution_readiness/registry.cjs'),V=require('./firestore-values.cjs');
const MAX_RECORDS=200,MAX_BYTES=3*1024*1024;
function plan(m,inst,types){const s=M.validate(m,inst,types),p=P.project(m,inst,types);let blocked=0;try{blocked=order(graph(p.data)).blocked.length;}catch{blocked=1;}
 const limits=s.records>MAX_RECORDS||s.encodedBytes>MAX_BYTES;let invalidValues=0;for(const r of m.records){try{V.decode(r,types);}catch{invalidValues++;}}
 const report={scope:'emulator_rehearsal_only',institutionId:inst,sourceProject:m.sourceProject,fingerprint:s.fingerprint,counts:s.counts,records:s.records,encodedBytes:s.encodedBytes,issues:p.summary.issueCount,blocked,invalidValues,limitsExceeded:limits,maxRecords:MAX_RECORDS,maxBytes:MAX_BYTES,canRehearse:s.records>0&&!limits&&!invalidValues&&!blocked&&p.summary.ready,productionWrites:0};
 return {...report,approval:digest(report)};
}
module.exports={plan,MAX_RECORDS,MAX_BYTES};
