'use strict';
/** V6.58 multi-page, append-only, independently reviewed import queue.
 * One record per transaction; failures pause, never skip a row. */
const Base=require('./academy_curriculum_import_logic.cjs');
const Workflow=require('./academy_workflow_logic.cjs');
const Specialized=require('./academy_curriculum_import_specialized.cjs');
const {saveCatalogDraft}=require('./academy_workflow_transaction.cjs');
const MAX_PAGES=200,MAX_ERRORS=50,TTL=30*24*3600*1000;
const MUTATE=new Set(['jobStart','jobAppend','jobSubmit','jobApprove','jobReject',
  'jobAdvance','jobPause','jobResume','jobBackground','jobCancel']);
const ACTIONS=new Set([...MUTATE,'jobStatus','jobErrors']);
const REVIEW=new Set(['jobApprove','jobReject']);
const HEX=/^[0-9a-f]{64}$/;
function key(inst,uid,id){return Base.batchKey(inst,uid,id);}
function pageId(k,n){return `${k}_p${n}`;}
function claimKeys(row){
  const keys=[Base.digest(['record_id',row.type,row.recordId])];
  if(row.type!=='prerequisite'){
    const title=(row.title??row.week?.title??row.profile?.title??'').trim().toLowerCase()
      .replace(/\s+/g,' ');
    if(title)keys.push(Base.digest(['semantic',row.type,row.parentId??row.courseId??'',title]));
  }
  return keys;
}
function seal(v){const {createdAt,updatedAt,...row}=v;return Base.digest(row);}
function reason(value){if(typeof value!=='string'||value.trim().length<8||value.length>400)
  throw Error('curriculum_job_reason_required');return value.trim();}
function checkJob(v,k){
  if(!v||v.recordId!==k||v.recordId!==key(v.institutionId,v.ownerUid,v.jobId)||
    !['collecting','submitted','approved','running','paused','completed','rejected','cancelled'].includes(v.status)||
    !Number.isSafeInteger(v.revision)||v.revision<1||
    !Number.isSafeInteger(v.pageCount)||v.pageCount<0||v.pageCount>MAX_PAGES||
    !Number.isSafeInteger(v.expectedPages)||v.expectedPages<1||v.expectedPages>MAX_PAGES||
    v.pageCount>v.expectedPages||!Number.isSafeInteger(v.total)||v.total<0||
    v.total>MAX_PAGES*Base.MAX_RECORDS||!Number.isSafeInteger(v.processed)||
    v.processed<0||v.processed>v.total||!Number.isSafeInteger(v.nextPage)||
    v.nextPage<0||v.nextPage>v.pageCount||!Number.isSafeInteger(v.nextIndex)||
    v.nextIndex<0||v.nextIndex>=Base.MAX_RECORDS||
    !Number.isSafeInteger(v.errors)||v.errors<0||v.errors>MAX_ERRORS||
    !Number.isSafeInteger(v.expiresAt)||v.expiresAt<=0||
    (v.status==='completed'&&v.processed!==v.total)||
    (v.backgroundEnabled&&v.status!=='running')||
    !HEX.test(v.manifestDigest||''))throw Error('curriculum_job_integrity_failed');
  return v;
}
function publicJob(v){return {jobId:v.jobId,ownerUid:v.ownerUid,
  revision:v.revision,status:v.status,pageCount:v.pageCount,
  expectedPages:v.expectedPages,total:v.total,processed:v.processed,
  nextPage:v.nextPage,nextIndex:v.nextIndex,errors:v.errors,
  lastError:v.lastError||null,backgroundEnabled:!!v.backgroundEnabled,
  sourceDigest:v.sourceDigest||null,reviewedBy:v.reviewerUid||null,
  handoff:v.lastHandoff||null,expiresAt:v.expiresAt,
  createsDraftsOrSpecializedRequestsOnly:true};}
function collections(db,inst,k){const root=db.collection('institutions').doc(inst);return {
  root,ref:root.collection('academy_curriculum_import_jobs').doc(k),
  pages:root.collection('academy_curriculum_import_job_pages'),
  receipts:root.collection('academy_curriculum_import_job_receipts'),
  errors:root.collection('academy_curriculum_import_job_errors'),
  claims:root.collection('academy_curriculum_import_job_claims')};}
async function verified(tx,c,k){const snap=await tx.get(c.ref),row=snap.exists?checkJob(snap.data(),k):null;
  if(row){const receipt=await tx.get(c.receipts.doc(`${k}_r${row.revision}`));
    if(!receipt.exists||receipt.data()?.digest!==seal(row)||
      receipt.data()?.revision!==row.revision)throw Error('curriculum_job_audit_failed');}
  return row;
}
async function verifiedPage(tx,c,k,i,inst){const snap=await tx.get(c.pages.doc(pageId(k,i)));
  const p=snap.exists?snap.data():null;
  if(!p||p.recordId!==pageId(k,i)||p.institutionId!==inst||p.jobKey!==k||p.pageIndex!==i||
    !Array.isArray(p.records)||p.records.length<1||p.records.length>Base.MAX_RECORDS||
    p.digest!==Base.digest(p.records)||
    JSON.stringify(Base.records(p.records,inst))!==JSON.stringify(p.records))
    throw Error('curriculum_job_page_integrity_failed');
  return p;
}
function write(tx,c,k,next,action,uid,serverTimestamp,old){
  const store={...next,updatedAt:serverTimestamp(),...(old?{}:{createdAt:serverTimestamp()})};
  if(old)tx.set(c.ref,store);else tx.create(c.ref,store);
  tx.create(c.receipts.doc(`${k}_r${next.revision}`),{recordId:k,institutionId:next.institutionId,
    revision:next.revision,digest:seal(next),actorUid:uid,action,at:serverTimestamp()});
}
async function advanceRow({db,tx,c,row,page,auth,serverTimestamp}){
  const item=page.records[row.nextIndex];
  if(!item)throw Error('curriculum_job_cursor_failed');
  const bridged={collection:name=>db.collection(name),runTransaction:fn=>fn(tx)};
  let handoff;
  if(Specialized.TYPES.has(item.type)){
    handoff=await Specialized.apply({db,tx,root:c.root,row:item,auth,serverTimestamp});
  }else{
    const target=await tx.get(c.root.collection('academy_catalog').doc(item.recordId));
    if(target.exists)throw Error('curriculum_import_target_exists');
    // A changed ID must not silently create a second catalog entry with the
    // same exact academic title and parent. Similar titles still need review.
    const matches=await tx.get(c.root.collection('academy_catalog')
      .where('title','==',item.title).limit(51));
    if(matches.size>50)throw Error('curriculum_import_title_ambiguous');
    if(matches.docs.some(doc=>doc.data()?.type===item.type&&
      (doc.data()?.parentId??'')===(item.parentId??'')))
      throw Error('curriculum_import_possible_duplicate_title');
    handoff=await saveCatalogDraft({db:bridged,auth,input:{...item,
      institutionId:c.root.id,status:'draft',expectedRevision:0},serverTimestamp});
    if(handoff.status!=='draft'||handoff.revision!==1)throw Error('curriculum_job_catalog_failed');
  }
  return {handoff,recordId:item.recordId,type:item.type};
}
function safeError(e){const m=String(e?.message||'curriculum_job_apply_failed');
  return /^[a-z][a-z0-9_]{2,95}$/.test(m)?m:'curriculum_job_apply_failed';}
async function recordFailure({db,c,k,uid,now,serverTimestamp,code}){
  return db.runTransaction(async tx=>{
    const old=await verified(tx,c,k);
    if(!old||old.status!=='running')return old?publicJob(old):null;
    if(old.errors>=MAX_ERRORS){
      const next={...old,revision:old.revision+1,status:'paused',backgroundEnabled:false,
        lastError:{recordIndex:old.processed,code:'curriculum_job_error_limit',atUtc:now().toISOString()}};
      write(tx,c,k,next,'jobErrorLimitReached',uid,serverTimestamp,old);
      return publicJob(next);
    }
    const page=await verifiedPage(tx,c,k,old.nextPage,c.root.id);
    const source=page.records[old.nextIndex];
    const next={...old,revision:old.revision+1,status:'paused',backgroundEnabled:false,
      errors:old.errors+1,lastError:{recordIndex:old.processed,code,atUtc:now().toISOString()}};
    const errId=`${k}_e${next.errors}`;
    tx.create(c.errors.doc(errId),{recordId:errId,jobKey:k,recordIndex:old.processed,
      pageIndex:old.nextPage,withinPage:old.nextIndex,code,
      sourceRecordId:source?.recordId,targetType:source?.type,at:serverTimestamp()});
    write(tx,c,k,next,'jobApplyFailed',uid,serverTimestamp,old);
    return publicJob(next);
  });
}
async function run({db,auth,input,now=()=>new Date(),serverTimestamp=()=>null}){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    Buffer.byteLength(JSON.stringify(input))>Base.MAX_REQUEST_BYTES+30000||
    !ACTIONS.has(input.action))throw Error('curriculum_job_invalid_request');
  const inst=input.institutionId,action=input.action,
    uid=Workflow.assertActor(auth,inst,REVIEW.has(action)?'review':'edit');
  const owner=input.ownerUid||uid,jobId=input.jobId;
  const k=key(inst,owner,jobId),c=collections(db,inst,k);
  if(uid!==owner&&auth.token.role!=='admin')throw Error('permission_denied');
  const stamp=now().getTime();
  const operation=async()=>db.runTransaction(async tx=>{
    const old=await verified(tx,c,k);
    if(action==='jobStart'){
      if(old)throw Error('curriculum_job_exists');
      if(uid!==owner)throw Error('permission_denied');
      const n=input.expectedPages;
      if(!Number.isSafeInteger(n)||n<1||n>MAX_PAGES||
         typeof input.sourceLabel!=='string'||input.sourceLabel.trim().length<3||
         input.sourceLabel.length>150||
         input.sourceDigest!=null&&!HEX.test(input.sourceDigest))
        throw Error('curriculum_job_invalid_manifest');
      const next={recordId:k,institutionId:inst,jobId,ownerUid:uid,revision:1,
        sourceLabel:input.sourceLabel.trim(),sourceDigest:input.sourceDigest||null,
        expectedPages:n,pageCount:0,total:0,processed:0,nextPage:0,nextIndex:0,
        status:'collecting',errors:0,backgroundEnabled:false,reviewerUid:null,
        manifestDigest:Base.digest([]),expiresAt:stamp+TTL};
      write(tx,c,k,next,action,uid,serverTimestamp,null);return {job:publicJob(next)};
    }
    if(!old)throw Error('curriculum_job_not_found');
    if(old.expiresAt<=stamp)throw Error('curriculum_job_expired');
    if(action==='jobStatus')return {job:publicJob(old)};
    if(action==='jobErrors'){
      if(!Number.isSafeInteger(input.from)||input.from<1||input.from>old.errors+1)
        throw Error('curriculum_job_invalid_cursor');
      const items=[];
      for(let i=input.from;i<=old.errors&&items.length<20;i++){
        const entry=await tx.get(c.errors.doc(`${k}_e${i}`));
        if(!entry.exists||entry.data()?.jobKey!==k||entry.data()?.recordId!==`${k}_e${i}`)
          throw Error('curriculum_job_error_integrity_failed');
        items.push({recordIndex:entry.data().recordIndex,code:entry.data().code,
          pageIndex:entry.data().pageIndex,recordId:entry.data().sourceRecordId||null,
          targetType:entry.data().targetType||null});
      }
      const csvCell=require('./safe_csv.cjs').cell;
      return {job:publicJob(old),items,nextFrom:input.from+items.length,
        ...(input.format==='csv'?{csv:'\ufeffindex,recordId,type,page,error\r\n'+
          items.map(x=>[x.recordIndex,x.recordId,x.targetType,x.pageIndex,x.code]
            .map(csvCell).join(',')).join('\r\n')}: {})};
    }
    if(input.expectedRevision!==old.revision)throw Error('revision_conflict');
    const next={...old,revision:old.revision+1};
    if(action==='jobAppend'){
      if(old.status!=='collecting'||uid!==owner||old.pageCount>=old.expectedPages)
        throw Error('curriculum_job_invalid_transition');
      const rows=Base.records(input.records,inst),pageIndex=old.pageCount,
        pkey=pageId(k,pageIndex);
      const claims=[],seen=new Set();
      for(const r of rows)for(const claim of claimKeys(r)){
        if(seen.has(claim))throw Error('curriculum_job_duplicate_in_page');
        seen.add(claim);
        const ref=c.claims.doc(`${k}_${claim}`),snapshot=await tx.get(ref);
        if(snapshot.exists)throw Error('curriculum_job_duplicate_across_pages');
        claims.push({ref,claim,recordId:r.recordId});
      }
      const page={recordId:pkey,institutionId:inst,jobKey:k,pageIndex,
        records:rows,digest:Base.digest(rows)};
      next.pageCount++;next.total+=rows.length;
      next.manifestDigest=Base.digest([old.manifestDigest,page.digest]);
      tx.create(c.pages.doc(pkey),{...page,createdAt:serverTimestamp()});
      for(const claim of claims)tx.create(claim.ref,{jobKey:k,
        institutionId:inst,claimDigest:claim.claim,recordId:claim.recordId,
        pageIndex,createdAt:serverTimestamp()});
    }else if(action==='jobSubmit'){
      if(old.status!=='collecting'||old.pageCount!==old.expectedPages||uid!==owner||
         old.total<1)throw Error('curriculum_job_incomplete');
      next.status='submitted';
    }else if(action==='jobApprove'||action==='jobReject'){
      if(old.status!=='submitted'||uid===owner)throw Error('separation_of_duties');
      next.status=action==='jobApprove'?'approved':'rejected';
      next.reviewerUid=uid;next.reviewReason=reason(input.reason);
    }else if(action==='jobPause'){
      if(!['approved','running'].includes(old.status))throw Error('curriculum_job_invalid_transition');
      next.status='paused';next.backgroundEnabled=false;
    }else if(action==='jobResume'){
      if(old.status!=='paused'&&old.status!=='approved'||uid!==owner)
        throw Error('curriculum_job_invalid_transition');
      if(!old.reviewerUid||old.reviewerUid===uid)throw Error('separation_of_duties');
      if(old.errors>=MAX_ERRORS)throw Error('curriculum_job_error_limit');
      next.status='running';next.backgroundEnabled=false;
    }else if(action==='jobBackground'){
      if(uid!==owner||old.status!=='running'||typeof input.enabled!=='boolean')
        throw Error('curriculum_job_invalid_transition');
      next.backgroundEnabled=input.enabled;
    }else if(action==='jobCancel'){
      if(uid!==owner||!['collecting','submitted','approved','paused'].includes(old.status))
        throw Error('curriculum_job_invalid_transition');
      next.status='cancelled';next.backgroundEnabled=false;
    }else if(action==='jobAdvance'){
      if(uid!==owner||old.status!=='running'||!old.reviewerUid||old.reviewerUid===uid)
        throw Error('curriculum_job_invalid_transition');
      const page=await verifiedPage(tx,c,k,old.nextPage,inst);
      const applied=await advanceRow({db,tx,c,row:old,page,auth,serverTimestamp});
      next.processed++;next.lastHandoff=applied;next.lastError=null;
      if(old.nextIndex+1===page.records.length){next.nextIndex=0;next.nextPage++;}
      else next.nextIndex++;
      if(next.processed===next.total){next.status='completed';next.backgroundEnabled=false;}
    }else throw Error('curriculum_job_invalid_action');
    write(tx,c,k,next,action,uid,serverTimestamp,old);
    return {job:publicJob(next)};
  });
  if(action!=='jobAdvance')return operation();
  try{return await operation();}catch(err){
    if(['revision_conflict','permission_denied','separation_of_duties',
      'curriculum_job_audit_failed','curriculum_job_integrity_failed',
      'curriculum_job_page_integrity_failed'].includes(String(err.message)))throw err;
    // Report the failure and stop exactly at the failed row; retry is explicit.
    const job=await recordFailure({db,c,k,uid,now,serverTimestamp,code:safeError(err)});
    if(!job||job.status!=='paused')throw err;
    return {job,failed:true};
  }
}
function identity(user,row){
  if(!user||user.uid!==row.ownerUid||user.disabled||!user.emailVerified||
    !['admin','teacher'].includes(user.customClaims?.role)||
    user.customClaims?.institutionId!==row.institutionId)
    throw Error('curriculum_job_identity_revoked');
  return {uid:user.uid,token:{role:user.customClaims.role,institutionId:row.institutionId,
    email_verified:true}};
}
async function tick({db,fetchUser,stamp=()=>null,now=()=>new Date(),log=()=>{},maxJobs=3}){
  const jobs=await db.collectionGroup('academy_curriculum_import_jobs')
    .where('backgroundEnabled','==',true).limit(maxJobs).get();
  const result={selected:jobs.size,advanced:0,paused:0,completed:0};
  for(const doc of jobs.docs){
    try{
      const row=doc.data(),k=key(row.institutionId,row.ownerUid,row.jobId);
      if(doc.id!==k||row.status!=='running'||!row.backgroundEnabled)
        throw Error('curriculum_job_background_integrity_failed');
      const auth=identity(await fetchUser(row.ownerUid),row);
      const response=await run({db,auth,input:{action:'jobAdvance',institutionId:row.institutionId,
        jobId:row.jobId,expectedRevision:row.revision},now,serverTimestamp:stamp});
      if(response.failed||response.job.status==='paused')result.paused++;
      else if(response.job.status==='completed')result.completed++;
      else result.advanced++;
    }catch(e){
      log('curriculum_import_background_error',{reason:safeError(e)});
      // Fail closed; do not repeatedly invoke a revoked principal.
      try{await db.runTransaction(async tx=>{
        const row=doc.data(),k=key(row.institutionId,row.ownerUid,row.jobId),
          c=collections(db,row.institutionId,k),live=await verified(tx,c,k);
        if(!live||live.status!=='running'||!live.backgroundEnabled)return;
        const next={...live,status:'paused',backgroundEnabled:false,
          revision:live.revision+1,lastError:{recordIndex:live.processed,
            code:safeError(e),atUtc:now().toISOString()}};
        write(tx,c,k,next,'backgroundPause',live.ownerUid,stamp,live);
      });result.paused++;}catch(error){log('curriculum_import_pause_error',{reason:safeError(error)});}
    }
  }
  return result;
}
module.exports={run,tick,identity,publicJob,checkJob,verifiedPage,key,pageId,claimKeys,seal,
  MAX_PAGES,MAX_ERRORS,TTL};
