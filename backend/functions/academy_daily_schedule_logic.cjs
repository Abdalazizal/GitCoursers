'use strict';
/** V6.41: independently governed daily timetable for an approved course week.
 * Seconds since local wall-clock midnight (without timezone conversion).
 * Dates are ISO calendar dates; no DST arithmetic is performed on clock slots.
 * Academic lesson access still goes through the existing trusted lesson service.
 */
const crypto=require('node:crypto');
const W=require('./academy_week_control_logic.cjs');
const ID=W.ID;
const TYPES=new Set(['lesson','review','assignment','quiz','meeting','focus','break','personal','other']);
const COLORS=new Set(['navy','gold','violet','teal','blue','green','amber','rose','slate']);
const MODES=new Set(['draft','published','hidden','archived']);
const MAX_DAILY_SLOTS=24,MAX_EXCEPTIONS=14;
function text(v,max,required=false){
  if(typeof v!=='string'||v.length>max||(required&&v.trim().length<2))throw Error('schedule_text_invalid');
  return v.trim();
}
function seconds(v,max=86400){
  if(!Number.isSafeInteger(v)||v<0||v>max)throw Error('schedule_time_invalid');
  return v;
}
function validDate(v){return typeof v==='string'&&/^\d{4}-\d\d-\d\d$/.test(v)&&
  !Number.isNaN(Date.parse(`${v}T00:00:00Z`))&&new Date(`${v}T00:00:00Z`).toISOString().slice(0,10)===v;}
function isoDay(date){return (new Date(`${date}T00:00:00Z`).getUTCDay()+6)%7;}
function canonicalSlot(slot){
  if(!slot||typeof slot!=='object'||Array.isArray(slot))throw Error('schedule_slot_invalid');
  const id=W.identifier(slot.id),startSecond=seconds(slot.startSecond,86399),
    endSecond=seconds(slot.endSecond),type=slot.type,track=slot.track??'main',
    lessonId=slot.lessonId??'',visible=slot.visible??true,
    cohortId=slot.cohortId??'',staffId=slot.staffId??'',resourceId=slot.resourceId??'',
    sessionId=slot.sessionId??'',
    color=slot.color??'navy',reminderBeforeSeconds=seconds(slot.reminderBeforeSeconds??0,86400);
  if(endSecond<=startSecond||!TYPES.has(type)||!ID.test(track)||
    (lessonId!==''&&!ID.test(lessonId))||
    [cohortId,staffId,resourceId,sessionId].some(v=>v!==''&&!ID.test(v))||
    (sessionId!==''&&(!cohortId||!staffId||!resourceId))||
    typeof visible!=='boolean'||
    !COLORS.has(color)||!Number.isSafeInteger(slot.points??0)||
    (slot.points??0)<0||(slot.points??0)>1000)throw Error('schedule_slot_invalid');
  const title=text(slot.title,120,true),description=text(slot.description??'',350),
    location=text(slot.location??'',140);
  if(type==='lesson'&&!lessonId)throw Error('schedule_lesson_link_required');
  return {id,type,startSecond,endSecond,track,title,description,location,
    lessonId,cohortId,staffId,resourceId,sessionId,color,visible,points:slot.points??0,reminderBeforeSeconds};
}
function checkSlots(slots,week){
  if(!Array.isArray(slots)||slots.length>MAX_DAILY_SLOTS)throw Error('schedule_slot_limit');
  const rows=slots.map(canonicalSlot),seen=new Set(),perTrack=new Map();
  for(const slot of rows){
    if(seen.has(slot.id))throw Error('schedule_duplicate_slot');seen.add(slot.id);
    if(slot.lessonId&&!week.lessonIds.includes(slot.lessonId))throw Error('schedule_lesson_not_in_week');
    const arr=perTrack.get(slot.track)||[];arr.push(slot);perTrack.set(slot.track,arr);
  }
  for(const entries of perTrack.values()){
    entries.sort((a,b)=>a.startSecond-b.startSecond||a.endSecond-b.endSecond);
    for(let i=1;i<entries.length;i++)if(entries[i].startSecond<entries[i-1].endSecond)
      throw Error('schedule_time_conflict');
  }
  return rows.sort((a,b)=>a.startSecond-b.startSecond||a.track.localeCompare(b.track));
}
function canonical(plan,week){
  if(!plan||typeof plan!=='object'||Array.isArray(plan)||
    !week||!Array.isArray(week.lessonIds)||JSON.stringify(plan).length>55000)
    throw Error('invalid_daily_schedule');
  const mode=plan.mode??'draft';
  if(!MODES.has(mode)||!Array.isArray(plan.days)||plan.days.length!==7)
    throw Error('invalid_daily_schedule');
  const days=plan.days.map((row,idx)=>{
    if(!row||row.day!==idx||typeof row.enabled!=='boolean')throw Error('schedule_days_invalid');
    const title=text(row.title??'',90),notes=text(row.notes??'',400);
    const slots=checkSlots(row.slots??[],week);
    return {day:idx,enabled:row.enabled,title,notes,slots};
  });
  const input=plan.exceptions??[];
  if(!Array.isArray(input)||input.length>MAX_EXCEPTIONS)throw Error('schedule_exception_limit');
  const dates=new Set();
  const exceptions=input.map(ex=>{
    if(!ex||!validDate(ex.date)||!week.startOn||!week.endOn||
      ex.date<week.startOn||ex.date>=week.endOn||dates.has(ex.date)||
      typeof ex.closed!=='boolean')throw Error('schedule_exception_invalid');
    dates.add(ex.date);
    const reason=text(ex.reason??'',200,true),slots=checkSlots(ex.slots??[],week);
    if(ex.closed&&slots.length)throw Error('schedule_exception_invalid');
    return {date:ex.date,day:isoDay(ex.date),closed:ex.closed,reason,slots};
  }).sort((a,b)=>a.date.localeCompare(b.date));
  const timezone=text(plan.timezone??'UTC',64,true);
  try{new Intl.DateTimeFormat('en-US',{timeZone:timezone});}
  catch{throw Error('schedule_timezone_invalid');}
  return {mode,timezone,
    title:text(plan.title??'جدولي الأسبوعي',120,true),
    notes:text(plan.notes??'',700),days,exceptions};
}
function digest(plan){return crypto.createHash('sha256').update(JSON.stringify(plan)).digest('hex');}
function key(courseId,weekId){return W.key(courseId,weekId);}
function receiptDigest(row){return crypto.createHash('sha256').update(JSON.stringify([
  row.recordId,row.institutionId,row.courseId,row.weekId,row.revision,row.weekRevision,
  row.planDigest,row.lastReviewerUid,row.sourceRequestId])).digest('hex');}
function requestDigest(row){return crypto.createHash('sha256').update(JSON.stringify([
  row.recordId,row.institutionId,row.courseId,row.weekId,row.weekRevision,
  row.baseRevision,row.requestedByUid,row.reason,row.planDigest])).digest('hex');}
function validateRow(row,inst,courseId,weekId){
  if(!row||row.recordId!==key(courseId,weekId)||row.institutionId!==inst||
    row.courseId!==courseId||row.weekId!==weekId||
    !Number.isSafeInteger(row.revision)||row.revision<1||
    !Number.isSafeInteger(row.weekRevision)||row.weekRevision<1||
    row.planDigest!==digest(row.plan)||row.stateDigest!==receiptDigest(row)||
    !ID.test(row.lastReviewerUid||'')||!ID.test(row.sourceRequestId||''))
    throw Error('schedule_integrity_failed');
  return row;
}
function validateRequest(row,inst,courseId,id){
  if(!row||row.recordId!==id||row.institutionId!==inst||row.courseId!==courseId||
    !ID.test(row.weekId||'')||!ID.test(row.requestedByUid||'')||
    !['submitted','approved','rejected','cancelled'].includes(row.status)||
    !Number.isSafeInteger(row.revision)||row.revision<1||row.revision>2||
    !Number.isSafeInteger(row.weekRevision)||row.weekRevision<1||
    !Number.isSafeInteger(row.baseRevision)||row.baseRevision<0||
    typeof row.reason!=='string'||row.reason.length<8||row.reason.length>600||
    digest(row.plan)!==row.planDigest||requestDigest(row)!==row.requestDigest)
    throw Error('schedule_request_integrity_failed');
  return row;
}
function counts(plan){
  const result={days:plan.days.filter(x=>x.enabled).length,slots:0,visible:0,
    totalSeconds:0,byType:{},byDay:[],tracks:new Set(),exceptions:plan.exceptions.length};
  for(const day of plan.days){
    let dailySeconds=0;
    for(const slot of day.enabled?day.slots:[]){result.slots++;if(slot.visible)result.visible++;
      dailySeconds+=slot.endSecond-slot.startSecond;
      result.totalSeconds+=slot.endSecond-slot.startSecond;
      result.byType[slot.type]=(result.byType[slot.type]||0)+1;
      result.tracks.add(slot.track);
    }
    result.byDay.push({day:day.day,enabled:day.enabled,slots:day.enabled?day.slots.length:0,
      totalSeconds:dailySeconds});
  }
  return {...result,tracks:[...result.tracks].sort()};
}
const csvCell=require('./safe_csv.cjs').cell;
function csv(plan,courseId,weekId){
  const headers=['courseId','weekId','date','day','type','id','track','startSecond',
    'endSecond','durationSeconds','title','description','location','lessonId','color',
    'visible','points','reminderBeforeSeconds','cohortId','staffId','resourceId','sessionId','dayNote','exceptionReason'];
  const rows=[headers];
  for(const day of plan.days)if(day.enabled)for(const slot of day.slots){
    rows.push([courseId,weekId,'',day.day,slot.type,slot.id,slot.track,
      slot.startSecond,slot.endSecond,slot.endSecond-slot.startSecond,slot.title,
      slot.description,slot.location,slot.lessonId,slot.color,slot.visible,
      slot.points,slot.reminderBeforeSeconds,slot.cohortId,slot.staffId,slot.resourceId,slot.sessionId,day.notes,'']);
  }
  for(const ex of plan.exceptions){
    if(ex.closed)rows.push([courseId,weekId,ex.date,ex.day,'closed','','',0,0,0,
      ex.reason,'','','','',false,0,0,'','','','','',ex.reason]);
    else for(const slot of ex.slots)rows.push([courseId,weekId,ex.date,ex.day,slot.type,
      slot.id,slot.track,slot.startSecond,slot.endSecond,slot.endSecond-slot.startSecond,
      slot.title,slot.description,slot.location,slot.lessonId,slot.color,
      slot.visible,slot.points,slot.reminderBeforeSeconds,slot.cohortId,slot.staffId,slot.resourceId,slot.sessionId,'',ex.reason]);
  }
  return '\uFEFF'+rows.map(row=>row.map(csvCell).join(',')).join('\r\n');
}
function studentPlan(plan){
  const strip=slot=>{const {cohortId,staffId,resourceId,sessionId,...publicSlot}=slot;return publicSlot;};
  return {...plan,days:plan.days.map(day=>({...day,
  title:day.enabled?day.title:'يوم غير متاح',
  slots:day.enabled?day.slots.filter(slot=>slot.visible).map(strip):[],notes:day.enabled?day.notes:''})),
  exceptions:plan.exceptions.map(ex=>({...ex,slots:ex.slots.filter(s=>s.visible).map(strip)}))};}
/** One-way iCalendar export. TZID timestamps retain the plan's wall-clock
 * interpretation; external calendar two-way synchronization is NOT provided.
 * A UID is stable per slot and occurrence; CRLF, folding, escaping prevent
 * malformed calendar entries and injected extra VEVENT/VEVENT properties.
 */
function icsEscape(value){return String(value??'').replace(/\\/g,'\\\\')
  .replace(/\r\n|\n|\r/g,'\\n').replace(/;/g,'\\;').replace(/,/g,'\\,');}
function icsFold(line){const chars=[...line];const lines=[];let part='',bytes=0;
  for(const ch of chars){const n=Buffer.byteLength(ch,'utf8');if(bytes+n>73){
    lines.push(part);part=' '+ch;bytes=1+n;
  }else{part+=ch;bytes+=n;}}
  lines.push(part);return lines.join('\r\n');}
function icsCalendar(plan,week,courseId,weekId){
  if(!week.startOn||!week.endOn)throw Error('schedule_ics_dates_required');
  const tz=plan.timezone;
  const lines=['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//Smart Horizons Academy//Weekly Schedule//AR',
    'CALSCALE:GREGORIAN','METHOD:PUBLISH','X-WR-TIMEZONE:'+icsEscape(tz),
    'X-WR-CALNAME:'+icsEscape(plan.title)];
  const start=Date.parse(week.startOn+'T00:00:00Z');
  const end=Date.parse(week.endOn+'T00:00:00Z');
  if(!Number.isFinite(start)||!Number.isFinite(end)||(end-start)/86400000>7)
    throw Error('schedule_ics_dates_invalid');
  const exceptions=new Map(plan.exceptions.map(x=>[x.date,x]));
  for(let n=start;n<end;n+=86400000){
    const date=new Date(n).toISOString().slice(0,10);
    const dayIndex=(new Date(n).getUTCDay()+6)%7;
    const ex=exceptions.get(date),day=plan.days[dayIndex];
    const slots=ex?(ex.closed?[]:ex.slots):(day.enabled?day.slots:[]);
    for(const slot of slots){if(!slot.visible)continue;
      const d=date.replace(/-/g,'');
      const clock=s=>`${String(Math.floor(s/3600)).padStart(2,'0')}`+
        `${String(Math.floor((s%3600)/60)).padStart(2,'0')}`+
        `${String(s%60).padStart(2,'0')}`;
      const uid=crypto.createHash('sha256').update([courseId,weekId,date,slot.id].join('|')).digest('hex')+'@smart-horizons.invalid';
      lines.push('BEGIN:VEVENT','UID:'+uid,
        `DTSTART;TZID=${tz}:${d}T${clock(slot.startSecond)}`,
        // Use a date rollover for the 24:00:00 boundary.
        `DTEND;TZID=${tz}:${slot.endSecond===86400?new Date(n+86400000).toISOString().slice(0,10).replace(/-/g,''):d}T${clock(slot.endSecond===86400?0:slot.endSecond)}`,
        'SUMMARY:'+icsEscape(slot.title),'DESCRIPTION:'+icsEscape(slot.description),
        'LOCATION:'+icsEscape(slot.location),'CATEGORIES:'+icsEscape(slot.type),
        'END:VEVENT');
    }
  }
  lines.push('END:VCALENDAR');
  return lines.map(icsFold).join('\r\n')+'\r\n';
}
module.exports={MAX_DAILY_SLOTS,MAX_EXCEPTIONS,canonical,canonicalSlot,checkSlots,
  key,digest,receiptDigest,requestDigest,validateRow,validateRequest,counts,csv,
  studentPlan,isoDay,icsCalendar,icsEscape,icsFold};
