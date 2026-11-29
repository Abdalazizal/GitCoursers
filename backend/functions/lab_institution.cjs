'use strict';
const {txAll}=require('./tx_all.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {verifyLiveAuth}=require('./academy_foundation_live_auth.cjs');
const L=require('./lab_institution_logic.cjs');
const wrap=(teacher,fn)=>onCall({region:'us-central1',enforceAppCheck:true,maxInstances:10},async r=>{try{if(!r.auth||!r.auth.token.email_verified)throw Error('denied');await verifyLiveAuth(r.auth);const u=await getAuth().getUser(r.auth.uid);if(!u.emailVerified||teacher&&!['teacher','admin'].includes(r.auth.token.role))throw Error('denied');return await fn(getFirestore(),r.auth.uid,r.data||{});}catch(e){throw new HttpsError(({invalid:'invalid-argument',denied:'permission-denied',limit:'resource-exhausted',conflict:'aborted'})[e.message]||'internal','lab_operation_failed');}});
const labs=db=>db.collection('institution_labs');
exports.labCreate=wrap(true,async(db,uid,d)=>{const ref=labs(db).doc();await ref.create({...L.design(d,uid),createdAt:FieldValue.serverTimestamp()});return {id:ref.id};});
exports.labPublish=wrap(true,async(db,uid,d)=>db.runTransaction(async tx=>{const ref=labs(db).doc(L.id(d.id));const s=await tx.get(ref);tx.set(ref,L.publishOnce(s.data(),uid),{merge:true});return {ok:true};}));
exports.labList=wrap(false,async(db,uid)=>{const [a,b]=await txAll([labs(db).where('audience','array-contains',uid).limit(100).get(),labs(db).where('owner','==',uid).limit(100).get()]);return {items:[...new Map([...a.docs,...b.docs].filter(s=>L.audience(s.data(),uid)).map(s=>[s.id,{id:s.id,...L.publicLab(s.data(),uid),createdAt:null,isOwner:s.data().owner===uid}])).values()]};});
exports.labSubmit=wrap(false,async(db,uid,d)=>db.runTransaction(async tx=>{const ref=labs(db).doc(L.id(d.labId)), counter=ref.collection('counters').doc(uid), attempt=ref.collection('submissions').doc();const [s,c]=await txAll([tx.get(ref),tx.get(counter)]);const count=c.data()?.count??0;L.requireAudience(s.data(),uid);const row=L.autoGrade(s.data(),L.timedSubmit(s.data(),uid,d,count,c.data()?.active,Date.now()));tx.create(attempt,{...row,submittedAt:FieldValue.serverTimestamp()});tx.set(counter,{count:count+1});return {id:attempt.id,attempt:count+1};}));
exports.labSubmissions=wrap(false,async(db,uid,d)=>{const ref=labs(db).doc(L.id(d.id));const s=await ref.get();if(!s.exists)throw Error('denied');let q=ref.collection('submissions');if(s.data().owner!==uid)q=q.where('student','==',uid);const rows=await q.limit(100).get();return {items:rows.docs.map(x=>({id:x.id,...x.data(),submittedAt:null,reviewedAt:null}))};});
exports.labReview=wrap(true,async(db,uid,d)=>db.runTransaction(async tx=>{const ref=labs(db).doc(L.id(d.labId)), sub=ref.collection('submissions').doc(L.id(d.id));const [a,b]=await txAll([tx.get(ref),tx.get(sub)]);const row=L.review(a.data(),b.data(),uid,d);tx.set(sub,{...row,reviewedAt:FieldValue.serverTimestamp()});return {score:row.score};}));

exports.labStart=wrap(false,async(db,uid,d)=>db.runTransaction(async tx=>{const ref=labs(db).doc(L.id(d.id)),counter=ref.collection('counters').doc(uid);const [s,c]=await txAll([tx.get(ref),tx.get(counter)]);const count=c.data()?.count??0;L.requireAudience(s.data(),uid);const active=L.start(s.data(),uid,count,c.data()?.active,Date.now());tx.set(counter,{count,active});return active;}));
exports.labUpdate=wrap(true,async(db,uid,d)=>db.runTransaction(async tx=>{const ref=labs(db).doc(L.id(d.id));const s=await tx.get(ref);const row=L.update(s.data(),uid,d);tx.set(ref,row);return {revision:row.revision};}));

exports.labAbandon=wrap(false,async(db,uid,d)=>db.runTransaction(async tx=>{const ref=labs(db).doc(L.id(d.id)),counter=ref.collection('counters').doc(uid);const c=await tx.get(counter);const row=c.data();const next=L.abandon(row);tx.set(counter,next);return next;}));
exports.labAnalytics=wrap(true,async(db,uid,d)=>{const ref=labs(db).doc(L.id(d.id));L.owner((await ref.get()).data(),uid);const rows=await ref.collection('submissions').limit(1001).get();if(rows.size>1000)throw Error('limit');return L.analytics(rows.docs.map(x=>x.data()));});
exports.labClone=wrap(true,async(db,uid,d)=>{const ref=labs(db).doc(L.id(d.id));const row=(await ref.get()).data();L.owner(row,uid);const target=labs(db).doc();await target.create({...L.design({...row,title:d.title},uid),createdAt:FieldValue.serverTimestamp()});return {id:target.id};});

exports.labAssign=wrap(true,async(db,uid,d)=>db.runTransaction(async tx=>{const ref=labs(db).doc(L.id(d.id));const s=await tx.get(ref);const audience=L.assignment(s.data(),uid,d.students);tx.update(ref,{audience});return {count:audience.length};}));

exports.labRosterReport=wrap(true,async(db,uid,d)=>{const ref=labs(db).doc(L.id(d.id));return db.runTransaction(async tx=>{const lab=(await tx.get(ref)).data();L.owner(lab,uid);const rows=await tx.get(ref.collection('submissions').limit(5001));if(rows.size>5000)throw Error('limit');return L.rosterReport(lab,uid,rows.docs.map(x=>x.data()));});});

exports.labConfigureGrading=wrap(true,async(db,uid,d)=>db.runTransaction(async tx=>{const ref=labs(db).doc(L.id(d.id));const s=await tx.get(ref);const patch=L.grading(s.data(),uid,d);tx.update(ref,patch);return {revision:patch.revision};}));
const templates=(db,uid)=>db.collection('lab_private_templates').doc(uid).collection('items');
exports.labSaveTemplate=wrap(true,async(db,uid,d)=>{const row=(await labs(db).doc(L.id(d.id)).get()).data();const ref=templates(db,uid).doc();await ref.create({...L.template(row,uid,d.title),createdAt:FieldValue.serverTimestamp()});return {id:ref.id};});
exports.labListTemplates=wrap(true,async(db,uid,d)=>{let q=templates(db,uid).orderBy('__name__').limit(51);const cursor=L.templatePage(d.cursor);if(cursor)q=q.startAfter(cursor);const s=await q.get();const docs=s.docs.slice(0,50);return {items:docs.map(x=>({id:x.id,title:x.data().title,description:x.data().description})),next:s.size>50?docs[49].id:null};});
exports.labUseTemplate=wrap(true,async(db,uid,d)=>{const row=(await templates(db,uid).doc(L.id(d.id)).get()).data();const ref=labs(db).doc();await ref.create({...L.template(row,uid,d.title),createdAt:FieldValue.serverTimestamp()});return {id:ref.id};});
exports.labDeleteTemplate=wrap(true,async(db,uid,d)=>require('./lab_template_delete.cjs').deleteTemplate(db,templates(db,uid).doc(L.id(d.id)),uid));

exports.labRenameTemplate=wrap(true,async(db,uid,d)=>{const ref=templates(db,uid).doc(L.id(d.id));await db.runTransaction(async tx=>{const snap=await tx.get(ref);const row=snap.data();const patch=L.renameTemplate(row,uid,d);const revision=row.revision??1;if(!Number.isSafeInteger(revision)||revision<1||revision>=Number.MAX_SAFE_INTEGER)throw Error('conflict');tx.create(ref.collection('versions').doc(String(revision)),{...row,archivedAt:FieldValue.serverTimestamp()});tx.update(ref,{...patch,revision:revision+1});});return {ok:true};});

exports.labGetTemplate=wrap(true,async(db,uid,d)=>{const snap=await templates(db,uid).doc(L.id(d.id)).get();return L.templateView(snap.id,snap.data(),uid);});
exports.labEditTemplate=wrap(true,async(db,uid,d)=>{
 const ref=templates(db,uid).doc(L.id(d.id));
 return db.runTransaction(async tx=>{
  const row=(await tx.get(ref)).data();const next=L.editTemplate(row,uid,d);
  tx.create(ref.collection('versions').doc(String(next.revision-1)),{...row,archivedAt:FieldValue.serverTimestamp()});
  tx.update(ref,{...next,updatedAt:FieldValue.serverTimestamp()});return {revision:next.revision};
 });
});
