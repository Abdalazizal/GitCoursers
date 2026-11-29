'use strict';
const {txAll}=require('./tx_all.cjs');
// Firestore adapter for private learning journal records. Intentionally excludes
// Cloud Storage and other categories until their separate retention contracts exist.
const {decide}=require('./academy_learning_hall_retention_logic.cjs');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
function adapterFor(db,institutionId){
 if(!db||!ID.test(institutionId))throw Error('invalid_retention_institution');
 const root=db.collection('institutions').doc(institutionId);
 const records=root.collection('academy_learning_hall_private');
 const approvals=root.collection('academy_learning_hall_retention_approvals');
 const audit=root.collection('academy_learning_hall_retention_audit');
 const tombstones=root.collection('academy_learning_hall_retention_tombstones');
 const category='private_journal';
 function scope(s){if(s.institutionId!==institutionId||s.category!==category)throw Error('retention_scope_mismatch');}
 function normalize(id,row){
  if(!row)return null;
  const ms=Date.parse(row.updatedAt);
  return {...row,id,institutionId:row.institutionId,category,updatedAtMs:Number.isSafeInteger(ms)?ms:-1,version:String(row.revision||'')};
 }
 return {
  async listCandidates(s){scope(s);const snap=await records.orderBy('__name__').limit(s.limit).get();return snap.docs.map(x=>({id:x.id}));},
  async readCurrent(s){scope(s);const snap=await records.doc(s.id).get();return snap.exists?normalize(s.id,snap.data()):null;},
  async verifyApproval(s){scope(s);if(!ID.test(s.approvalId))return false;const snap=await approvals.doc(s.approvalId).get();if(!snap.exists)return false;const a=snap.data();return a.institutionId===institutionId&&a.category===category&&a.policyFingerprint===s.policyFingerprint&&a.status==='approved'&&a.approvedByUid&&a.approvedByUid!==a.requestedByUid&&Number.isSafeInteger(a.expiresAtMs)&&a.expiresAtMs>s.nowMs&&a.expiresAtMs<=s.nowMs+86400000;},
  async appendAudit(entry){scope(entry);const ref=audit.doc();await ref.create({...entry,action:'delete_intent',state:'pending',createdAtMs:Date.now()});return {id:ref.id};},
  async deleteIfVersion(s){scope(s);if(!ID.test(s.id)||!ID.test(s.auditReceiptId))throw Error('retention_identity_invalid');
   return db.runTransaction(async tx=>{
    const ref=records.doc(s.id),intentRef=audit.doc(s.auditReceiptId),tombRef=tombstones.doc(s.id);
    const [snap,intentSnap,tombSnap]=await txAll([tx.get(ref),tx.get(intentRef),tx.get(tombRef)]);
    const intent=intentSnap.exists?intentSnap.data():null;
    if(!intent||intent.action!=='delete_intent'||intent.institutionId!==institutionId||intent.category!==category||intent.id!==s.id||intent.version!==s.version||intent.state!=='pending')throw Error('retention_audit_integrity_failed');
    if(tombSnap.exists||!snap.exists)return false;
    const record=normalize(s.id,snap.data());
    if(record.institutionId!==institutionId||record.version!==s.version||decide(record,s.policy,s.nowMs).action!=='eligible_for_review')return false;
    // Audit history remains immutable; a tombstone contains no learner notes.
    tx.create(tombRef,{institutionId,category,id:s.id,deletedVersion:s.version,auditReceiptId:s.auditReceiptId,deletedAtMs:s.nowMs});
    tx.delete(ref);
    tx.update(intentRef,{state:'deleted',completedAtMs:s.nowMs});
    return true;
   });
  }
 };
}
module.exports={adapterFor};
