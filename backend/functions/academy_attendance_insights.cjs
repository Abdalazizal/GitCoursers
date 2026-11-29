'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldPath}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const D=require('./academy_department_enterprise_logic.cjs');
const L=require('./academy_attendance_insights_logic.cjs');
const firestore=getFirestore(),authService=getAuth();
const Engine=require('./academy_attendance_insights_transaction.cjs');
const OPTIONS={region:'us-central1',enforceAppCheck:true,maxInstances:10,timeoutSeconds:60};
function fail(e){const code=String(e?.message||e);
  if(['permission_denied','department_permission_denied'].includes(code))
    throw new HttpsError('permission-denied',code);
  throw new HttpsError('failed-precondition',code.startsWith('Firebase')?
    'Institutional attendance service unavailable':code);
}
exports.academyDepartmentAttendanceInsights=onCall(OPTIONS,async request=>{
  try{
    const input=request.data||{};
    L.request(input);
    D.assertActor(request.auth,input.institutionId,'admin');
    const account=await authService.getUser(request.auth.uid);
    checkInstitutionSession(request.auth,account);
    if(account.disabled||!account.emailVerified||
      account.customClaims?.institutionId!==input.institutionId||
      account.customClaims?.role!=='admin')throw Error('permission_denied');
    return await Engine.report({db:firestore,input,auth:request.auth,
      documentIdField:FieldPath.documentId()});
  }catch(e){fail(e);}
});

