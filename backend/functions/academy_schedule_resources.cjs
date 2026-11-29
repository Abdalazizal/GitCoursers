'use strict';
/** V6.42: atomic reservations for governed daily schedules (NOT an attendance sheet).
 * Each approved resource + calendar day is serialized by one Firestore document.
 * If different time zones are used for the same resource/day the operation
 * fails closed rather than silently comparing incompatible wall-clock seconds.
 */
const crypto=require('node:crypto');
const W=require('./academy_week_control_logic.cjs');
const KINDS=['cohort','staff','resource'];
const MAX_RESOURCE_DAYS=48, MAX_OCCURRENCES=240, MAX_BOOKINGS_PER_DAY=90;
function hash(v){return crypto.createHash('sha256').update(JSON.stringify(v)).digest('hex');}
function ledgerId(inst,kind,id,date){return crypto.createHash('sha256').update(
  `${inst}\u0000${kind}\u0000${id}\u0000${date}`).digest('hex');}
function dateRange(week){
  if(!week.startOn||!week.endOn)throw Error('schedule_resource_dates_required');
  const days=[];
  for(let ms=Date.parse(week.startOn+'T00:00:00Z'),end=Date.parse(week.endOn+'T00:00:00Z');ms<end;ms+=86400000){
    days.push(new Date(ms).toISOString().slice(0,10));
    if(days.length>7)throw Error('schedule_resource_date_limit');
  }
  return days;
}
function occurrences(plan,week,scheduleId,courseId){
  if(plan.mode!=='published'||!([...plan.days,...(plan.exceptions||[])]
    .some(day=>(day.slots||[]).some(s=>s.visible&&KINDS.some(kind=>s[kind==='resource'?'resourceId':kind+'Id'])))))return [];
  const overrides=new Map((plan.exceptions||[]).map(e=>[e.date,e]));
  const rows=[];
  for(const date of dateRange(week)){
    const day=new Date(date+'T00:00:00Z').getUTCDay();
    const weekday=(day+6)%7;
    const d=plan.days[weekday],ex=overrides.get(date);
    const slots=ex?(ex.closed?[]:ex.slots):(d?.enabled?d.slots:[]);
    for(const s of slots){
      if(!s.visible)continue;
      for(const kind of KINDS){
        const field=kind==='resource'?'resourceId':`${kind}Id`,id=s[field];
        if(!id)continue;
        rows.push({date,kind,id,timezone:plan.timezone,scheduleId,courseId,
          slotId:s.id,sessionId:s.sessionId||'',startSecond:s.startSecond,endSecond:s.endSecond});
      }
    }
  }
  if(rows.length>MAX_OCCURRENCES)throw Error('schedule_resource_occurrence_limit');
  return rows;
}
function group(rows,inst){const group=new Map();for(const row of rows){
  const key=ledgerId(inst,row.kind,row.id,row.date);
  if(!group.has(key))group.set(key,{kind:row.kind,resourceId:row.id,date:row.date,
    timezone:row.timezone,bookings:[]});
  group.get(key).bookings.push({scheduleId:row.scheduleId,courseId:row.courseId,
    slotId:row.slotId,startSecond:row.startSecond,endSecond:row.endSecond});
}return group;}
function digest(row){return hash([row.institutionId,row.recordId,row.kind,row.resourceId,
  row.date,row.timezone,row.bookings]);}
function validateLedger(row,inst,key){
  if(!row||row.institutionId!==inst||row.recordId!==key||!KINDS.includes(row.kind)||
    !W.ID.test(row.resourceId||'')||row.recordId!==ledgerId(inst,row.kind,row.resourceId,row.date)||
    !/^\d{4}-\d{2}-\d{2}$/.test(row.date)||!Array.isArray(row.bookings)||
    row.bookings.length>MAX_BOOKINGS_PER_DAY||
    row.bookings.some(b=>!W.ID.test(b.slotId)||!W.ID.test(b.courseId)||
      typeof b.scheduleId!=='string'||!Number.isSafeInteger(b.startSecond)||
      !Number.isSafeInteger(b.endSecond)||b.startSecond<0||b.endSecond>86400||
      b.startSecond>=b.endSecond)||row.digest!==digest(row))
    throw Error('schedule_resource_integrity_failed');
  return row;
}
function noCollisions(bookings){
  const sorted=[...bookings].sort((a,b)=>a.startSecond-b.startSecond||a.endSecond-b.endSecond);
  for(let i=1;i<sorted.length;i++)if(sorted[i].startSecond<sorted[i-1].endSecond)
    throw Error('schedule_resource_conflict');
  if(sorted.length>MAX_BOOKINGS_PER_DAY)throw Error('schedule_resource_capacity_limit');
}
/** Reuses immutable resource scope and latest department digital audit. */
async function verifyBindings(tx,root,departmentId,plan){
  const ids=new Map();
  for(const day of [...plan.days,...plan.exceptions])for(const s of day.slots||[]){
    if(!s.visible||plan.mode!=='published'||('enabled' in day&&day.enabled!==true)||day.closed===true)continue;
    for(const kind of KINDS){const field=kind==='resource'?'resourceId':`${kind}Id`;
      if(s[field])ids.set(`${kind}:${s[field]}`,{kind,id:s[field]});}
  }
  if(ids.size>24)throw Error('schedule_resource_catalog_limit');
  // Construct the audited path explicitly; an Admin SDK transaction never trusts
  // a display-only location string as an institutional resource identity.
  for(const {kind,id} of ids.values()){
    const ref=root.collection('academy_department_records').doc(id);
    const snap=await tx.get(ref),row=snap.exists?snap.data():null;
    if(!row||row.recordId!==id||row.type!==kind||row.institutionId!==root.id||
      row.departmentId!==departmentId||row.current?.active!==true||
      (kind==='staff'&&!['teacher','head'].includes(row.current.role))||
      (kind==='resource'&&!['classroom','lab','online','equipment'].includes(row.current.kind)))
      throw Error('schedule_resource_not_approved');
    const audit=await tx.get(root.collection('academy_department_audit')
      .doc(`${row.recordId}_r${row.revision}`));
    const D=require('./academy_department_enterprise_logic.cjs');
    if(!audit.exists||!D.auditMatches(row,audit.data()))
      throw Error('schedule_resource_audit_failed');
  }
}
/** Caller invokes after every read and before any transaction write. */
async function reconcile(tx,root,oldPlan,newPlan,week,courseId,weekId,oldWeek=week){
  const scheduleId=W.key(courseId,weekId);
  const previous=oldPlan?occurrences(oldPlan,oldWeek,scheduleId,courseId):[];
  const updated=occurrences(newPlan,week,scheduleId,courseId);
  const oldGroups=group(previous,root.id),newGroups=group(updated,root.id);
  const keys=new Set([...oldGroups.keys(),...newGroups.keys()]);
  if(keys.size>MAX_RESOURCE_DAYS)throw Error('schedule_resource_day_limit');
  const changes=[];
  for(const key of [...keys].sort()){
    const ref=root.collection('academy_schedule_resource_days').doc(key),snap=await tx.get(ref);
    const before=snap.exists?validateLedger(snap.data(),root.id,key):null;
    const previousItems=oldGroups.get(key)?.bookings||[];
    if(previousItems.length){
      if(!before)throw Error('schedule_resource_existing_claim_missing');
      const stored=before.bookings.filter(b=>b.scheduleId===scheduleId);
      if(hash(stored)!==hash(previousItems))throw Error('schedule_resource_existing_claim_changed');
    }else if(before?.bookings.some(b=>b.scheduleId===scheduleId))
      throw Error('schedule_resource_existing_claim_changed');
    const nextGroup=newGroups.get(key);
    const nextBookings=[...(before?.bookings||[]).filter(b=>b.scheduleId!==scheduleId),
      ...(nextGroup?.bookings||[])];
    if(nextBookings.length){
      const timezone=nextGroup?.timezone||before?.timezone;
      if(before&&before.timezone!==timezone)throw Error('schedule_resource_timezone_conflict');
      noCollisions(nextBookings);
      const basis=nextGroup||oldGroups.get(key);
      const row={recordId:key,institutionId:root.id,kind:basis.kind,
        resourceId:basis.resourceId,date:basis.date,timezone,bookings:nextBookings};
      row.digest=digest(row);changes.push({ref,row});
    }else if(before)changes.push({ref,row:null});
  }
  return {changes,bookedOccurrences:updated.length,resourceDays:keys.size};
}
function write(tx,changes){for(const item of changes){
  if(item.row)tx.set(item.ref,item.row);else tx.delete(item.ref);
}}
module.exports={KINDS,MAX_RESOURCE_DAYS,MAX_OCCURRENCES,dateRange,occurrences,
  ledgerId,digest,validateLedger,noCollisions,reconcile,write,verifyBindings};
