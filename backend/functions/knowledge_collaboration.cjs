'use strict';
const {txAll}=require('./tx_all.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const {getAuth}=require('firebase-admin/auth');
const L=require('./knowledge_collaboration_logic.cjs');
const R=require('./knowledge_share_revision.cjs');
const W=require('./knowledge_share_access_window.cjs');
const wrap=fn=>onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async req=>{
 if(!req.auth||req.auth.token.email_verified!==true)throw new HttpsError('permission-denied','verified_account_required');
 try{await verifyLiveAuth(req.auth);}catch{throw new HttpsError('permission-denied','account_check_failed');}
 try{const result=await fn(getFirestore(),req.auth.uid,req.data||{},req.auth);try{await verifyLiveAuth(req.auth);}catch{throw Error('denied');}return result;}catch(e){throw new HttpsError(({invalid:'invalid-argument',denied:'permission-denied',conflict:'aborted'})[e.message]||'internal','collaboration_failed');}
});
const collection=db=>db.collection('knowledge_collaboration');
exports.knowledgeCreateShare=wrap(async(db,uid,data,auth)=>{const row=L.create(data,uid);const recipient=await getAuth().getUser(row.recipient).catch(()=>null);if(!recipient||recipient.disabled||!recipient.emailVerified)throw Error('invalid');const ref=collection(db).doc();await verifyLiveAuth(auth).catch(()=>{throw Error('denied');});await ref.create({...row,updatedAt:FieldValue.serverTimestamp()});return {id:ref.id,revision:1};});
exports.knowledgeListShares=wrap(async(db,uid)=>{const c=collection(db);const lists=await txAll(['owner','recipient'].map(k=>c.where(k,'==',uid).limit(101).get()));return {truncated:lists.some(s=>s.docs.length>100),items:lists.flatMap(s=>s.docs.slice(0,100).map(d=>{const r=d.data();return {id:d.id,title:r.revoked?'':r.title,owner:r.owner,recipient:r.recipient,role:r.role,canEdit:!r.revoked&&(r.owner===uid||W.recipientCanEdit(r)),editExpiresAtMs:r.editExpiresAtMs??null,revision:r.revision,revoked:r.revoked};}).filter(r=>!r.revoked||r.owner===uid))};});
exports.knowledgeReadShare=wrap(async(db,uid,data)=>{const s=await collection(db).doc(L.identifier(data.id)).get();return R.view(s.data(),uid);});
const T=require('./knowledge_sync_transactions.cjs');
exports.knowledgePreviewShareEdit=wrap(async(db,uid,data)=>require('./knowledge_collaboration_preview.cjs').preview({db,ref:collection(db).doc(L.identifier(data.id)),uid,data}));
exports.knowledgeEditShare=wrap(async(db,uid,data,auth)=>T.editShare({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,timestamp:()=>FieldValue.serverTimestamp(),authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));
exports.knowledgeRevokeShare=wrap(async(db,uid,data,auth)=>{const ref=collection(db).doc(L.identifier(data.id));return db.runTransaction(async tx=>{const s=await tx.get(ref);const current=s.data(),r=L.revoke(current,uid,data.expectedRevision);await verifyLiveAuth(auth).catch(()=>{throw Error('denied');});if(r!==current)tx.set(ref,{...r,updatedAt:FieldValue.serverTimestamp()});return {revision:r.revision};});});

const saveHistory=T.archiveShare;
exports.knowledgeChangeShareRole=wrap(async(db,uid,data,auth)=>{const ref=collection(db).doc(L.identifier(data.id));return db.runTransaction(async tx=>{const s=await tx.get(ref);const r=L.changeRole(s.data(),data,uid);await verifyLiveAuth(auth).catch(()=>{throw Error('denied');});saveHistory(tx,ref,s.data());tx.set(ref,{...r,updatedAt:FieldValue.serverTimestamp()});return {revision:r.revision};});});
exports.knowledgeShareHistory=wrap(async(db,uid,data)=>{const ref=collection(db).doc(L.identifier(data.id));return db.runTransaction(async tx=>{const s=await tx.get(ref);L.access(s.data(),uid);const rows=await tx.get(ref.collection('history').orderBy('revision','desc').limit(10));return {items:rows.docs.map(d=>d.data())};});});
exports.knowledgeAddShareComment=wrap(async(db,uid,data,auth)=>{const ref=collection(db).doc(L.identifier(data.id));return db.runTransaction(async tx=>{const s=await tx.get(ref);const row=L.comment(s.data(),uid,data);const c=ref.collection('comments').doc();await verifyLiveAuth(auth).catch(()=>{throw Error('denied');});tx.create(c,{...row,createdAt:FieldValue.serverTimestamp()});return {id:c.id};});});
exports.knowledgeListShareComments=wrap(async(db,uid,data)=>{const ref=collection(db).doc(L.identifier(data.id));return db.runTransaction(async tx=>{const s=await tx.get(ref);L.access(s.data(),uid);const rows=await tx.get(ref.collection('comments').orderBy('createdAt','desc').limit(50));return {items:rows.docs.map(d=>({id:d.id,...d.data(),createdAt:d.data().createdAt?.toMillis()??null}))};});});
exports.knowledgePageShareComments=wrap(async(db,uid,data)=>{const ref=collection(db).doc(L.identifier(data.id));const {limit,after}=L.commentPage(data);return db.runTransaction(async tx=>{const s=await tx.get(ref);L.access(s.data(),uid);let q=ref.collection('comments').orderBy('createdAt','desc').orderBy('__name__','desc');if(after){const cursor=await tx.get(ref.collection('comments').doc(after));if(!cursor.exists)throw Error('invalid');q=q.startAfter(cursor);}const rows=await tx.get(q.limit(limit+1));const docs=rows.docs.slice(0,limit);return {items:docs.map(d=>({id:d.id,...d.data(),createdAt:d.data().createdAt?.toMillis()??null,canDelete:s.data().owner===uid||d.data().author===uid})),next:rows.size>limit?docs[docs.length-1].id:null};});});
exports.knowledgeDeleteShareComment=wrap(async(db,uid,data,auth)=>{const ref=collection(db).doc(L.identifier(data.id));const c=ref.collection('comments').doc(L.identifier(data.commentId));return db.runTransaction(async tx=>{const s=await tx.get(ref);const comment=await tx.get(c);L.canDeleteComment(s.data(),uid,comment.data());await verifyLiveAuth(auth).catch(()=>{throw Error('denied');});tx.delete(c);return {deleted:true};});});
exports.knowledgeRestoreShareRevision=wrap(async(db,uid,data,auth)=>{const ref=collection(db).doc(L.identifier(data.id));const revision=L.historyRevision(data);return db.runTransaction(async tx=>{const s=await tx.get(ref);const current=s.data();L.access(current,uid,true);if(current.owner!==uid)throw Error('denied');const base=await tx.get(ref.collection('history').doc(String(revision)));const row=L.restoreRevision(current,base.data(),data,uid);await verifyLiveAuth(auth).catch(()=>{throw Error('denied');});saveHistory(tx,ref,current);tx.set(ref,{...row,updatedAt:FieldValue.serverTimestamp()});return {revision:row.revision};});});

// V6.185: directory pagination and low-payload polling; legacy endpoints remain.
exports.knowledgePageShares=wrap(async(db,uid,data)=>require("./knowledge_share_directory.cjs").page({db,uid,input:data}));
exports.knowledgePollShare=wrap(async(db,uid,data)=>{const snap=await collection(db).doc(L.identifier(data.id)).get();return require("./knowledge_share_poll.cjs").poll(snap.data(),uid,data);});

exports.knowledgeCommitSharePreview=wrap(async(db,uid,data,auth)=>require("./knowledge_share_preview_approval.cjs").commit({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,timestamp:()=>FieldValue.serverTimestamp(),verifyActor:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));

const SR=require('./knowledge_share_resolution/transaction.cjs');
for(const [name,commit] of [['knowledgePlanShareResolution',false],['knowledgeCommitShareResolution',true]])exports[name]=wrap(async(db,uid,data,auth)=>SR.run({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,commit,timestamp:()=>FieldValue.serverTimestamp(),authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));

// V6.196: private, revision-checked drafts. Never publish to the shared document.
const SD=require('./knowledge_shared_draft/transaction.cjs');
for(const [name,action] of [['knowledgeReadPrivateShareDraft','read'],['knowledgeSavePrivateShareDraft','save'],['knowledgeDeletePrivateShareDraft','delete']])exports[name]=wrap(async(db,uid,data,auth)=>SD.run({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,action,authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));
const ER=require('./knowledge_share_receipt/transaction.cjs');
for(const [name,readOnly] of [['knowledgeReadShareEditReceipt',true],['knowledgeEditShareWithReceipt',false]])exports[name]=wrap(async(db,uid,data,auth)=>ER.run({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,readOnly,timestamp:()=>FieldValue.serverTimestamp(),authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));
exports.knowledgePagePrivateShareDrafts=wrap(async(db,uid,data,auth)=>require('./knowledge_shared_draft/directory.cjs').page({db,uid,input:data,authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));

// V6.198: retained receipt lookup and pagination, scoped to the current editor.
for(const [name,mode] of [['knowledgeLookupShareEditReceipt','lookup'],['knowledgePageShareEditReceipts','page']])exports[name]=wrap(async(db,uid,data,auth)=>require('./knowledge_share_receipt/query.cjs').run({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,mode,authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));
// V6.198: optional foreground presence, no document text or cursor coordinates.
exports.knowledgePulseSharePresence=wrap(async(db,uid,data,auth)=>require('./knowledge_share_presence/transaction.cjs').pulse({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));

// V6.199: bounded per-window presence; the old endpoint remains compatible.
exports.knowledgePulseShareDevice=wrap(async(db,uid,data,auth)=>require('./knowledge_share_presence/device_transaction.cjs').pulse({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));

// V6.201: owner-only revision restoration with preview and atomic receipt.
const Restore=require('./knowledge_share_restore/transaction.cjs');
for(const [name,commit] of [['knowledgePreviewShareRestore',false],['knowledgeCommitShareRestore',true]])exports[name]=wrap(async(db,uid,data,auth)=>Restore.run({db,ref:collection(db).doc(L.identifier(data.id)),uid,data,commit,timestamp:()=>FieldValue.serverTimestamp(),authorize:()=>verifyLiveAuth(auth).catch(()=>{throw Error('denied');})}));
