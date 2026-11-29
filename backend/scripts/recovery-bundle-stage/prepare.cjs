'use strict';
const P=require('../recovery-replica/paths.cjs'),V=require('../recovery-bundle/verify.cjs'),M=require('../institution-recovery/manifest.cjs'),C=require('../recovery-bundle-migration/compare.cjs'),X=require('../recovery-bundle-migration/plan.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs'),L=require('./location.cjs');
function prepare(o){
 const {from,to}=P.roots(o.directory,o.targetDirectory),destination=L.destination(o.destination,[from,to]);
 const source=V.verifyContent({...o,directory:from}),target=V.verifyContent({...o,directory:to,source:o.targetProject,password:o.targetPassword??o.password,mediaPassword:o.targetMediaPassword??o.mediaPassword});
 const plan=X.fromVerified({source,target,inst:o.inst,types:o.types});
 const manifest=M.make(o.targetProject,o.inst,C.records(source.manifest.records,target.manifest.records).union,o.types);
 const entries=C.media(source.entries,target.entries).union;
 const fingerprint=M.validate(manifest,o.inst,o.types).fingerprint;
 const preview={scope:'academic_media_bundle_stage_preview_v1',institutionId:o.inst,sourceProject:o.source,targetProject:o.targetProject,migrationDigest:plan.planDigest,sourceDigest:plan.sourceDigest,targetDigest:plan.targetDigest,mergedFingerprint:fingerprint,records:manifest.records.length,assets:entries.length,ready:plan.readyForOfflineReview,productionApproved:false,remoteWrites:0,deleted:0};
 const approval=digest({preview,from,to,destination});
 return {preview:{...preview,approval},from,to,destination,source,target,manifest,entries};
}
function preview(o){return prepare(o).preview;}
module.exports={prepare,preview};
