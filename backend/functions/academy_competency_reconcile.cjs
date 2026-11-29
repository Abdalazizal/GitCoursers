'use strict';
/** Bounded, resumable comparison of Cloud Storage objects and source records.
 * No deletion without a verified orphan + old upload + quarantine copy.
 */
const crypto=require('node:crypto');
const {PATH}=require('./academy_competency_malware.cjs');
const E=require('./academy_competency_evidence_logic.cjs');
const G=require('./academy_competencies_logic.cjs');
const MIN_ORPHAN_AGE_MS=24*60*60*1000,MAX_OBJECTS=25;
function orphanAge(createdAt,now){const ms=Date.parse(createdAt||'');
  return Number.isFinite(ms)&&now.getTime()-ms>=MIN_ORPHAN_AGE_MS;}
function key(path,generation){return 'or_'+crypto.createHash('sha256')
  .update(JSON.stringify([path,String(generation)])).digest('hex').slice(0,48);}
async function assessObject({db,file,now=()=>new Date()}){
  const m=PATH.exec(file.name||'');if(!m)return {status:'invalid_path'};
  const [,inst,id]=m;
  const metadata=file.metadata?.timeCreated?file.metadata:
    (await file.getMetadata())[0];
  if(!orphanAge(metadata.timeCreated,now()))return {status:'grace_period'};
  const root=db.collection('institutions').doc(inst),doc=await root
    .collection('academy_competency_evidence').doc(id).get();
  if(!doc.exists)return {status:'orphan',inst,id,metadata};
  const row=doc.data();
  E.expect(row,id,inst,row.courseId,row.competencyId,row.cohortId);
  if(['cancelled','quarantine_hold'].includes(row.status))
    return {status:'orphan',inst,id,metadata};
  if(row.status==='delete_pending')return {status:'cleanup_queued'};
  if(row.status==='reserved')return {status:'reserved_scan_review'};
  return {status:'attached'};
}
async function sweepObjects({db,storage,bucketName,quarantineBucket,
  stamp=()=>null,now=()=>new Date(),max=MAX_OBJECTS,log=()=>{}}){
  if(!Number.isSafeInteger(max)||max<1||max>MAX_OBJECTS)
    throw Error('reconciliation_invalid_page_budget');
  const progress=db.collection('academy_competency_reconciliation').doc('evidence_objects');
  const current=await progress.get(),cursor=current.exists?current.data()?.pageToken||undefined:undefined;
  const [objects,next]=await storage.bucket(bucketName).getFiles({
    prefix:'academy_competency_evidence/',maxResults:max,autoPaginate:false,
    ...(cursor?{pageToken:cursor}:{})});
  const metrics={scanned:objects.length,attached:0,orphan:0,quarantined:0,
    missingScanner:0,pending:0,invalid:0,failed:0,completedCycle:!next?.pageToken};
  for(const file of objects){
    try{
      const result=await assessObject({db,file,now});
      if(result.status==='invalid_path'){metrics.invalid++;continue;}
      if(result.status==='grace_period'||result.status==='cleanup_queued'){
        metrics.pending++;continue;
      }
      if(result.status==='reserved_scan_review'){metrics.missingScanner++;continue;}
      if(result.status==='attached'){metrics.attached++;continue;}
      metrics.orphan++;
      if(!quarantineBucket||quarantineBucket===bucketName)
        throw Error('reconciliation_quarantine_bucket_missing');
      const reportId=key(file.name,result.metadata.generation),
        record=db.collection('academy_competency_orphan_audit').doc(reportId);
      const found=await record.get();
      if(found.exists&&found.data()?.status!=='quarantined')
        throw Error('reconciliation_orphan_audit_inconsistent');
      if(!found.exists){
        const target=storage.bucket(quarantineBucket)
          .file(`orphan/${result.inst}/${result.id}/${result.metadata.generation}`);
        await file.copy(target);
        const report={recordId:reportId,objectDigest:G.digest({path:file.name,
          generation:String(result.metadata.generation)}),status:'quarantined',
          createdAtUtc:now().toISOString(),source:'orphan_or_cancelled'};
        await record.create({...report,at:stamp()});
      }
      await file.delete({ignoreNotFound:true});
      metrics.quarantined++;
    }catch(e){metrics.failed++;log('competency_reconciliation_error',
      {reason:String(e?.message||'failed')});}
  }
  // Advance ONLY if every destructive operation succeeded; this retries failures.
  if(metrics.failed===0)await progress.set({pageToken:next?.pageToken||null,
    completedCycles:(current.exists?current.data()?.completedCycles||0:0)+
      (!next?.pageToken?1:0),updatedAt:stamp()});
  return metrics;
}
function createdUtc(value){
  if(value instanceof Date)return value.toISOString();
  if(value&&typeof value.toDate==='function')return value.toDate().toISOString();
  if(typeof value==='string')return value;
  return null;
}
async function sweepRecords({db,storage,bucketName,now=()=>new Date(),stamp=()=>null,
  max=MAX_OBJECTS,log=()=>{}}){
  if(!Number.isSafeInteger(max)||max<1||max>MAX_OBJECTS)
    throw Error('reconciliation_invalid_page_budget');
  const progress=db.collection('academy_competency_reconciliation').doc('evidence_records');
  const state=await progress.get(),cursor=state.exists?state.data()?.cursor||null:null;
  let query=db.collectionGroup('academy_competency_evidence').orderBy('__name__');
  if(cursor)query=query.startAfter(db.doc(cursor));
  const page=await query.limit(max).get();
  const summary={scanned:page.size,attached:0,missing:0,rescanned:0,skipped:0,failed:0,
    completedCycle:page.size<max};
  for(const doc of page.docs){
    try{
      const row=doc.data(),inst=row.institutionId,id=doc.id;
      if(doc.ref.parent.parent?.id!==inst||
        doc.ref.parent.parent?.parent?.id!=='institutions')
        throw Error('reconciliation_foreign_record');
      E.expect(row,id,inst,row.courseId,row.competencyId,row.cohortId);
      if(!['reserved','uploaded','submitted','approved','rejected'].includes(row.status)||
        !orphanAge(createdUtc(row.createdAt),now())){summary.skipped++;continue;}
      const file=storage.bucket(bucketName).file(E.path(row));
      const [exists]=await file.exists();
      if(exists){
        summary.attached++;
        const security=await db.collection('institutions').doc(inst)
          .collection('academy_competency_malware_scans').doc(id).get();
        if(!security.exists){
          const meta=(await file.getMetadata())[0];
          await require('./academy_competency_malware.cjs').processObject({
            db,storage,object:{name:E.path(row),bucket:bucketName,
              generation:meta.generation},stamp,now});
          summary.rescanned++;
        }
        continue;
      }
      if(row.status==='reserved'){summary.skipped++;continue;}
      summary.missing++;
      const ref=db.collection('academy_competency_missing_file_audit')
        .doc(key(E.path(row),row.revision));
      // Idempotent warning; never change learner scores or destroy evidence refs.
      const previous=await ref.get();
      if(!previous.exists)await ref.create({recordId:ref.id,institutionId:inst,
        evidenceId:id,revision:row.revision,status:'missing_bytes',at:stamp()});
    }catch(e){summary.failed++;log('competency_missing_file_scan_error',
      {reason:String(e?.message||'failed')});}
  }
  if(summary.failed===0){
    await progress.set({cursor:page.size===max?page.docs.at(-1).ref.path:null,
      completedCycles:(state.exists?state.data()?.completedCycles||0:0)+
        (page.size<max?1:0),updatedAt:stamp()});
  }
  return summary;
}
module.exports={MIN_ORPHAN_AGE_MS,MAX_OBJECTS,key,orphanAge,assessObject,
  sweepObjects,sweepRecords,createdUtc};
