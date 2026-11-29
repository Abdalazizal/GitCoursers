'use strict';
const test=require('node:test');const assert=require('node:assert/strict');
const L=require('../functions/academy_curriculum_import_logic.cjs');
const T=require('../functions/academy_curriculum_import_transaction.cjs');
const inst='school_1',owner={uid:'teacher_1',token:{role:'teacher',institutionId:inst,email_verified:true}},
  reviewer={uid:'admin_2',token:{role:'admin',institutionId:inst,email_verified:true}},
  sameAdmin={uid:'admin_1',token:{role:'admin',institutionId:inst,email_verified:true}},
  outsider={uid:'outsider',token:{role:'admin',institutionId:'different',email_verified:true}};
class Doc {constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}collection(x){return new Col(this.db,`${this.path}/${x}`);}}
class Col {constructor(db,path){this.db=db;this.path=path;}doc(id){return new Doc(this.db,`${this.path}/${id||this.db.auto++}`);}where(){return new Query(this.db,this.path);}}
class Query{constructor(db,path){this.db=db;this.path=path;}limit(){return this;}where(){return this;}}
class DB {
  constructor(){this.docs=new Map();this.auto=1;this.transactions=0;}
  collection(x){return new Col(this,x);} seed(path,val){this.docs.set(path,structuredClone(val));}
  snap(ref){const value=this.docs.get(ref.path);return {id:ref.id,exists:value!==undefined,data:()=>structuredClone(value)};}
  async runTransaction(cb){this.transactions++;let wrote=false;const changes=[];
    const tx={get:async ref=>{if(wrote)throw Error('read_after_write');if(ref instanceof Query)return {docs:[],size:0};return this.snap(ref);},
      create:(ref,data)=>{wrote=true;changes.push(['create',ref,data]);},
      set:(ref,data)=>{wrote=true;changes.push(['set',ref,data]);},
      update:(ref,data)=>{wrote=true;changes.push(['update',ref,data]);},
      delete:ref=>{wrote=true;changes.push(['delete',ref]);}};
    const result=await cb(tx);
    for(const [op,ref] of changes)if(op==='create'&&this.docs.has(ref.path))throw Error('already_exists');
    for(const [op,ref,value] of changes){if(op==='delete')this.docs.delete(ref.path);
      else this.docs.set(ref.path,op==='update'?{...this.docs.get(ref.path),...structuredClone(value)}:structuredClone(value));}
    return result;
  }
}

const S=require('../functions/academy_curriculum_import_specialized.cjs');
const J=require('../functions/academy_curriculum_import_jobs.cjs');
const now=()=>new Date('2026-11-22T14:00:00Z');
const field=(id)=>({type:'field',recordId:id,title:'منهج '+id});
function act(db,auth,action,extra={}){return J.run({db,auth,now,serverTimestamp:()=>1234,
 input:{action,institutionId:inst,jobId:'job_1',...extra}});}
async function ready(db,records=[field('f_1')],pages=1){
 let job=(await act(db,owner,'jobStart',{expectedPages:pages,sourceLabel:'المناهج المحلية'})).job;
 for(let i=0;i<pages;i++)job=(await act(db,owner,'jobAppend',
   {expectedRevision:job.revision,records:records.slice(i*12,(i+1)*12)})).job;
 job=(await act(db,owner,'jobSubmit',{expectedRevision:job.revision})).job;
 job=(await act(db,reviewer,'jobApprove',{ownerUid:owner.uid,
    expectedRevision:job.revision,reason:'مراجعة اعتماد أكاديمي مستقل'})).job;
 return (await act(db,owner,'jobResume',{expectedRevision:job.revision})).job;
}
test('V6.58 accepts genuine unit, week, skill and prerequisite drafts only',()=>{
 const validUnit={type:'unit',recordId:'unit_3',courseId:'course_1',
   title:'وحدة تجريبية',outcome:'إتقان التعلم',durationSeconds:3600};
 const policy='pr_'+'a'.repeat(22);
 const validWeek={type:'week',recordId:'week_1',courseId:'course_1',
   week:{weekId:'week_1',unitId:'unit_3',order:1,title:'الأسبوع الأول',
   mode:'draft',targetSeconds:300,lessonIds:[]}};
 const validSkill={type:'skill',recordId:'skill_1',courseId:'course_1',
  profile:{kind:'skill',domain:'المجال',title:'التحليل',outcomes:['فهم'],
  rubric:[{id:'criterion_1',title:'تقييم',weight:100}],
  levels:[{title:'متقن',threshold:100}],lessonIds:[],quizIds:[],prerequisiteIds:[]}};
 const validPolicy={type:'prerequisite',recordId:policy,courseId:'course_1',
  profile:{title:'متطلب مراجعة',targetType:'lesson',targetId:'lesson_1',
    strategy:'all',effect:'block',conditions:[{type:'lesson',id:'lesson_2'}]}};
 assert.deepEqual(new Set([validUnit,validWeek,validSkill,validPolicy]
   .map(x=>S.normalize(x).type)),S.TYPES);
 assert.equal(require('../functions/academy_curriculum_import_logic.cjs')
   .records([validUnit,validWeek,validSkill,validPolicy],inst).length,4);
 assert.throws(()=>S.normalize({...validUnit,status:'published'}),/invalid_record/);
 assert.throws(()=>S.normalize({...validWeek,week:{...validWeek.week,mode:'published'}}),/must_be_draft/);
 assert.throws(()=>S.normalize({...validPolicy,profile:{...validPolicy.profile,replacesPolicyId:policy}}),/self|replacement/);
});
test('V6.58 large job appends immutable pages and never publishes automatically',async()=>{
 const db=new DB();const rows=Array.from({length:14},(_,i)=>field('f_'+i));
 let job=await ready(db,rows,2);assert.equal(job.total,14);assert.equal(job.pageCount,2);
 for(let i=0;i<14;i++){
   const r=await act(db,owner,'jobAdvance',{expectedRevision:job.revision});
   assert.equal(r.failed,undefined);job=r.job;
 }
 assert.equal(job.status,'completed');assert.equal(job.processed,14);
 assert.equal(db.docs.get(`institutions/${inst}/academy_catalog/f_0`).status,'draft');
 assert.equal([...db.docs.keys()].filter(x=>x.includes('academy_curriculum_import_job_pages/')).length,2);
});
test('V6.58 creator cannot approve or append after independent approval',async()=>{
 const db=new DB();let job=(await act(db,owner,'jobStart',
  {expectedPages:1,sourceLabel:'مقرر دراسي'})).job;
 await assert.rejects(act(db,owner,'jobSubmit',{expectedRevision:1}),/incomplete/);
 job=(await act(db,owner,'jobAppend',{expectedRevision:1,records:[field('f_1')]})).job;
 job=(await act(db,owner,'jobSubmit',{expectedRevision:job.revision})).job;
 await assert.rejects(act(db,owner,'jobApprove',{expectedRevision:job.revision,
  reason:'اعتماد صاحب الاستيراد'}),/permission_denied|separation_of_duties/);
 job=(await act(db,reviewer,'jobApprove',{ownerUid:owner.uid,expectedRevision:job.revision,
  reason:'اعتماد مستقل للمنهج'})).job;
 await assert.rejects(act(db,owner,'jobAppend',{expectedRevision:job.revision,
  records:[field('f_2')]}),/invalid_transition/);
});
test('V6.58 transaction failure pauses current row without losing progress, can retry',async()=>{
 const db=new DB();let job=await ready(db);
 db.seed(`institutions/${inst}/academy_catalog/f_1`,{recordId:'f_1'});
 let result=await act(db,owner,'jobAdvance',{expectedRevision:job.revision});
 assert.equal(result.failed,true);assert.equal(result.job.status,'paused');
 assert.equal(result.job.processed,0);assert.equal(result.job.errors,1);
 const errors=await act(db,owner,'jobErrors',{from:1});
 assert.equal(errors.items[0].recordIndex,0);
 db.docs.delete(`institutions/${inst}/academy_catalog/f_1`);
 job=(await act(db,owner,'jobResume',{expectedRevision:result.job.revision})).job;
 job=(await act(db,owner,'jobAdvance',{expectedRevision:job.revision})).job;
 assert.equal(job.status,'completed');assert.equal(job.processed,1);
});
test('V6.58 rejects tampered page, job or receipt without catalog mutation',async()=>{
 const db=new DB();let job=await ready(db);
 const k=J.key(inst,owner.uid,'job_1');
 const path=`institutions/${inst}/academy_curriculum_import_job_pages/${J.pageId(k,0)}`;
 const original=db.docs.get(path);db.seed(path,{...original,records:[field('tamper')]});
 await assert.rejects(act(db,owner,'jobAdvance',{expectedRevision:job.revision}),
   /curriculum_job_page_integrity_failed/);
 assert.equal(db.docs.has(`institutions/${inst}/academy_catalog/f_1`),false);
});
test('V6.58 refuses duplicate rows in page and version conflicts',async()=>{
 const db=new DB();await act(db,owner,'jobStart',
 {expectedPages:1,sourceLabel:'المناهج القديمة'});
 await assert.rejects(act(db,owner,'jobAppend',{expectedRevision:1,
   records:[field('f_1'),field('f_1')]}),/invalid_record/);
 await assert.rejects(act(db,owner,'jobAppend',{expectedRevision:99,
   records:[field('f_1')]}),/revision_conflict/);
 assert.equal((await act(db,owner,'jobStatus')).job.pageCount,0);
});
test('V6.58 background identity must be active and tied to owning institution',()=>{
 const row={ownerUid:'teacher_1',institutionId:inst};
 const user={uid:'teacher_1',emailVerified:true,disabled:false,
   customClaims:{role:'teacher',institutionId:inst}};
 assert.equal(J.identity(user,row).uid,owner.uid);
 assert.throws(()=>J.identity({...user,disabled:true},row),/revoked/);
 assert.throws(()=>J.identity({...user,customClaims:{role:'admin',institutionId:'foreign'}},row),/revoked/);
});

test('V6.58 semantic and ID duplicates across pages are rejected',async()=>{
 const db=new DB();let j=(await act(db,owner,'jobStart',
   {expectedPages:2,sourceLabel:'محتوى دراسي'})).job;
 j=(await act(db,owner,'jobAppend',{expectedRevision:j.revision,
   records:[field('f_1')]})).job;
 await assert.rejects(act(db,owner,'jobAppend',{expectedRevision:j.revision,
   records:[field('f_1')]}),/duplicate_across_pages/);
 await assert.rejects(act(db,owner,'jobAppend',{expectedRevision:j.revision,
   records:[{...field('f_2'),title:'منهج f_1'}]}),/duplicate_across_pages/);
 assert.equal((await act(db,owner,'jobStatus')).job.pageCount,1);
});

test('V6.58 imported unit enters original independently reviewed unit-request engine',async()=>{
 const db=new DB();
 db.seed(`institutions/${inst}/academy_catalog/course_1`,{
   recordId:'course_1',institutionId:inst,type:'course',parentId:'program_1',
   status:'published',revision:1,outline:[],plannedSeconds:0,title:'دورة منشورة',
   courseCode:'COURSE1',entryRequirements:'',learningOutcomes:['فهم'],
   instructors:['المعلم'],level:'beginner',deliveryMode:'self_paced',
   completionPercent:80,lastEditorUid:owner.uid
 });
 let job=await ready(db,[{type:'unit',recordId:'unit_1',courseId:'course_1',
   title:'الوحدة المستوردة',outcome:'إتقان المفاهيم',durationSeconds:2500}]);
 const r=await act(db,owner,'jobAdvance',{expectedRevision:job.revision});
 assert.equal(r.failed,undefined);assert.equal(r.job.status,'completed');
 assert.equal(r.job.handoff.handoff.status,'submitted_for_separate_review');
 assert.deepEqual(db.docs.get(`institutions/${inst}/academy_catalog/course_1`).outline,[]);
 const proposals=[...db.docs.entries()].filter(([key])=>key.includes('/academy_unit_change_requests/'));
 assert.equal(proposals.length,1);assert.equal(proposals[0][1].status,'submitted');
});
