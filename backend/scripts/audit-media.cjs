'use strict';
// Read-only production inventory. No public URLs, no raw content, no delete.
const {planMediaReconciliation} = require('../functions/media_integrity.cjs');
async function run(argv = process.argv.slice(2), env = process.env) {
  const uid = argv[0], project = argv.find(v => v.startsWith('--project='))?.slice(10);
  if (!uid || !/^[A-Za-z0-9_-]{1,128}$/.test(uid) ||
      !project || !/^[a-z][a-z0-9-]{4,60}$/.test(project) ||
      env.GOOGLE_CLOUD_PROJECT !== project) throw new Error('Expected UID and explicit matching --project');
  const {initializeApp, applicationDefault} = require('firebase-admin/app');
  const {getFirestore} = require('firebase-admin/firestore');
  const {getStorage} = require('firebase-admin/storage');
  initializeApp({credential: applicationDefault(), projectId: project});
  const db = getFirestore();
  const docs = await db.collection('users').doc(uid).collection('studio_media').limit(501).get();
  if (docs.size > 500) throw new Error('Metadata inventory too large; review pagination manually.');
  const bucket = getStorage().bucket();
  const [files, , response] = await bucket.getFiles({prefix:`studio_media/${uid}/`, maxResults:501, autoPaginate:false});
  if (files.length > 500 || response?.nextPageToken) throw new Error('Object inventory truncated; no approval');
  // An object at the prefix root or inside a nested path is not a valid
  // media asset; do not silently collapse its path to a trusted basename.
  const objects = await Promise.all(files.map(async file => {
    const [meta] = await file.getMetadata();
    return {id: file.name.startsWith(`studio_media/${uid}/`) ? file.name.slice(`studio_media/${uid}/`.length) : file.name, ownerUid:meta.metadata?.ownerUid,
      sha256:meta.metadata?.sha256, mimeType:meta.contentType, size:Number(meta.size)};
  }));
  const records = docs.docs.map(doc => ({...doc.data(), id:doc.id}));
  const result = planMediaReconciliation(uid, records, objects);
  console.log(JSON.stringify(result, null, 2));
  if (result.warnings.length) process.exitCode = 3;
}
if (require.main === module) run().catch(e => {console.error(e.message); process.exitCode=1;});
module.exports = {run};
