'use strict';
const V=require('../recovery-bundle/verify.cjs'),B=require('../institution-rehearsal-batch/plan.cjs'),M=require('../institution-recovery/manifest.cjs'),L=require('./location.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
function prepare(o){M.project(o.target);if(!/^demo-shca-[a-z0-9-]+$/.test(o.target)||o.target===o.source)throw Error('recovery_rehearsal_not_isolated');const {root,dest}=L.location(o.directory,o.mediaDestination),verified=V.verifyContent({...o,directory:root}),batch=B.build(verified.manifest,o.inst,o.types).report;
 const report={scope:'academic_media_bundle_rehearsal_preview_v1',institutionId:o.inst,sourceProject:o.source,targetProject:o.target,bundleDigest:verified.summary.bundleDigest,fingerprint:verified.summary.fingerprint,records:batch.records,assets:verified.summary.assets,batches:batch.batches.length,issues:batch.issues,blocked:batch.blocked,invalidValues:batch.invalidValues,ready:batch.canRehearse,plaintextLocalMedia:true,productionWrites:0};
 return {report:{...report,approval:digest({report,root,dest,batch:batch.approval})},verified,batch,root,dest};}
function preview(o){return prepare(o).report;}
module.exports={prepare,preview};
