'use strict';
const P=require('./plan.cjs'),M=require('./media.cjs'),B=require('../institution-rehearsal-batch/run.cjs'),V=require('../recovery-bundle/verify.cjs'),{guard}=require('../institution-rehearsal/guard.cjs');
function context(o,approval){guard(o);const p=P.prepare(o);if(!p.report.ready||p.report.approval!==approval)throw Error('recovery_rehearsal_bundle_not_approved');return p;}
function args(o,p){return {...o,m:p.verified.manifest,approval:p.batch.approval};}
function unchanged(o,p){if(V.verify({...o,directory:p.root}).bundleDigest!==p.report.bundleDigest)throw Error('recovery_rehearsal_bundle_changed');}
function result(p,db,media){const matches=db.matches===true&&media.status==='verified';return {scope:'academic_media_bundle_rehearsal_result_v1',institutionId:p.report.institutionId,sourceProject:p.report.sourceProject,targetProject:p.report.targetProject,bundleDigest:p.report.bundleDigest,fingerprint:p.report.fingerprint,approval:p.report.approval,records:p.report.records,assets:p.report.assets,verifiedRecords:db.observedRecords,completedBatches:db.completedBatches,totalBatches:db.totalBatches,verifiedAssets:media.verified,mediaStatus:media.status,databaseStatus:db.status,matches,plaintextLocalMedia:true,productionWrites:0};}
async function check(o,approval){const p=context(o,approval),db=await B.check(args(o,p)),media=M.inspect(p);unchanged(o,p);return result(p,db,media);}
async function run(o,approval){if(o.allowPlaintext!==true)throw Error('recovery_rehearsal_plaintext_consent_required');const p=context(o,approval);await B.check(args(o,p)); // reject database conflicts before local writes
 M.restore(p,o.mediaPassword);unchanged(o,p);await B.run(args(o,p));const db=await B.check(args(o,p)),media=M.inspect(p);unchanged(o,p);const report=result(p,db,media);if(!report.matches)throw Error('recovery_rehearsal_bundle_incomplete');return report;}
module.exports={check,run};
