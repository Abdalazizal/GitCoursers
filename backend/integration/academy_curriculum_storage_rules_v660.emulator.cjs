'use strict';
const {test,before,after}=require('node:test');
const {readFileSync}=require('node:fs');
const {join}=require('node:path');
const {initializeTestEnvironment,assertFails,assertSucceeds}=require('@firebase/rules-unit-testing');
const {uploadBytes,getBytes,ref,deleteObject}=require('firebase/storage');
const {doc,setDoc,getDoc,deleteDoc}=require('firebase/firestore');
let env;
const project='demo-shca-v660',inst='school_01',uid='teacher_01';
const transfer='AAAAAAAAAAAAAAAAAAAAAAAA';
const path=`academy_curriculum_sync/${inst}/${uid}/snapshots/${transfer}`;
const media='BBBBBBBBBBBBBBBBBBBBBBBB';
const mediaPath=`academy_curriculum_sync/${inst}/${uid}/assets/${media}`;
const bucket=`gs://${project}.appspot.com`;
const hash='a'.repeat(64),bytes=new Uint8Array(100);
const owner=()=>env.authenticatedContext(uid,{email_verified:true,role:'teacher',institutionId:inst});
const foreign=()=>env.authenticatedContext('another',{email_verified:true,role:'teacher',institutionId:inst});
const student=()=>env.authenticatedContext(uid,{email_verified:true,role:'student',institutionId:inst});
before(async()=>{
  if(!process.env.FIRESTORE_EMULATOR_HOST||!process.env.FIREBASE_STORAGE_EMULATOR_HOST)
    throw Error('Requires Firestore and Storage Emulators');
  env=await initializeTestEnvironment({projectId:project,
    storage:{rules:readFileSync(join(__dirname,'../../storage.rules'),'utf8')},
    firestore:{rules:readFileSync(join(__dirname,'../../firestore.rules'),'utf8')}});
  await env.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore();
    for(const [id,kind,objectPath,mime] of [
      [transfer,'snapshot',path,'application/json'],[media,'asset',mediaPath,'application/pdf']]){
      await setDoc(doc(db,`institutions/${inst}/academy_curriculum_storage_transfers/${id}`),{
        transferId:id,kind,status:'reserved',ownerUid:uid,institutionId:inst,
        objectPath,sizeBytes:bytes.length,mimeType:mime,sha256:hash,
        expiresAt:new Date(Date.now()+3600000)});
    }
  });
});
after(async()=>{if(env)await env.cleanup();});
test('new storage metadata is strictly callable-only even for admins',async()=>{
  const cols=['academy_curriculum_storage_heads','academy_curriculum_storage_versions',
    'academy_curriculum_storage_transfers','academy_curriculum_storage_assets',
    'academy_curriculum_storage_quotas','academy_curriculum_ocr_batch_jobs'];
  for(const c of cols){
    const target=doc(owner().firestore(),`institutions/${inst}/${c}/${transfer}`);
    await assertFails(getDoc(target));await assertFails(setDoc(target,{status:'committed'}));
    await assertFails(deleteDoc(target));
  }
});
test('snapshot upload requires server reservation and exact metadata, immutable after create',async()=>{
  const object=ref(owner().storage(bucket),path);
  const meta={contentType:'application/json',customMetadata:{ownerUid:uid,sha256:hash}};
  await assertFails(uploadBytes(ref(foreign().storage(bucket),path),bytes,meta));
  await assertFails(uploadBytes(ref(student().storage(bucket),path),bytes,meta));
  await assertFails(uploadBytes(object,bytes,{...meta,contentType:'text/plain'}));
  await assertFails(uploadBytes(object,bytes,{...meta,customMetadata:{ownerUid:uid,sha256:'b'.repeat(64)}}));
  await assertSucceeds(uploadBytes(object,bytes,meta));
  await assertSucceeds(getBytes(object));
  await assertFails(uploadBytes(object,bytes,meta));
  await assertFails(deleteObject(object));
  await assertFails(getBytes(ref(foreign().storage(bucket),path)));
});
test('media requires finalized server manifest before cross-device read',async()=>{
  const object=ref(owner().storage(bucket),mediaPath);
  const meta={contentType:'application/pdf',customMetadata:{ownerUid:uid,sha256:hash}};
  await assertSucceeds(uploadBytes(object,bytes,meta));
  await assertFails(getBytes(object));
  await env.withSecurityRulesDisabled(async ctx=>{
    await setDoc(doc(ctx.firestore(),`institutions/${inst}/academy_curriculum_storage_assets/${media}`),{
      assetId:media,ownerUid:uid,institutionId:inst,status:'ready'});
  });
  await assertSucceeds(getBytes(object));
  await assertFails(getBytes(ref(foreign().storage(bucket),mediaPath)));
  await assertFails(deleteObject(object));
});
test('OCR output never available through client SDK',async()=>{
  await assertFails(getBytes(ref(owner().storage(bucket),
    `academy_curriculum_ocr_output/${inst}/${uid}/ocrb_AAAAAAAAAAAAAAAAAAA/0.json`)));
});
