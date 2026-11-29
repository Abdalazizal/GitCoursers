'use strict';
const path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),E=require('../institution-recovery/crypto.cjs'),C=require('../institution-media-backup/contract.cjs'),V=require('../recovery-bundle/verify.cjs'),I=require('../recovery-bundle/inspect.cjs'),P=require('./prepare.cjs'),R=require('./report.cjs'),{repack}=require('./media.cjs');
function verify(o){const directory=IO.root(o.destination);IO.exactFiles(directory,['staged_bundle','stage_report.json']);const raw=IO.read(directory,'stage_report.json',16384),report=R.validate(JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(raw)),o.inst,o.source,o.targetProject);
 const actual=V.verify({...o,directory:path.join(directory,'staged_bundle'),source:o.targetProject,password:o.outputPassword,mediaPassword:o.outputMediaPassword});
 if(actual.bundleDigest!==report.bundleDigest||actual.fingerprint!==report.mergedFingerprint||actual.records!==report.records||actual.assets!==report.assets||actual.bytes!==report.bytes)throw Error('recovery_stage_verification_failed');return report;}
function run(o,approval){C.password(o.outputPassword);C.password(o.outputMediaPassword);const p=P.prepare(o);if(!p.preview.ready||approval!==p.preview.approval)throw Error('recovery_stage_not_approved');
 const directory=IO.newDir(p.destination),bundle=IO.newDir(path.join(directory,'staged_bundle'));
 const academic=path.join(bundle,'academic.shcaenc'),media=path.join(bundle,'media');
 IO.write(bundle,'academic.shcaenc',Buffer.from(E.seal(p.manifest,o.outputPassword,o.inst,o.types)));
 repack({from:p.from,to:p.to,inst:o.inst,sourcePassword:o.mediaPassword,targetPassword:o.targetMediaPassword??o.mediaPassword,outputPassword:o.outputMediaPassword,expected:p.entries,destination:media});
 // Bind output to the same verified ciphertexts immediately before acceptance.
 for(const [dir,side,project,password,mediaPassword] of [[p.from,p.source,o.source,o.password,o.mediaPassword],[p.to,p.target,o.targetProject,o.targetPassword??o.password,o.targetMediaPassword??o.mediaPassword]]){
  if(V.verify({...o,directory:dir,source:project,password,mediaPassword}).bundleDigest!==side.summary.bundleDigest)throw Error('recovery_stage_input_changed');
 }
 const inspected=I.inspect({...o,academic,media,source:o.targetProject,password:o.outputPassword,mediaPassword:o.outputMediaPassword});
 if(inspected.summary.fingerprint!==p.preview.mergedFingerprint||inspected.summary.records!==p.preview.records||inspected.summary.assets!==p.preview.assets)throw Error('recovery_stage_output_changed');
 IO.write(bundle,'receipt.json',Buffer.from(JSON.stringify(inspected.receipt,null,2)));
 const actual=V.verify({...o,directory:bundle,source:o.targetProject,password:o.outputPassword,mediaPassword:o.outputMediaPassword});
 const report=R.make(p.preview,actual);IO.write(directory,'stage_report.json',Buffer.from(JSON.stringify(report,null,2)));return verify({...o,destination:directory});
}
module.exports={run,verify};
