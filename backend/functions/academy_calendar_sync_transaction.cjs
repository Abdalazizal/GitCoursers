'use strict';
const crypto=require('node:crypto');
const CAL=require('./academy_calendar_sync_logic.cjs');
const OA=require('./academy_calendar_oauth.cjs');
const P=require('./academy_calendar_provider.cjs');
const S=require('./academy_daily_schedule_logic.cjs');
const T=require('./academy_daily_schedule_transaction.cjs');
const W=require('./academy_week_control_logic.cjs');
const L=require('./academy_training_assignments_logic.cjs');
const MAX_LINKS=140,MAX_CONFLICTS=30;
const encryptedId=(inst,uid,service)=>CAL.digest([inst,CAL.connectionId(uid,service)]).slice(0,56);
function refs(db,inst){CAL.id(inst);const root=db.collection('institutions').doc(inst);
  return {root,accounts:root.collection('academy_calendar_connections'),
    links:root.collection('academy_calendar_managed_events'),
    reviews:root.collection('academy_calendar_change_reviews'),
    audit:root.collection('academy_calendar_sync_audit')};}
function authorize(auth,inst){L.member(auth,inst,['teacher','admin']);CAL.id(auth.uid);}
function makeLinkId(connId,key){return CAL.digest([connId,key]).slice(0,56);}
function accountRef(db,inst,uid,service){return refs(db,inst).accounts.doc(encryptedId(inst,uid,service));}
function validateAccount(account,inst,uid,service){
  if(!account||account.ownerUid!==uid||account.institutionId!==inst||
    account.provider!==service||account.status!=='connected'||typeof account.cipher!=='string')
    throw Error('calendar_account_not_connected');
  return account;
}
async function token(db,accountRef,inst,uid,service,env,now=Date.now(),fetcher=fetch){
  const snap=await accountRef.get();const account=validateAccount(snap.exists?snap.data():null,inst,uid,service);
  const secrets=OA.decrypt(account.cipher,env);
  if(secrets.expiresAt>now+60000)return {accessToken:secrets.accessToken,account};
  if(!secrets.refreshToken)throw Error('calendar_refresh_token_missing_reconnect');
  const fresh=await OA.refresh(service,secrets.refreshToken,env,fetcher);
  const updated={accessToken:fresh.access_token,refreshToken:fresh.refresh_token||secrets.refreshToken,
    expiresAt:now+Math.min(Math.max(Number(fresh.expires_in)||300,60),36000)*1000};
  await accountRef.update({cipher:OA.encrypt(updated,env),tokenUpdatedAt:new Date(now)});
  return {accessToken:updated.accessToken,account};
}
async function authorizedPlan(db,inst,courseId,weekId,auth){
  const input={institutionId:inst,courseId:CAL.id(courseId),weekId:CAL.id(weekId)};
  const data=await T.list({db,input,auth});
  if(data.needsReview||!data.plan||data.plan.mode!=='published')throw Error('calendar_approved_schedule_required');
  const week=await db.runTransaction(async tx=>T.validWeek(tx,T.refs(db,inst),input));
  if(week.revision!==data.weekRevision)throw Error('calendar_schedule_changed_retry');
  return {plan:S.canonical(data.plan,week.week),week:week.week,
    scheduleRevision:data.scheduleRevision,weekRevision:data.weekRevision};
}
function linkValid(row,connId,expectedKey){if(!row||row.connectionId!==connId||
  row.key!==expectedKey||!CAL.id(row.courseId)||!CAL.id(row.weekId)||
  typeof row.remoteId!=='string'||typeof row.remoteVersion!=='string'||
  !['synced','review'].includes(row.state))throw Error('calendar_link_integrity_failed');return row;}
async function markReview(db,ctx,linkRef,link,reason,remote,expected,serverTimestamp){
  const ref=ctx.reviews.doc(linkRef.id);
  const review={connectionId:link.connectionId,key:link.key,courseId:link.courseId,
    weekId:link.weekId,day:link.day,slotId:link.slotId,reason,
    remote:remote?{start:remote.start,end:remote.end,title:remote.title,
      description:remote.description,location:remote.location,version:remote.version,deleted:remote.deleted}:null,
    original:expected,status:'pending',sourceScheduleRevision:link.scheduleRevision,
    updatedAt:serverTimestamp()};
  await ref.set(review);
  await linkRef.update({state:'review',updatedAt:serverTimestamp()});
}
async function sync({db,input,auth,serverTimestamp=()=>new Date(),env=process.env,
  read=P.read,create=P.create,modify=P.modify,now=Date.now(),fetcher=fetch}){
  const inst=CAL.id(input.institutionId),service=CAL.provider(input.provider);
  authorize(auth,inst);const ctx=refs(db,inst),connId=encryptedId(inst,auth.uid,service);
  const accRef=ctx.accounts.doc(connId);
  // Read-only authorization check before any external request.
  const plan=await authorizedPlan(db,inst,input.courseId,input.weekId,auth);
  if(input.expectedScheduleRevision!==undefined&&input.expectedScheduleRevision!==plan.scheduleRevision)
    throw Error('calendar_schedule_changed_retry');
  const items=CAL.occurrences(plan.plan,plan.week,input.courseId,input.weekId).map(x=>({...x,
    sourceRevision:plan.scheduleRevision}));
  const {accessToken}=await token(db,accRef,inst,auth.uid,service,env,now,fetcher);
  const collection=await ctx.links.where('connectionId','==',connId)
    .where('courseId','==',input.courseId).where('weekId','==',input.weekId)
    .limit(MAX_LINKS+1).get();
  if(collection.size>MAX_LINKS)throw Error('calendar_link_limit');
  const byKey=new Map(collection.docs.map(d=>{const row=d.data();return [row.key,{ref:d.ref,
    value:linkValid(row,connId,row.key)}];}));
  const desired=new Map(items.map(item=>[item.key,item]));
  if(desired.size>MAX_LINKS)throw Error('calendar_link_limit');
  const summary={created:0,updated:0,inSync:0,remoteChanges:0,removed:0,skipped:0,errors:0};
  for(const item of items){
    const linked=byKey.get(item.key),linkRef=ctx.links.doc(makeLinkId(connId,item.key));
    if(!linked){
      const receipt=await create(service,accessToken,item);
      const row={connectionId:connId,key:item.key,courseId:item.courseId,weekId:item.weekId,
        day:item.day,slotId:item.slotId,remoteId:receipt.id,remoteVersion:receipt.version,
        fingerprint:CAL.remoteFingerprint(item),scheduleRevision:plan.scheduleRevision,
        state:'synced',updatedAt:serverTimestamp()};
      await linkRef.create(row);summary.created++;continue;
    }
    const link=linked.value;
    if(linked.ref.id!==linkRef.id)throw Error('calendar_link_identity_mismatch');
    const raw=await read(service,accessToken,link.remoteId);
    if(!raw){if(link.state!=='review')await markReview(db,ctx,linkRef,link,'remote_deleted_requires_review',null,item,serverTimestamp);summary.remoteChanges++;continue;}
    const remote=CAL.normalize(service,raw);
    if(remote.deleted){if(link.state!=='review')await markReview(db,ctx,linkRef,link,'remote_deleted_requires_review',remote,item,serverTimestamp);summary.remoteChanges++;continue;}
    const remFp=CAL.remoteFingerprint(remote),targetFp=CAL.remoteFingerprint(item);
    if(link.state==='review'){
      if(remFp===targetFp){
        await linkRef.update({state:'synced',remoteVersion:remote.version,
          fingerprint:targetFp,scheduleRevision:plan.scheduleRevision,updatedAt:serverTimestamp()});
        const reviewRef=ctx.reviews.doc(linkRef.id);
        await reviewRef.update({status:'resolved_academic_approval',updatedAt:serverTimestamp()});
        summary.inSync++;
      }else summary.skipped++;
      continue;
    }
    if(remote.deleted||remFp!==link.fingerprint){
      const reason=CAL.classify(item,remote,link.fingerprint);
      await markReview(db,ctx,linkRef,link,reason,remote,item,serverTimestamp);
      summary.remoteChanges++;continue;
    }
    if(targetFp===link.fingerprint){summary.inSync++;continue;}
    try{
      const result=await modify(service,accessToken,link.remoteId,item,link.remoteVersion);
      await linkRef.update({remoteVersion:result.version,fingerprint:targetFp,
        scheduleRevision:plan.scheduleRevision,updatedAt:serverTimestamp()});summary.updated++;
    }catch(error){
      if(error.status===412||error.status===409){await markReview(db,ctx,linkRef,link,
        'conflict_both_modified',remote,item,serverTimestamp);summary.remoteChanges++;}
      else throw error;
    }
  }
  for(const link of byKey.values())if(!desired.has(link.value.key)){
    // Never delete a third-party event automatically; approval of archived/deleted
    // academic source is recorded for review and manual remote deletion.
    await markReview(db,ctx,link.ref,link.value,'academic_slot_removed_review_required',null,null,serverTimestamp);
    summary.removed++;
  }
  await ctx.audit.doc().create({connectionId:connId,courseId:input.courseId,
    weekId:input.weekId,actorUid:auth.uid,operation:'reconcile',summary,at:serverTimestamp()});
  return {summary,scope:'managed_approved_events_only_changes_reviewed_not_auto_applied',
    scheduleRevision:plan.scheduleRevision,provider:service};
}
async function reviews({db,input,auth}){
  const inst=CAL.id(input.institutionId),service=CAL.provider(input.provider);
  authorize(auth,inst);const connId=encryptedId(inst,auth.uid,service),ctx=refs(db,inst);
  const snap=await ctx.reviews.where('connectionId','==',connId)
    .where('status','==','pending').limit(MAX_CONFLICTS+1).get();
  if(snap.size>MAX_CONFLICTS)throw Error('calendar_review_limit');
  return {items:snap.docs.map(doc=>({reviewId:doc.id,...doc.data(),connectionId:undefined})),
    scope:'owner_only_managed_event_changes'};
}
/** Manual review -> existing teacher proposal, never direct approved mutation. */
async function proposeRemote({db,input,auth,serverTimestamp=()=>new Date()}){
  const inst=CAL.id(input.institutionId),service=CAL.provider(input.provider);
  authorize(auth,inst);const ctx=refs(db,inst),connId=encryptedId(inst,auth.uid,service);
  const ref=ctx.reviews.doc(CAL.id(input.reviewId)),snap=await ref.get(),row=snap.exists?snap.data():null;
  if(!row||row.connectionId!==connId||row.status!=='pending'||!row.remote||row.remote.deleted)
    throw Error('calendar_review_not_applyable');
  if(row.reason==='academic_slot_removed_review_required')throw Error('calendar_manual_review_only');
  const schedule=await authorizedPlan(db,inst,row.courseId,row.weekId,auth);
  if(schedule.scheduleRevision!==row.sourceScheduleRevision)throw Error('calendar_review_stale_refresh');
  const plan=JSON.parse(JSON.stringify(schedule.plan));
  const wday=(new Date(row.day+'T00:00:00Z').getUTCDay()+6)%7;
  const ordinary=plan.days[wday],existing=plan.exceptions.find(x=>x.date===row.day);
  if(existing?.closed)throw Error('calendar_day_closed_manual_review');
  const available=existing?existing.slots:ordinary.slots;
  const target=available.find(x=>x.id===row.slotId);
  if(!target)throw Error('calendar_slot_changed');
  const localTime=v=>{const ms=Date.parse(v);
    if(!Number.isFinite(ms))throw Error('calendar_remote_datetime_invalid');
    const p=new Intl.DateTimeFormat('en-GB',{timeZone:plan.timezone,year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'}).formatToParts(new Date(ms));
    const o=Object.fromEntries(p.map(x=>[x.type,x.value]));
    if(`${o.year}-${o.month}-${o.day}`!==row.day)throw Error('calendar_remote_day_move_requires_manual_review');
    const seconds=Number(o.hour)*3600+Number(o.minute)*60+Number(o.second);
    if(CAL.exactUtc(row.day,seconds,plan.timezone)!==new Date(ms).toISOString().replace('.000Z','Z'))
      throw Error('calendar_remote_dst_requires_manual_review');
    return seconds;};
  const newStart=localTime(row.remote.start),newEnd=localTime(row.remote.end);
  if(newEnd<=newStart)throw Error('calendar_remote_cross_midnight_requires_manual_review');
  const replacement={...target,startSecond:newStart,endSecond:newEnd,
    title:row.remote.title,description:row.remote.description,location:row.remote.location};
  // Override just one date rather than changing every weekly occurrence.
  const items=available.map(x=>x.id===target.id?replacement:x);
  if(existing)existing.slots=items;
  else plan.exceptions.push({date:row.day,closed:false,reason:'تغيير موعد مستورد من التقويم الخارجي',slots:items});
  if(plan.exceptions.length>S.MAX_EXCEPTIONS)throw Error('calendar_exception_limit_manual_review');
  const canonical=S.canonical(plan,schedule.week);
  // T.propose revalidates all links against the actual approved week.
  const out=await T.propose({db,input:{institutionId:inst,courseId:row.courseId,
    weekId:row.weekId,expectedWeekRevision:schedule.weekRevision,
    expectedScheduleRevision:schedule.scheduleRevision,plan:canonical,
    reason:'مراجعة التغيير الوارد من التقويم الخارجي'},auth,serverTimestamp});
  await ref.update({status:'proposed',requestId:out.requestId,updatedAt:serverTimestamp()});
  return {requestId:out.requestId,status:'pending_independent_academic_approval'};
}
async function keepLocal({db,input,auth,env=process.env,now=Date.now(),
  read=P.read,modify=P.modify,fetcher=fetch}){
  const inst=CAL.id(input.institutionId),service=CAL.provider(input.provider);
  authorize(auth,inst);const ctx=refs(db,inst),connId=encryptedId(inst,auth.uid,service);
  const reviewRef=ctx.reviews.doc(CAL.id(input.reviewId)),snapshot=await reviewRef.get();
  const row=snapshot.exists?snapshot.data():null;
  if(!row||row.connectionId!==connId||row.status!=='pending'||
    !row.remote||row.remote.deleted||row.reason==='academic_slot_removed_review_required')
    throw Error('calendar_review_not_applyable');
  const plan=await authorizedPlan(db,inst,row.courseId,row.weekId,auth);
  if(plan.scheduleRevision!==row.sourceScheduleRevision)
    throw Error('calendar_review_stale_refresh');
  const event=CAL.occurrences(plan.plan,plan.week,row.courseId,row.weekId)
    .find(x=>x.key===row.key);
  if(!event)throw Error('calendar_local_event_missing');
  const linkRef=ctx.links.doc(input.reviewId),linkSnap=await linkRef.get();
  const link=linkSnap.exists?linkSnap.data():null;
  if(!link||link.connectionId!==connId||link.state!=='review')
    throw Error('calendar_link_integrity_failed');
  const {accessToken}=await token(db,ctx.accounts.doc(connId),inst,auth.uid,service,env,now,fetcher);
  const raw=await read(service,accessToken,link.remoteId);
  if(!raw)throw Error('calendar_external_event_removed_manual_review');
  const remote=CAL.normalize(service,raw);
  if(remote.deleted||remote.version!==row.remote.version)
    throw Error('calendar_remote_changed_review_again');
  const result=await modify(service,accessToken,link.remoteId,event,remote.version);
  await linkRef.update({state:'synced',remoteVersion:result.version,
    fingerprint:CAL.remoteFingerprint(event),scheduleRevision:plan.scheduleRevision,
    updatedAt:new Date(now)});
  await reviewRef.update({status:'resolved_keep_academic',reviewedByUid:auth.uid,
    updatedAt:new Date(now)});
  return {status:'synced_academic_schedule_preserved'};
}
async function acknowledge({db,input,auth}){
  const inst=CAL.id(input.institutionId),service=CAL.provider(input.provider);
  authorize(auth,inst);const ctx=refs(db,inst),connId=encryptedId(inst,auth.uid,service);
  const ref=ctx.reviews.doc(CAL.id(input.reviewId));
  await db.runTransaction(async tx=>{
    const snap=await tx.get(ref),row=snap.exists?snap.data():null;
    if(!row||row.connectionId!==connId||row.status!=='pending')throw Error('calendar_review_not_found');
    tx.update(ref,{status:'dismissed',reviewedByUid:auth.uid,updatedAt:new Date()});
  });return {status:'dismissed'};
}
module.exports={refs,encryptedId,authorize,validateAccount,makeLinkId,token,
  authorizedPlan,sync,reviews,proposeRemote,keepLocal,acknowledge};
