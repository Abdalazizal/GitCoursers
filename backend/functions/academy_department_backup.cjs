'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
/** Opt-in scheduled export to a separately provisioned private Cloud Storage
 * bucket. Never performs automatic restore or grants client read access. */
const {randomUUID}=require('node:crypto');
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore}=require('firebase-admin/firestore');
const {getStorage}=require('firebase-admin/storage');
const {getAuth}=require('firebase-admin/auth');
const {logger}=require('firebase-functions');
const T=require('./academy_department_enterprise_transaction.cjs');
const D=require('./academy_department_enterprise_logic.cjs');
const B=require('./academy_department_backup_logic.cjs');
const db=getFirestore();
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:30};
async function snapshotScope(scope){
  const p=T.paths(db,scope.institutionId,scope.departmentId);
  const catalog=await p.catalog.get();
  if(!catalog.exists||catalog.data().status!=='published'||
    catalog.data().type!=='department'||catalog.data().institutionId!==scope.institutionId)
    throw new Error('backup_department_not_published');
  const records={};
  for(const [collection,limit] of Object.entries(B.COLLECTIONS)){
    const result=await p.root.collection(collection)
      .where('departmentId','==',scope.departmentId).limit(limit+1).get();
    if(result.size>limit)throw new Error('backup_collection_limit');
    records[collection]=result.docs.map(doc=>({id:doc.id,value:JSON.parse(JSON.stringify(doc.data()))}));
  }
  // Refuse to archive a forged latest state even if the document is readable.
  const audit=new Map(records.academy_department_audit.map(e=>[e.id,e.value]));
  for(const entry of records.academy_department_records){
    const row=entry.value;
    if(!D.auditMatches(row,audit.get(`${row.recordId}_r${row.revision}`)))
      throw new Error('backup_audit_integrity_failed');
  }
  const attendanceAudit=new Map(records.academy_department_attendance_audit.map(e=>[e.id,e.value]));
  for(const entry of records.academy_department_attendance){
    const row=entry.value;
    if(entry.id!==row.recordId||!D.auditMatches(row,
      attendanceAudit.get(`${row.recordId}_r${row.revision}`)))
      throw new Error('backup_attendance_audit_integrity_failed');
  }
  // Re-check document revisions to detect changes while reading collections.
  // This is not a multi-collection point-in-time database snapshot.
  for(const entry of records.academy_department_records){
    const latest=await p.records.doc(entry.id).get();
    if(!latest.exists||D.digestState(latest.data())!==D.digestState(entry.value))
      throw new Error('backup_concurrent_revision');
  }
  for(const entry of records.academy_department_attendance){
    const latest=await p.root.collection('academy_department_attendance').doc(entry.id).get();
    if(!latest.exists||D.digestState(latest.data())!==D.digestState(entry.value))
      throw new Error('backup_attendance_concurrent_revision');
  }
  return B.sealSnapshot({...scope,records,asOf:new Date().toISOString()});
}
async function backupOne(scope,bucket){
  const p=T.paths(db,scope.institutionId,scope.departmentId);
  const state=p.root.collection('academy_department_backup_state').doc(scope.departmentId);
  const at=new Date().toISOString();
  try{
    const sealed=await snapshotScope(scope);
    const objectKey=`institutions/${scope.institutionId}/departments/${scope.departmentId}/`+
      `${at.slice(0,10)}/${randomUUID()}.json`;
    const body=JSON.stringify({sha256:sealed.sha256,payload:sealed.payload});
    await bucket.file(objectKey).save(body,{resumable:false,contentType:'application/json',
      preconditionOpts:{ifGenerationMatch:0},metadata:{metadata:{sha256:sealed.sha256}}});
    await state.set({schemaVersion:1,institutionId:scope.institutionId,
      departmentId:scope.departmentId,status:'success',lastAttemptAt:at,
      lastSuccessfulAt:at,sha256:sealed.sha256,objectKey,counts:sealed.counts,
      lastErrorCode:null},{merge:true});
    return {status:'success',departmentId:scope.departmentId};
  }catch(error){
    const known=['backup_collection_limit','backup_audit_integrity_failed',
      'backup_attendance_audit_integrity_failed','backup_attendance_concurrent_revision',
      'backup_concurrent_revision','backup_too_large','backup_department_not_published'];
    const errorCode=known.includes(error?.message)?error.message:'backup_failed';
    await state.set({schemaVersion:1,institutionId:scope.institutionId,
      departmentId:scope.departmentId,status:'error',lastAttemptAt:at,
      lastErrorCode:errorCode},{merge:true});
    logger.error('Department backup failed',{institutionId:scope.institutionId,
      departmentId:scope.departmentId,errorCode});
    return {status:'error',departmentId:scope.departmentId,errorCode};
  }
}
exports.academyDepartmentBackupStatus=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId'].includes(k)))
      throw new Error('invalid_backup_request');
    D.assertActor(request.auth,input.institutionId,'admin');
    const p=T.paths(db,input.institutionId,input.departmentId);
    const [user,catalog,grant]=await Promise.all([
      getAuth().getUser(request.auth.uid),p.catalog.get(),
      p.access.doc(T.accessKey(input.departmentId,request.auth.uid)).get()]);
    checkInstitutionSession(request.auth,user);
    if(user.disabled||!user.emailVerified||user.customClaims?.institutionId!==input.institutionId||
      user.customClaims?.role!=='admin')throw new Error('permission_denied');
    if(!catalog.exists||catalog.data().status!=='published'||
      catalog.data().type!=='department'||catalog.data().institutionId!==input.institutionId)
      throw new Error('department_not_published');
    D.assertAccess(request.auth,grant.exists?grant.data():null,input.departmentId,'approve');
    const status=await p.root.collection('academy_department_backup_state')
      .doc(input.departmentId).get();
    const row=status.exists?status.data():null;
    if(row&&(row.institutionId!==input.institutionId||row.departmentId!==input.departmentId))
      throw new Error('backup_scope_mismatch');
    const enabled=process.env.SHCA_DEPARTMENT_BACKUP_ENABLED==='true';
    return {scope:'operator_opt_in_external_bucket_only',
      enabled,health:B.healthOfBackup(row,new Date().toISOString(),enabled),
      status:row?.status||'never_run',lastAttemptAt:row?.lastAttemptAt||null,
      lastSuccessfulAt:row?.lastSuccessfulAt||null,
      lastErrorCode:row?.lastErrorCode||null,
      sha256:row?.sha256||null,counts:row?.counts||{}};
  }catch(error){
    if(['permission_denied','department_permission_denied'].includes(error?.message))
      throw new HttpsError('permission-denied','permission_denied');
    throw new HttpsError('failed-precondition','backup_status_unavailable');
  }
});
if(process.env.SHCA_DEPARTMENT_BACKUP_ENABLED==='true'){
  exports.academyDepartmentBackupScheduled=onSchedule({schedule:'every day 02:00',
    timeZone:'Etc/UTC',region:'us-central1',timeoutSeconds:540,maxInstances:1},async()=>{
    const scopes=B.readConfig(process.env.SHCA_DEPARTMENT_BACKUP_CONFIG||'');
    const bucketName=B.assertBackupBucket(process.env.SHCA_DEPARTMENT_BACKUP_BUCKET,
      getStorage().app.options.storageBucket);
    const bucket=getStorage().bucket(bucketName);
    const outcomes=[];
    for(const scope of scopes)outcomes.push(await backupOne(scope,bucket));
    if(outcomes.some(o=>o.status==='error'))
      throw new Error('institutional_department_backup_incomplete');
    logger.info('Department operational backups completed',{count:outcomes.length});
  });
  exports.academyDepartmentBackupHealthScheduled=onSchedule({schedule:'every 6 hours',
    timeZone:'Etc/UTC',region:'us-central1',timeoutSeconds:240,maxInstances:1},async()=>{
    const scopes=B.readConfig(process.env.SHCA_DEPARTMENT_BACKUP_CONFIG||'');
    let unhealthy=0;
    for(const scope of scopes){
      const state=await db.collection('institutions').doc(scope.institutionId)
        .collection('academy_department_backup_state').doc(scope.departmentId).get();
      const health=B.healthOfBackup(state.exists?state.data():null,
        new Date().toISOString(),true);
      if(health.severity==='critical'){
        unhealthy++;
        logger.error('Institutional backup health alert',{
          institutionId:scope.institutionId,departmentId:scope.departmentId,
          errorCode:health.code});
      }
    }
    if(unhealthy)throw new Error('institutional_department_backup_health_critical');
  });
}
module.exports.snapshotScope=snapshotScope;
module.exports.backupOne=backupOne;
