'use strict';
const {checkInstitutionSession}=require('./academy_institution_live_session.cjs');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const T=require('./academy_competencies_transaction.cjs');
const Rubric=require('./academy_competency_rubric_transaction.cjs');
const Cohort=require('./academy_competency_cohort_transaction.cjs');
const Evidence=require('./academy_competency_evidence_transaction.cjs');
const {getStorage}=require('firebase-admin/storage');
const History=require('./academy_competency_history.cjs');
const Criterion=require('./academy_competency_criterion_links.cjs');
const Compare=require('./academy_competency_official_compare.cjs');
const CohortGaps=require('./academy_competency_cohort_gaps_transaction.cjs');
exports.academyCompetencies=onCall({region:'us-central1',enforceAppCheck:true,
  maxInstances:10,timeoutSeconds:60},async request=>{
  try{
    if(!request.auth?.uid)throw Error('permission_denied');
    const user=await getAuth().getUser(request.auth.uid);
    checkInstitutionSession(request.auth,user);
    assertTrustedIdentity(user,request.auth,request.data?.institutionId);
    const params={db:getFirestore(),input:request.data||{},auth:request.auth,
      serverTimestamp:()=>FieldValue.serverTimestamp(),storage:getStorage()};
    const action=String(request.data?.action||'');
    return await (action==='officialFormativeCompare'?Compare.run(params):
      action.startsWith('criterion')?Criterion.run(params):
      action.startsWith('cohortGap')?CohortGaps.run(params):
      action.startsWith('cohortHistory')?History.run(params):
      action.startsWith('evidence')?Evidence.run(params):
      action.startsWith('rubric')?Rubric.run(params):
      action.startsWith('cohort')?Cohort.run(params):T.run(params));
  }catch(e){const msg=String(e?.message||'competencies_failed');
    const code=['permission_denied','separation_of_duties','department_permission_denied'].includes(msg)?'permission-denied':
      msg==='revision_conflict'?'aborted':'failed-precondition';
    throw new HttpsError(code,/^[a-z][a-z_]+$/.test(msg)?msg:'competencies_failed');
  }
});
