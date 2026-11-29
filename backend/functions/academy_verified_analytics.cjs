'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError} = require('firebase-functions/v2/https');
const {getFirestore} = require('firebase-admin/firestore');
const {assertAnalyticsActor,assertEvidenceProvenance,buildVerifiedAcademyReport} =
  require('./academy_verified_evidence.cjs');
const {assertApprovedProvenance,projectApproved} =
  require('./academy_internal_results_logic.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const C=require('./academy_imported_evidence_correction_logic.cjs');

const db=getFirestore();
// Track catalog entries share the institution collection with fields and
// specializations. Leave a bounded headroom so track authoring does not disable
// previously working official field/discipline reports.
const MAX_CATALOG=500;
const MAX_EVIDENCE=1000;
const MAX_RECEIPTS=100;
const MAX_INTERNAL=1000;

/** An admin-only read of server-authoritative, audited academic sources.
 * Clients cannot submit, alter or choose the underlying metrics. Fail closed
 * on oversized datasets until a materialized aggregate pipeline is deployed. */
exports.academyVerifiedAnalytics=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:30},async request=>{
  const institutionId=request.data?.institutionId;
  try { assertAnalyticsActor(request.auth,institutionId); await requireInstitutionSession(request.auth); }
  catch (_) { throw new HttpsError('permission-denied','Institution admin required'); }
  if(Object.keys(request.data||{}).some(k=>k!=='institutionId'))
    throw new HttpsError('invalid-argument','Only institutionId may be supplied');
  const root=db.collection('institutions').doc(institutionId);
  try {
    const [catalogSnap,evidenceSnap,internalSnap,amendmentSnap]=await Promise.all([
      root.collection('academy_catalog').limit(MAX_CATALOG+1).get(),
      root.collection('academy_evidence').limit(MAX_EVIDENCE+1).get(),
      root.collection('academy_official_results').limit(MAX_INTERNAL+1).get(),
      root.collection('academy_evidence_amendments').limit(MAX_EVIDENCE+1).get(),
    ]);
    if(catalogSnap.size>MAX_CATALOG || evidenceSnap.size>MAX_EVIDENCE ||
        internalSnap.size>MAX_INTERNAL || amendmentSnap.size>MAX_EVIDENCE)
      throw new HttpsError('resource-exhausted','Aggregate size exceeds safe read budget');
    const catalog=catalogSnap.docs.map(doc=>({...doc.data(),recordId:doc.id}));
    const receiptIds=[...new Set(evidenceSnap.docs.map(doc=>doc.data().auditReceiptId))];
    if(receiptIds.length>MAX_RECEIPTS || receiptIds.some(id=>
      typeof id!=='string' || !/^imp_[a-f0-9]{64}$/.test(id))) {
      throw new HttpsError('failed-precondition','Unverifiable import receipts');
    }
    const receipts=new Map();
    for(let offset=0;offset<receiptIds.length;offset+=20) {
      const batch=receiptIds.slice(offset,offset+20);
      const snapshots=await Promise.all(batch.map(id=>
        db.collection('official_import_audit').doc(id).get()));
      for(let i=0;i<batch.length;i++)
        receipts.set(batch[i],snapshots[i].exists?snapshots[i].data():null);
    }
    const originalById=new Map(evidenceSnap.docs.map(doc=>[doc.id,doc.data()]));
    for(const doc of evidenceSnap.docs) {
      const row=doc.data();
      assertEvidenceProvenance({institutionId,documentId:doc.id,row,
        receipt:receipts.get(row.auditReceiptId)});
    }
    const imported=[...originalById.values()];
    const amendments=amendmentSnap.docs;
    const trusted=C.readManifest(process.env.SHCA_ACADEMIC_CORRECTION_TRUST_MANIFEST||'[]');
    const asOf=new Date().toISOString();
    for(let offset=0;offset<amendments.length;offset+=20){
      const portion=amendments.slice(offset,offset+20);
      const proofs=await Promise.all(portion.map(async doc=>{
        const row=doc.data();
        if(!originalById.has(doc.id)||row.institutionId!==institutionId||
          row.evidenceDocumentId!==doc.id||
          !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>1000)
          throw new Error('Orphan institutional correction');
        const audit=root.collection('academy_evidence_amendment_audit');
        const latest=audit.doc(`${doc.id}_r${row.revision}`).get();
        const approval=row.current?.revision?
          audit.doc(`${doc.id}_r${row.current.revision}`).get():Promise.resolve(null);
        const s=row.current?.envelope?.statement;
        const event=s?root.collection('academy_evidence_amendment_event_keys')
          .doc(P.keyFor(s.sourceSystem,s.keyId,s.eventId)).get():Promise.resolve(null);
        const [last,approved,key]=await Promise.all([latest,approval,event]);
        return {row,latestAudit:last.exists?last.data():null,
          approvalAudit:approved?.exists?approved.data():null,
          eventMarker:key?.exists?key.data():null};
      }));
      for(let i=0;i<portion.length;i++){
        const original=originalById.get(portion[i].id);
        const projected=C.projectEffectiveImported({original,amendment:proofs[i].row,
          latestAudit:proofs[i].latestAudit,approvalAudit:proofs[i].approvalAudit,
          eventMarker:proofs[i].eventMarker,manifest:trusted,now:asOf});
        const at=imported.indexOf(original);
        if(at<0)throw new Error('Academic correction target missing');
        if(projected===null)imported[at]=null;
        else imported[at]=projected;
      }
    }
    const internal=[];
    // Independently verify each currently approved or revoked result against
    // the append-only approval audit. Pending amendments keep their previous
    // approved fact visible until an independent decision succeeds.
    for(let offset=0;offset<internalSnap.docs.length;offset+=20) {
      const portion=internalSnap.docs.slice(offset,offset+20);
      const auditSnapshots=await Promise.all(portion.map(doc=>{
        const current=doc.data().current;
        if(!current) return Promise.resolve(null); // A draft is not evidence.
        if(typeof current.approvalAuditId!=='string' ||
            !/^[A-Za-z0-9_-]{1,120}_r[0-9]{1,12}$/.test(current.approvalAuditId))
          throw new Error('Invalid internal approval identifier');
        return root.collection('academy_official_audit')
          .doc(current.approvalAuditId).get();
      }));
      for(let i=0;i<portion.length;i++) {
        const row=portion[i].data();
        if(row.institutionId!==institutionId || row.recordId!==portion[i].id)
          throw new Error('Cross-institution official result');
        if(!row.current) continue;
        assertApprovedProvenance({institutionId,recordId:portion[i].id,
          row,audit:auditSnapshots[i]?.exists?auditSnapshots[i].data():null});
        const active=projectApproved(row);
        if(active) internal.push(active);
      }
    }
    const evidence=[...imported.filter(Boolean),...internal];
    const result=buildVerifiedAcademyReport({institutionId,catalog,evidence});
    return {...result,asOf,partial:false};
  } catch(error) {
    if(error instanceof HttpsError) throw error;
    // Source inconsistency is never reported as zero or a partial success.
    throw new HttpsError('failed-precondition','Unable to verify institutional source records');
  }
});
