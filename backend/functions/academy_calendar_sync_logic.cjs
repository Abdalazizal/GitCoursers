'use strict';
/** Conflict-safe, bounded, managed-event synchronisation. No personal-calendar crawl. */
const crypto=require('node:crypto');
const VALID_ID=/^[A-Za-z0-9_-]{1,128}$/;
const PROVIDERS=new Set(['google','microsoft']);
const MAX_EVENTS=140;
function id(v){if(typeof v!=='string'||!VALID_ID.test(v))throw Error('calendar_identifier_invalid');return v;}
function provider(p){if(!PROVIDERS.has(p))throw Error('calendar_provider_invalid');return p;}
function digest(v){return crypto.createHash('sha256').update(JSON.stringify(v)).digest('hex');}
function connectionId(uid,service){return digest([id(uid),provider(service)]).slice(0,56);}
function eventKey(courseId,weekId,date,slotId){return digest([id(courseId),id(weekId),date,id(slotId)]).slice(0,56);}
function validDate(v){if(typeof v!=='string'||!/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(v))throw Error('calendar_date_invalid');const d=new Date(v+'T00:00:00Z');if(!Number.isFinite(d.getTime())||d.toISOString().slice(0,10)!==v)throw Error('calendar_date_invalid');return v;}
const formatterCache=new Map(),offsetCache=new Map();
function zoneFormatter(zone){if(formatterCache.has(zone))return formatterCache.get(zone);
  let result;try{result=new Intl.DateTimeFormat('en-GB',{timeZone:zone,year:'numeric',
    month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'});
  }catch{throw Error('calendar_timezone_invalid');}
  if(formatterCache.size>24)formatterCache.clear();formatterCache.set(zone,result);return result;}
function localParts(ms,zone){const p=zoneFormatter(zone).formatToParts(new Date(ms));return Object.fromEntries(p.map(x=>[x.type,x.value]));}
function zoneOffsets(date,zone){const cacheKey=zone+'|'+date;
  if(offsetCache.has(cacheKey))return offsetCache.get(cacheKey);
  const noon=Date.parse(`${date}T12:00:00Z`),offsets=new Set();
  for(const d of [-86400000,-43200000,0,43200000,86400000]){
    const test=noon+d,p=localParts(test,zone);
    const represented=Date.parse(`${p.year}-${p.month}-${p.day}T${p.hour}:${p.minute}:${p.second}Z`);
    offsets.add(represented-test);
  }
  if(offsetCache.size>512)offsetCache.clear();const values=[...offsets];offsetCache.set(cacheKey,values);
  return values;
}
/** Wall time -> UTC, fail closed for DST skipped/duplicated local times. */
function exactUtc(date,seconds,zone){validDate(date);if(!Number.isSafeInteger(seconds)||seconds<0||seconds>86400)throw Error('calendar_time_invalid');
  if(seconds===86400){date=new Date(Date.parse(date+'T00:00:00Z')+86400000).toISOString().slice(0,10);seconds=0;}
  zoneFormatter(zone);
  const h=Math.floor(seconds/3600),m=Math.floor(seconds%3600/60),s=seconds%60;
  const naive=Date.parse(`${date}T${String(h).padStart(2,'0')}:${String(m).padStart(2,'0')}:${String(s).padStart(2,'0')}Z`);
  const offsets=zoneOffsets(date,zone);
  const valid=[];for(const offset of offsets){const ms=naive-offset,p=localParts(ms,zone);
    if(`${p.year}-${p.month}-${p.day}`===date&&+p.hour===h&&+p.minute===m&&+p.second===s)valid.push(ms);}
  const unique=[...new Set(valid)];
  if(unique.length===0)throw Error('calendar_nonexistent_local_time');
  if(unique.length>1)throw Error('calendar_ambiguous_local_time');
  return new Date(unique[0]).toISOString().replace('.000Z','Z');
}
function occurrences(plan,week,courseId,weekId){
  if(plan.mode!=='published'||!['published','scheduled'].includes(week.mode)||!week.startOn||!week.endOn)return [];
  const from=Date.parse(validDate(week.startOn)+'T00:00:00Z'),until=Date.parse(validDate(week.endOn)+'T00:00:00Z');
  if(until<=from||until-from>8*86400000)throw Error('calendar_week_window_invalid');
  const exceptions=new Map((plan.exceptions||[]).map(x=>[x.date,x])),out=[],keys=new Set();
  for(let ms=from;ms<until;ms+=86400000){
    const day=new Date(ms).toISOString().slice(0,10),wday=(new Date(ms).getUTCDay()+6)%7;
    const ex=exceptions.get(day),ordinary=plan.days[wday];
    const slots=ex?(ex.closed?[]:ex.slots):(ordinary.enabled?ordinary.slots:[]);
    for(const slot of slots){if(!slot.visible)continue;
      const start=exactUtc(day,slot.startSecond,plan.timezone),end=exactUtc(day,slot.endSecond,plan.timezone);
      const key=eventKey(courseId,weekId,day,slot.id);
      if(Date.parse(end)<=Date.parse(start))throw Error('calendar_time_invalid');
      if(keys.has(key))throw Error('calendar_duplicate_event');
      keys.add(key);
      out.push({key,courseId,weekId,day,slotId:slot.id,start,end,
        title:slot.title,description:slot.description||'',location:slot.location||'',
        sourceRevision:0});
      if(out.length>MAX_EVENTS)throw Error('calendar_event_limit');
    }
  }
  return out;
}
function remoteFingerprint(event){return digest([event.start,event.end,event.title,event.description,event.location]);}
function expectedEvent(providerName,event){provider(providerName);
  const managedId=`shca${event.key}`;
  return providerName==='google'?{
    id:managedId,summary:event.title,description:event.description,location:event.location,
    start:{dateTime:event.start,timeZone:'UTC'},end:{dateTime:event.end,timeZone:'UTC'},
    extendedProperties:{private:{shcaKey:event.key}},
  }:{subject:event.title,body:{contentType:'text',content:event.description},
    location:{displayName:event.location},
    start:{dateTime:event.start.replace(/Z$/,''),timeZone:'UTC'},
    end:{dateTime:event.end.replace(/Z$/,''),timeZone:'UTC'},
    transactionId:managedId};
}
function normalize(providerName,row){provider(providerName);
  if(!row||typeof row!=='object')throw Error('calendar_remote_invalid');
  const datetime=v=>{if(typeof v!=='string')throw Error('calendar_remote_datetime_invalid');
    const ms=Date.parse(v);if(!Number.isFinite(ms))throw Error('calendar_remote_datetime_invalid');return new Date(ms).toISOString().replace('.000Z','Z');};
  if(providerName==='google'){
    if(row.status==='cancelled')return {deleted:true,start:null,end:null,title:'',description:'',location:'',version:row.etag||''};
    if(row.start?.date||row.end?.date)throw Error('calendar_all_day_event_requires_manual_review');
    return {start:datetime(row.start?.dateTime),end:datetime(row.end?.dateTime),title:row.summary||'',
      description:row.description||'',location:row.location||'',version:row.etag||'',deleted:row.status==='cancelled'};
  }
  const dt=v=>{if(!v||typeof v.dateTime!=='string')throw Error('calendar_remote_datetime_invalid');
    // Ask Graph for UTC and refuse ambiguous/offsetless provider conversions.
    if(v.timeZone!=='UTC'&&v.timeZone!=='Etc/UTC')throw Error('calendar_graph_timezone_review_required');
    return datetime(v.dateTime.endsWith('Z')?v.dateTime:v.dateTime+'Z');};
  return {start:dt(row.start),end:dt(row.end),title:row.subject||'',
    description:row.body?.content||'',location:row.location?.displayName||'',
    version:row['@odata.etag']||row.changeKey||'',deleted:!!row['@removed']||row.isCancelled===true};
}
function classify(expected,remote,lastExportFingerprint){
  if(remote.deleted)return 'remote_deleted_requires_review';
  const actual=remoteFingerprint(remote),local=remoteFingerprint(expected);
  if(actual===local)return 'in_sync';
  if(lastExportFingerprint&&actual!==lastExportFingerprint&&local!==lastExportFingerprint)
    return 'conflict_both_modified';
  return 'remote_modified_requires_review';
}
module.exports={id,provider,digest,connectionId,eventKey,validDate,exactUtc,
  occurrences,remoteFingerprint,expectedEvent,normalize,classify};
