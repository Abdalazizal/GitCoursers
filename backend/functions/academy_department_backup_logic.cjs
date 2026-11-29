'use strict';
/** A separately configured object-store backup for institutional department
 * documents. No connection credentials, tokens, or secrets belong here. */
const {createHash}=require('node:crypto');
const D=require('./academy_department_enterprise_logic.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const LEGACY_COLLECTIONS={
  academy_department_records:300,academy_department_access:300,
  academy_department_audit:2500,academy_department_memberships:600,
  academy_department_cohort_counters:300,
};
const COLLECTIONS={...LEGACY_COLLECTIONS,
  academy_department_attendance:1500,
  academy_department_attendance_audit:6000};
function readConfig(raw){
  if(typeof raw!=='string'||raw.length>30000)throw new Error('invalid_backup_config');
  let value;
  try{value=JSON.parse(raw);}catch(_){throw new Error('invalid_backup_config');}
  if(!Array.isArray(value)||value.length<1||value.length>30)
    throw new Error('invalid_backup_config');
  const keys=new Set();
  for(const row of value){
    if(!row||Object.keys(row).sort().join(',')!=='departmentId,institutionId')
      throw new Error('invalid_backup_config');
    D.assertInstitution(row.institutionId);D.assertId(row.departmentId);
    const key=`${row.institutionId}/${row.departmentId}`;
    if(keys.has(key))throw new Error('duplicate_backup_scope');
    keys.add(key);
  }
  return value;
}
function assertBackupBucket(bucket,defaultBucket){
  if(typeof bucket!=='string'||bucket.length<3||bucket.length>222||
    !/^[a-z0-9][a-z0-9_.-]+[a-z0-9]$/.test(bucket)||
    bucket===defaultBucket)throw new Error('backup_bucket_not_independent');
  return bucket;
}
function sealSnapshot({institutionId,departmentId,records,asOf,schemaVersion=2}){
  D.assertInstitution(institutionId);D.assertId(departmentId);
  if(typeof asOf!=='string'||!Number.isFinite(Date.parse(asOf)))
    throw new Error('invalid_backup_clock');
  if(![1,2].includes(schemaVersion))throw new Error('invalid_backup_schema');
  const scope=schemaVersion===1?LEGACY_COLLECTIONS:COLLECTIONS;
  if(!records||Object.keys(records).sort().join(',')!==Object.keys(scope).sort().join(','))
    throw new Error('invalid_backup_collections');
  const sorted={};
  for(const [collection,limit] of Object.entries(scope)){
    const entries=records[collection];
    if(!Array.isArray(entries)||entries.length>limit||
      entries.some(e=>!e||!e.id||!e.value||
        e.value.institutionId!==institutionId||e.value.departmentId!==departmentId))
      throw new Error('backup_scope_or_size_invalid');
    if(new Set(entries.map(e=>D.assertId(e.id))).size!==entries.length)
      throw new Error('duplicate_backup_record');
    sorted[collection]=[...entries].sort((a,b)=>a.id.localeCompare(b.id));
  }
  const payload={schemaVersion,kind:'department_operational_backup',
    institutionId,departmentId,asOf,collections:sorted};
  const bytes=P.canonicalJson(payload);
  if(Buffer.byteLength(bytes,'utf8')>8*1024*1024)throw new Error('backup_too_large');
  const sha256=createHash('sha256').update(bytes).digest('hex');
  return {payload,sha256,counts:Object.fromEntries(Object.entries(sorted)
    .map(([key,value])=>[key,value.length]))};
}
function verifySnapshot(envelope){
  if(!envelope||typeof envelope.sha256!=='string'||
    !/^[a-f0-9]{64}$/.test(envelope.sha256)||!envelope.payload||
    ![1,2].includes(envelope.payload.schemaVersion)||
    envelope.payload.kind!=='department_operational_backup')
    throw new Error('invalid_backup_envelope');
  const computed=sealSnapshot({...envelope.payload,
    records:envelope.payload.collections});
  if(computed.sha256!==envelope.sha256)throw new Error('backup_integrity_failed');
  return computed;
}
function healthOfBackup(row,now,enabled){
  if(!enabled)return {severity:'unconfigured',code:'backup_not_enabled'};
  const time=Date.parse(now);
  if(!Number.isFinite(time))throw new Error('invalid_backup_clock');
  if(row?.status==='error')return {severity:'critical',code:row.lastErrorCode||'backup_failed'};
  const latest=Date.parse(row?.lastSuccessfulAt||'');
  if(!Number.isFinite(latest))return {severity:'critical',code:'backup_never_succeeded'};
  if(time-latest>36*3600000||latest-time>5*60000)
    return {severity:'critical',code:'backup_stale'};
  return {severity:'ok',code:'backup_fresh'};
}
module.exports={COLLECTIONS,LEGACY_COLLECTIONS,readConfig,assertBackupBucket,sealSnapshot,
  verifySnapshot,healthOfBackup};
