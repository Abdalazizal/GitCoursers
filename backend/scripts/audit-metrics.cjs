'use strict';
/** Admin-only, read-only integrity check. Never repairs/exports student records.
 * Execute with Application Default Credentials and an explicit project ID.
 * Logs only status and changed field names, never scores or private content.
 */
async function run(argv=process.argv.slice(2),env=process.env) {
  const uid=argv[0];
  const project=argv.find(x=>x.startsWith('--project='))?.slice(10);
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(uid||'') ||
      !/^[a-z][a-z0-9-]{4,60}$/.test(project||'') ||
      project !== env.GOOGLE_CLOUD_PROJECT ||
      argv.some(x => x === '--apply' || x === '--repair')) {
    throw new Error('Read-only audit requires uid and matching --project; writes are denied');
  }
  const {initializeApp,applicationDefault}=require('firebase-admin/app');
  const {getFirestore,AggregateField}=require('firebase-admin/firestore');
  const {getAuth}=require('firebase-admin/auth');
  const {assessMetricsHealth}=require('../functions/metrics_health.cjs');
  initializeApp({credential:applicationDefault(),projectId:project});
  const owner=await getAuth().getUser(uid);
  if(owner.disabled || !owner.emailVerified || !owner.customClaims?.institutionId) {
    throw new Error('Not an active verified institution account');
  }
  const root=getFirestore().collection('users').doc(uid);
  const tasks=root.collection('verified_tasks');
  const assessments=root.collection('verified_assessments').where('status','==','verified');
  const enrollments=root.collection('verified_enrollments');
  const [all,done,grades,active,metric]=await Promise.all([
    tasks.count().get(),tasks.where('done','==',true).count().get(),
    assessments.aggregate({count:AggregateField.count(),
      averageScore:AggregateField.average('percent')}).get(),
    enrollments.where('status','==','active').count().get(),
    root.collection('studio_metrics').doc('current').get(),
  ]);
  const published=metric.exists?metric.data():null;
  const result=assessMetricsHealth({
    sources:{tasks:all.data().count,completed:done.data().count,
      courses:active.data().count,verifiedResults:grades.data().count,
      averageScore:grades.data().averageScore},
    published,nowMs:Date.now(),expectedUid:uid,
  });
  if(published && published.ownerUid!==uid) throw new Error('Metrics ownership mismatch');
  console.log(JSON.stringify({mode:'READ ONLY',uid,project,status:result.status,
    fields:result.fields}));
  if(!['fresh','unavailable'].includes(result.status)) process.exitCode=3;
  return result.status;
}
if(require.main===module) run().catch(e=>{console.error(e.message);process.exitCode=1;});
module.exports={run};
