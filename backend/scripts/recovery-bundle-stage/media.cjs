'use strict';
const path=require('node:path'),{randomBytes}=require('node:crypto'),A=require('../institution-media-backup/archive.cjs'),C=require('../institution-media-backup/contract.cjs'),E=require('../institution-media-backup/crypto.cjs'),IO=require('../institution-media-backup/io.cjs');
const key=r=>`${r.lessonId}/${r.id}`;
// Re-encrypt one asset at a time, never materialize a plaintext file.
function repack({from,to,inst,sourcePassword,targetPassword,outputPassword,expected,destination}){
 return A.withArchive(path.join(from,'media'),inst,sourcePassword,(src,sk,sm)=>A.withArchive(path.join(to,'media'),inst,targetPassword,(dst,tk,tm)=>{
  const index=new Map(sm.entries.map(e=>[key(e),{entry:e,dir:src,key:sk}]));
  for(const e of tm.entries)index.set(key(e),{entry:e,dir:dst,key:tk});
  if(index.size!==expected.length)throw Error('recovery_stage_media_changed');
  const selected=expected.map(e=>{const row=index.get(key(e));if(!row||row.entry.sha256!==e.sha256||row.entry.sizeBytes!==e.sizeBytes)throw Error('recovery_stage_media_changed');return row;}).sort((a,b)=>a.entry.id.localeCompare(b.entry.id,'en')||a.entry.lessonId.localeCompare(b.entry.lessonId,'en'));
  const entries=selected.map((row,i)=>({...row.entry,file:`asset_${String(i+1).padStart(4,'0')}.enc`}));
  const manifest={format:C.FORMAT,institutionId:inst,entries};C.manifest(manifest,inst);
  const salt=randomBytes(E.SALT_BYTES),outKey=E.derive(outputPassword,salt);
  try{const out=IO.newDir(destination);IO.write(out,'salt.bin',salt);
   for(const [i,row] of selected.entries()){
    const plain=A.verified(row.dir,row.key,inst,row.entry);
    try{IO.write(out,entries[i].file,E.seal(outKey,plain,C.aad(inst,entries[i])));const check=A.verified(out,outKey,inst,entries[i]);check.fill(0);}finally{plain.fill(0);}
   }
   const raw=Buffer.from(JSON.stringify(manifest));try{if(raw.length>C.MAX_MANIFEST)throw Error('recovery_stage_manifest_limit');IO.write(out,'manifest.enc',E.seal(outKey,raw,A.manifestAad(inst)));}finally{raw.fill(0);}
   A.readManifest(out,outKey,inst);return entries.length;
  }finally{outKey.fill(0);}
 }));
}
module.exports={repack};
