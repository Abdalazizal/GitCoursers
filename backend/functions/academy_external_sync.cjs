'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
/** Cloud Scheduler is opt-in: a separately approved operator must enable it
 * and provision both the signed-feed manifest and the Secret Manager token. */
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {defineSecret}=require('firebase-functions/params');
const {logger}=require('firebase-functions');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const L=require('./academy_external_sync_logic.cjs');
const S=require('./academy_external_sync_transaction.cjs');
const db=getFirestore(),authService=getAuth();
const tokenSecret=defineSecret('SHCA_EXTERNAL_SYNC_CREDENTIALS');
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:5,timeoutSeconds:60};
function configured(){return L.readConfig(process.env.SHCA_EXTERNAL_SYNC_CONFIG||'');}
function trusted(){return P.readManifest(process.env.SHCA_EXTERNAL_TRUST_MANIFEST||'[]');}
function rejected(error){
  if(error instanceof HttpsError)throw error;
  const message=String(error?.message||error);
  if(['permission_denied','department_permission_denied'].includes(message))
    throw new HttpsError('permission-denied','department_permission_denied');
  throw new HttpsError('failed-precondition','external_sync_status_unavailable');
}
exports.academyDepartmentExternalSyncStatus=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    if(Object.keys(input).some(k=>!['institutionId','departmentId'].includes(k)))
      throw new Error('invalid_sync_status_request');
    const uid=D.assertActor(request.auth,input.institutionId,'admin');
    D.assertId(input.departmentId);
    const user=await authService.getUser(uid);
    checkInstitutionSession(request.auth,user);
    L.assertServiceUser(user,{serviceUid:uid,institutionId:input.institutionId});
    const p=T.paths(db,input.institutionId,input.departmentId);
    const [catalog,grant]=await Promise.all([p.catalog.get(),
      p.access.doc(T.accessKey(input.departmentId,uid)).get()]);
    if(!catalog.exists||catalog.data().status!=='published'||
      catalog.data().type!=='department'||
      catalog.data().institutionId!==input.institutionId)
      throw new Error('department_not_published');
    D.assertAccess(request.auth,grant.exists?grant.data():null,
      input.departmentId,'view');
    const configs=configured().filter(c=>c.institutionId===input.institutionId&&
      c.departmentId===input.departmentId);
    const statuses=await Promise.all(configs.map(async config=>{
      const doc=await S.refs(db,config).state.get();
      return L.publicStatus(config,doc.exists?doc.data():null);
    }));
    return {scope:'operator_provisioned_signed_feed_status_no_credentials',
      schedulerEnabled:process.env.SHCA_EXTERNAL_SYNC_ENABLED==='true',
      sources:statuses};
  }catch(error){rejected(error);}
});

// There is no scheduler by default. Deploy it only after the provider, IAM,
// authorization, credential secret and approved service identity exist.
if(process.env.SHCA_EXTERNAL_SYNC_ENABLED==='true'){
  exports.academyDepartmentExternalSyncScheduled=onSchedule({
    schedule:'every 30 minutes',timeZone:'Etc/UTC',region:'us-central1',
    timeoutSeconds:540,maxInstances:1,secrets:[tokenSecret],
  },async()=>{
    const configs=configured(),manifest=trusted();
    const results=await S.syncAll({db,configs,manifest,
      credentials:tokenSecret.value(),userLookup:uid=>authService.getUser(uid),
      now:()=>new Date().toISOString(),
      serverTimestamp:()=>FieldValue.serverTimestamp()});
    // Never log URLs, credentials, cursors, students, or signed bodies.
    for(const row of results)logger.info('External signed-feed sync',row);
    if(results.some(r=>r.status==='error'))throw new Error('external_signed_feed_sync_incomplete');
  });
}
