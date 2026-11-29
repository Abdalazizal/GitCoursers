'use strict';
// Storage emulator only: no actual cloud data or accounts.
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {initializeTestEnvironment,assertFails,assertSucceeds}=
  require('@firebase/rules-unit-testing');
const {ref,uploadBytes,getBytes,deleteObject}=require('firebase/storage');
const {doc,setDoc}=require('firebase/firestore');
let env;
before(async()=>{
  env=await initializeTestEnvironment({projectId:'demo-shca-rules',
    storage:{rules:fs.readFileSync('storage.rules','utf8')},
    firestore:{rules:fs.readFileSync('firestore.rules','utf8')}});
});
after(async()=>{if(env) await env.cleanup();});
const ctx=(uid,verified=true)=>env.authenticatedContext(uid,
  {email_verified:verified});
const bucket='gs://demo-shca-rules.appspot.com';
const id='m_0123456789ABCDEFGHIJKL';
const path=`studio_media/student1/${id}`;
const bytes=new Uint8Array(48);
const meta={contentType:'image/png',customMetadata:{
  ownerUid:'student1',sha256:'a'.repeat(64)}};
test('verified owner can upload and read owned asset',async()=>{
  const object=ref(ctx('student1').storage(bucket),path);
  await assertSucceeds(uploadBytes(object,bytes,meta));
  await assertSucceeds(getBytes(object));
});
test('another user cannot read or erase asset',async()=>{
  const object=ref(ctx('student2').storage(bucket),path);
  await assertFails(getBytes(object));
  await assertFails(deleteObject(object));
});
test('unverified owner cannot read asset',async()=>{
  await assertFails(getBytes(ref(ctx('student1',false).storage(bucket),path)));
});
test('invalid MIME cannot be uploaded',async()=>{
  const other='m_ABCDEFGHIJKLMNOPQRSTUV';
  await assertFails(uploadBytes(ref(ctx('student1').storage(bucket),
    `studio_media/student1/${other}`),bytes,
    {...meta,contentType:'text/html'}));
});
test('asset from another user path cannot be uploaded',async()=>{
  const other='m_ABCDEFGHIJKLMNOPQRSTUV';
  await assertFails(uploadBytes(ref(ctx('student2').storage(bucket),
    `studio_media/student1/${other}`),bytes,meta));
});
test('existing media object cannot be overwritten',async()=>{
  await assertFails(uploadBytes(ref(ctx('student1').storage(bucket),path),bytes,meta));
});

const lessonAssetId='a_0123456789ABCDEFGHIJKL';
const attachmentPath=`academy_lesson_assets/school1/lesson_published/${lessonAssetId}`;
const attachmentBytes=new Uint8Array(48);
const attachmentMeta={contentType:'application/pdf',customMetadata:{
  ownerUid:'teacher1',sha256:'a'.repeat(64)}};
const member=(uid,role,institution='school1',verified=true)=>
  env.authenticatedContext(uid,{role,institutionId:institution,email_verified:verified});
const assetDoc=`institutions/school1/academy_lesson_assets/${lessonAssetId}`;
const lessonDoc='institutions/school1/academy_catalog/lesson_published';
async function seedAsset(status='reserved',lessonStatus='published'){
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),lessonDoc),{
      institutionId:'school1',recordId:'lesson_published',type:'lesson',
      status:lessonStatus});
    await setDoc(doc(trusted.firestore(),assetDoc),{
      institutionId:'school1',recordId:lessonAssetId,
      lessonId:'lesson_published',ownerUid:'teacher1',
      mimeType:'application/pdf',sizeBytes:48,sha256:'a'.repeat(64),
      status,revision:status==='reserved'?1:3});
  });
}
test('only verified file owner with server reservation may create a bounded object',async()=>{
  await seedAsset();
  await assertFails(uploadBytes(ref(member('student1','student').storage(bucket),
    attachmentPath),attachmentBytes,attachmentMeta));
  await assertFails(uploadBytes(ref(member('teacher2','teacher').storage(bucket),
    attachmentPath),attachmentBytes,attachmentMeta));
  await assertFails(uploadBytes(ref(member('teacher1','teacher','other').storage(bucket),
    attachmentPath),attachmentBytes,attachmentMeta));
  await assertFails(uploadBytes(ref(member('teacher1','teacher','school1',false).storage(bucket),
    attachmentPath),attachmentBytes,attachmentMeta));
  await assertFails(uploadBytes(ref(member('teacher1','teacher').storage(bucket),
    attachmentPath),attachmentBytes,{...attachmentMeta,contentType:'text/html'}));
  await assertFails(uploadBytes(ref(member('teacher1','teacher').storage(bucket),
    attachmentPath),attachmentBytes,{...attachmentMeta,customMetadata:{
      ownerUid:'teacher1',sha256:'b'.repeat(64)}}));
  await assertSucceeds(uploadBytes(ref(member('teacher1','teacher').storage(bucket),
    attachmentPath),attachmentBytes,attachmentMeta));
});
test('published lesson attachment requires verified callable for students; staff can read',async()=>{
  await assertFails(getBytes(ref(member('student1','student').storage(bucket),attachmentPath)));
  await assertFails(getBytes(ref(member('teacher1','teacher').storage(bucket),attachmentPath)));
  await seedAsset('published');
  await assertFails(getBytes(ref(member('student1','student').storage(bucket),attachmentPath)));
  await assertSucceeds(getBytes(ref(member('admin1','admin').storage(bucket),attachmentPath)));
  await assertFails(getBytes(ref(member('outsider','student','school2').storage(bucket),attachmentPath)));
  await assertFails(getBytes(ref(member('student1','student','school1',false).storage(bucket),attachmentPath)));
});
test('draft lesson, revoked asset, updates, deletes and list are always protected',async()=>{
  await seedAsset('published','draft');
  await assertFails(getBytes(ref(member('student1','student').storage(bucket),attachmentPath)));
  await seedAsset('revoked','published');
  await assertFails(getBytes(ref(member('admin1','admin').storage(bucket),attachmentPath)));
  await assertFails(uploadBytes(ref(member('teacher1','teacher').storage(bucket),
    attachmentPath),attachmentBytes,attachmentMeta));
  await assertFails(deleteObject(ref(member('admin1','admin').storage(bucket),attachmentPath)));
});

test('published file inside hidden unit is withheld from students, staff can review',async()=>{
  await seedAsset('published','published');
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),lessonDoc),{
      institutionId:'school1',recordId:'lesson_published',type:'lesson',
      status:'published',unitGate:{mode:'hidden'}});
  });
  await assertFails(getBytes(ref(member('student1','student').storage(bucket),attachmentPath)));
  await assertSucceeds(getBytes(ref(member('teacher1','teacher').storage(bucket),attachmentPath)));
});

const evidenceId='ev_0123456789ABCDEFGHIJKL';
const evidencePath=`academy_competency_evidence/school1/${evidenceId}`;
const evidenceDoc=`institutions/school1/academy_competency_evidence/${evidenceId}`;
const evidenceBytes=new Uint8Array(72);
const evidenceMeta={contentType:'application/pdf',customMetadata:{
  ownerUid:'student1',sha256:'b'.repeat(64)}};
test('V6.49 student evidence can only be created by its reserved verified owner',async()=>{
  await env.withSecurityRulesDisabled(async trusted=>{
    await setDoc(doc(trusted.firestore(),evidenceDoc),{
      recordId:evidenceId,institutionId:'school1',studentUid:'student1',
      status:'reserved',sizeBytes:72,mimeType:'application/pdf',sha256:'b'.repeat(64)});
  });
  await assertFails(uploadBytes(ref(member('student2','student').storage(bucket),
    evidencePath),evidenceBytes,evidenceMeta));
  await assertFails(uploadBytes(ref(member('student1','teacher').storage(bucket),
    evidencePath),evidenceBytes,evidenceMeta));
  await assertFails(uploadBytes(ref(member('student1','student','other').storage(bucket),
    evidencePath),evidenceBytes,evidenceMeta));
  await assertFails(uploadBytes(ref(member('student1','student','school1',false).storage(bucket),
    evidencePath),evidenceBytes,evidenceMeta));
  await assertFails(uploadBytes(ref(member('student1','student').storage(bucket),
    evidencePath),evidenceBytes,{...evidenceMeta,customMetadata:{
      ownerUid:'student1',sha256:'0'.repeat(64)}}));
  await assertSucceeds(uploadBytes(ref(member('student1','student').storage(bucket),
    evidencePath),evidenceBytes,evidenceMeta));
});
test('V6.49 evidence never permits direct get, list, mutation or deletion',async()=>{
  for(const user of [member('student1','student'),member('teacher1','teacher'),
    member('admin1','admin')]){
    const file=ref(user.storage(bucket),evidencePath);
    await assertFails(getBytes(file));
    await assertFails(deleteObject(file));
    await assertFails(uploadBytes(file,evidenceBytes,evidenceMeta));
  }
});
