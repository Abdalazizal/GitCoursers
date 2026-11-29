'use strict';
const V=require('../recovery-bundle/verify.cjs'),P=require('../recovery-replica/paths.cjs'),C=require('./compare.cjs'),D=require('./dependencies.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
const M=require('../institution-recovery/manifest.cjs'),B=require('../institution-recovery/media-match.cjs');
function fromVerified({source,target,inst,types}){
 const a=M.validate(source.manifest,inst,types),b=M.validate(target.manifest,inst,types);
 for(const [side,s] of [[source,a],[target,b]])if(side.summary.fingerprint!==s.fingerprint||side.summary.sourceProject!==s.sourceProject||side.summary.records!==s.records||side.summary.assets!==side.entries.length||!B.match({manifest:side.manifest,inst,types,entries:side.entries}).consistent)throw Error('recovery_bundle_migration_scope');
 const records=C.records(source.manifest.records,target.manifest.records),media=C.media(source.entries,target.entries);
 const dependencies=D.assess({records:records.union,entries:media.union,inst,project:b.sourceProject,types});
 const ready=records.counts.conflict===0&&media.counts.conflict===0&&dependencies.ready;
 const report={scope:'academic_media_bundle_migration_preview_v1',institutionId:inst,sourceProject:a.sourceProject,targetProject:b.sourceProject,sourceDigest:source.summary.bundleDigest,targetDigest:target.summary.bundleDigest,sourceFingerprint:a.fingerprint,targetFingerprint:b.fingerprint,records:records.counts,sections:records.breakdown,media:media.counts,dependencies,readyForOfflineReview:ready,productionApproved:false,remoteWrites:0,deleted:0};
 return {...report,planDigest:digest(report)};
}
function preview(o){const {from,to}=P.roots(o.directory,o.targetDirectory);const source=V.verifyContent({...o,directory:from}),target=V.verifyContent({...o,source:o.targetProject,directory:to,password:o.targetPassword??o.password,mediaPassword:o.targetMediaPassword??o.mediaPassword});return fromVerified({source,target,inst:o.inst,types:o.types});}
module.exports={preview,fromVerified};
