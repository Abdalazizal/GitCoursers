'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const D=require('../functions/academy_learning_hall_discussion_logic.cjs');
const Discussion=require('../functions/academy_learning_hall_discussion_transaction.cjs');
const S=require('../functions/academy_learning_hall_sessions_logic.cjs');
const Live=require('../functions/academy_learning_hall_sessions_transaction.cjs');
const people={
  student:{uid:'student_one',token:{role:'student',email_verified:true,institutionId:'campus001'}},
  other:{uid:'student_two',token:{role:'student',email_verified:true,institutionId:'campus001'}},
  teacher:{uid:'teacher_one',token:{role:'teacher',email_verified:true,institutionId:'campus001'}},
  admin:{uid:'admin_one',token:{role:'admin',email_verified:true,institutionId:'campus001'}},
  outsider:{uid:'else_one',token:{role:'student',email_verified:true,institutionId:'otherCampus'}},
};
const scope={institutionId:'campus001',courseId:'course001',lessonId:'lesson001',cohortId:'cohort001'};
function fake(){
  const memory=new Map();let serial=0;
  const ref=(key)=>({key,id:key.split('/').at(-1),collection:(name)=>collection(`${key}/${name}`)});
  const collection=key=>({doc:id=>ref(`${key}/${id||`auto_${++serial}`}`),
    where:(field,op,value)=>query(key,[[field,value]]),
    orderBy:()=>query(key)});
  const query=(key,conditions=[],after=null,limit=10000)=>({key,conditions,after,limitValue:limit,
    where(field,op,value){return query(key,[...conditions,[field,value]],after,limit);},
    orderBy(){return query(key,conditions,after,limit);},
    startAfter(id){return query(key,conditions,typeof id==='string'?id:id.id,limit);},
    limit(n){return query(key,conditions,after,n);}});
  const db={collection,runTransaction:async work=>{
    const writes=[];
    const tx={get:async target=>{
      if('conditions' in target){
        const prefix=target.key+'/';
        const docs=[...memory].filter(([key,row])=>key.startsWith(prefix)&&
          !key.slice(prefix.length).includes('/')&&
          target.conditions.every(([k,v])=>row[k]===v)&&
          (!target.after||key.slice(prefix.length)>target.after))
          .sort(([a],[b])=>a.localeCompare(b)).slice(0,target.limitValue)
          .map(([key,row])=>({id:key.slice(prefix.length),data:()=>structuredClone(row)}));
        return {docs,size:docs.length};
      }
      return {exists:memory.has(target.key),data:()=>structuredClone(memory.get(target.key))};
    },create:(r,v)=>writes.push(['create',r.key,v]),set:(r,v)=>writes.push(['set',r.key,v])};
    const response=await work(tx);
    for(const [kind,key,val] of writes){
      if(kind==='create'&&memory.has(key))throw Error('duplicate');
      memory.set(key,structuredClone(val));
    }
    return response;
  }};
  return {db,memory};
}
function discussionFixture(){const f=fake();let blocked=false;
  const call=(input,auth=people.student)=>Discussion.runLearningHallDiscussion({
    db:f.db,auth,input:{...scope,...input},
    authorize:async(tx,root,a,r,role)=>{
      if(blocked)throw Error('discussion_disabled_by_policy');
      return {proof:role==='student'?{enrollmentRecordId:'enrolled_001'}:null};},
    now:()=>new Date('2026-11-22T16:00:00Z')});
  return {...f,call,block:()=>blocked=true};}
function liveFixture(current='2026-11-22T16:00:00Z'){const f=fake();let blocked=false;
  const call=(input,auth=people.teacher,at=current)=>Live.runLearningHallSessions({
    db:f.db,auth,input:{...scope,...input},now:()=>new Date(at),
    authorizeAccess:async()=>{if(blocked)throw Error('live_sessions_disabled_by_policy');}});
  return {...f,call,block:()=>blocked=true};}
const textBody='سؤالي: كيف نستخدم هذه الفكرة في حل مثال جديد؟';

test('discussion contracts reject HTML, links, unexpected keys, wrong scope',()=>{
  for(const text of ['<script>alert(1)</script>','https://evil.invalid', 'ab','x'.repeat(1501)])
    assert.throws(()=>D.request({...scope,action:'post',text}),/text/);
  assert.throws(()=>D.request({...scope,action:'post',text:textBody,grade:100}),/request/);
  assert.throws(()=>D.request({...scope,cohortId:'../../x',action:'list'}),/scope/);
  assert.notEqual(D.threadId('course001','lesson001','cohort001'),D.threadId('course001','lesson001','cohort002'));
});
test('student post is pending and invisible to peers before teacher approval',async()=>{
  const f=discussionFixture();
  const post=await f.call({action:'post',text:textBody});
  assert.equal(post.item.status,'pending');
  assert.equal((await f.call({action:'list'})).items.length,1);
  assert.equal((await f.call({action:'list'},people.other)).items.length,0);
  await assert.rejects(f.call({action:'moderate',postId:post.item.id,
    expectedRevision:1,decision:'approve',reason:'نقاش مناسب للتعلم'}),/permission_denied/);
  const approved=await f.call({action:'moderate',postId:post.item.id,
    expectedRevision:1,decision:'approve',reason:'محتوى تعليمي واضح'},people.teacher);
  assert.equal(approved.item.status,'published');
  const publicList=await f.call({action:'list'},people.other);
  assert.equal(publicList.items.length,1);
  assert.equal(publicList.items[0].authorLabel,'مشارك');
  assert.equal('ownerUid' in publicList.items[0],false);
});
test('discussion pending edit and remove require ownership and CAS',async()=>{
  const f=discussionFixture(),post=(await f.call({action:'post',text:textBody})).item;
  await assert.rejects(f.call({action:'edit',postId:post.id,expectedRevision:1,
    text:'صياغة معدّلة للسؤال الدراسي'},people.other),/permission_denied/);
  const changed=await f.call({action:'edit',postId:post.id,expectedRevision:1,
    text:'صياغة معدّلة للسؤال الدراسي'});
  assert.equal(changed.item.revision,2);
  await assert.rejects(f.call({action:'remove',postId:post.id,expectedRevision:1}),/revision_conflict/);
  assert.equal((await f.call({action:'remove',postId:post.id,expectedRevision:2})).item.status,'deleted');
});
test('approved discussion permits reporting once and staff hiding',async()=>{
  const f=discussionFixture(),post=(await f.call({action:'post',text:textBody})).item;
  await f.call({action:'moderate',postId:post.id,expectedRevision:1,
    decision:'approve',reason:'محتوى ملائم للدرس'},people.teacher);
  const report={action:'report',postId:post.id,reason:'هذا الرد يحتاج مراجعة تحريرية'};
  assert.equal((await f.call(report,people.other)).reported,true);
  await assert.rejects(f.call(report,people.other),/report_duplicate/);
  await assert.rejects(f.call(report),/permission_denied/);
  await f.call({action:'moderate',postId:post.id,expectedRevision:2,
    decision:'hide',reason:'تمت مراجعة بلاغ الطالب'},people.teacher);
  assert.equal((await f.call({action:'list'},people.other)).items.length,0);
});
test('discussion quota prevents flood and policy disabled fails closed',async()=>{
  const f=discussionFixture();for(let n=0;n<10;n++)await f.call({action:'post',text:textBody});
  await assert.rejects(f.call({action:'post',text:textBody}),/daily_limit/);
  f.block();await assert.rejects(f.call({action:'list'}),/disabled_by_policy/);
});
test('discussion audit tampering is detected, outsider cannot enter',async()=>{
  const f=discussionFixture(),post=(await f.call({action:'post',text:textBody})).item;
  const entry=[...f.memory.keys()].find(k=>k.endsWith('/'+post.id));
  f.memory.get(entry).text='mutated outside callable';
  await assert.rejects(f.call({action:'list'}),/audit_integrity_failed/);
  await assert.rejects(f.call({action:'list'},people.outsider),/permission_denied/);
});
test('discussion moderator cannot approve twice or bypass stale revision',async()=>{
  const f=discussionFixture(),post=(await f.call({action:'post',text:textBody})).item;
  const cmd={action:'moderate',postId:post.id,expectedRevision:1,decision:'approve',reason:'المشاركة مناسبة للعرض'};
  await f.call(cmd,people.teacher);
  await assert.rejects(f.call(cmd,people.admin),/revision_conflict/);
  await assert.rejects(f.call({...cmd,expectedRevision:2},people.admin),/review_transition_invalid/);
});
const scheduled={action:'schedule',title:'لقاء مباشر لمراجعة الوحدة الثالثة',
  startsAt:'2026-11-23T16:00:00Z',endsAt:'2026-11-23T17:00:00Z',
  joinUrl:'https://meet.google.com/abc-defg-hij'};
test('meeting schedule rejects untrusted URLs and unreasonable windows',()=>{
  for(const joinUrl of ['http://meet.google.com/abc','https://evil.example/meeting',
    'https://user:password@meet.google.com/x','https://meet.google.com/'])
    assert.throws(()=>S.request({...scope,...scheduled,joinUrl}),/url|provider/);
  assert.throws(()=>S.request({...scope,...scheduled,endsAt:'2026-11-24T17:00:00Z'}),/time/);
  assert.throws(()=>S.request({...scope,...scheduled,other:'x'}),/request/);
});
test('learner gets a join URL only within live window, not early or after',async()=>{
  const f=liveFixture();const item=(await f.call(scheduled)).item;
  const early=await f.call({action:'list'},people.student);
  assert.equal(early.items.length,1);
  assert.equal('joinUrl' in early.items[0],false);
  const near=await f.call({action:'list'},people.student,'2026-11-23T15:50:00Z');
  assert.equal(near.items[0].joinAllowed,true);
  assert.equal(near.items[0].joinUrl,scheduled.joinUrl);
  const late=await f.call({action:'list'},people.student,'2026-11-23T17:10:00Z');
  assert.equal(late.items[0].joinAllowed,false);
  assert.equal('joinUrl' in late.items[0],false);
  assert.equal(item.revision,1);
});
test('students cannot schedule, update or cancel external meetings',async()=>{
  const f=liveFixture(),s=(await f.call(scheduled)).item;
  await assert.rejects(f.call(scheduled,people.student),/permission_denied/);
  await assert.rejects(f.call({action:'cancel',sessionId:s.id,expectedRevision:1,
    reason:'إلغاء حسب جدول المعلم'},people.student),/permission_denied/);
});
test('meeting cancellation preserves audit and hides cancelled links',async()=>{
  const f=liveFixture(),s=(await f.call(scheduled)).item;
  const cancelled=await f.call({action:'cancel',sessionId:s.id,expectedRevision:1,
    reason:'تغيير موعد اللقاء مع الطلاب'},people.teacher);
  assert.equal(cancelled.item.status,'cancelled');
  assert.equal(cancelled.item.joinAllowed,false);
  await assert.rejects(f.call({action:'cancel',sessionId:s.id,expectedRevision:1,
    reason:'تأجيل ثان للموعد'},people.admin),/revision_conflict/);
  assert.equal((await f.call({action:'list'},people.student)).items.length,0);
});
test('meeting updates have CAS and tampered records fail closed',async()=>{
  const f=liveFixture(),s=(await f.call(scheduled)).item;
  const changed=await f.call({action:'update',sessionId:s.id,expectedRevision:1,
    ...scheduled,action:'update',title:'لقاء معدل للمراجعة المباشرة'});
  assert.equal(changed.item.revision,2);
  await assert.rejects(f.call({action:'update',sessionId:s.id,expectedRevision:1,
    ...scheduled,action:'update'}),/revision_conflict/);
  const key=[...f.memory.keys()].find(k=>k.endsWith('/'+s.id));
  f.memory.get(key).title='intrusion';
  await assert.rejects(f.call({action:'list'}),/audit_integrity_failed/);
});
test('live sessions policy-disabled blocks both teacher and student',async()=>{
  const f=liveFixture();f.block();
  await assert.rejects(f.call(scheduled),/disabled_by_policy/);
  await assert.rejects(f.call({action:'list'},people.student),/disabled_by_policy/);
});
const A=require('../functions/academy_learning_hall_assistant_logic.cjs');
const Assistant=require('../functions/academy_learning_hall_assistant_transaction.cjs');
const assistantRequest={...scope,action:'ask',question:'كيف يعمل المبدأ الأساسي في تطبيق هذا الدرس؟',consent:true};
const approvedLesson={status:'published',title:'المفاهيم الأساسية',revision:7,
  contentBlocks:[{kind:'text',title:'المبدأ الأساسي',
    body:'المبدأ الأساسي يستخدم الأمثلة لترتيب المعرفة وتطبيقها.\n\nيمكن حل مسائل جديدة عبر تفكيك الخطوات.'},
    {kind:'video',title:'رابط خارجي',url:'https://youtube.com/watch?v=x'}]};
function assistantFixture(){const f=fake();let blocked=false,generated=0;
  const call=(input=assistantRequest,auth=people.student)=>Assistant.runLearningHallAssistant({
    db:f.db,input,auth,now:()=>new Date('2026-11-22T15:00:00Z'),
    authorize:async()=>{if(blocked)throw Error('assistant_disabled_by_policy');
      return {lesson:approvedLesson,proof:{enrollmentRecordId:'good_enrollment'}};},
    generate:async ({sources})=>{generated++;return `المفهوم معروض في [${sources[0].id}]`;}});
  return {...f,call,block:()=>blocked=true,calls:()=>generated};
}
test('AI requires explicit consent, precise scope and nonempty question',()=>{
  assert.throws(()=>A.request({...assistantRequest,consent:false}),/consent/);
  assert.throws(()=>A.request({...assistantRequest,question:'abc'}),/question/);
  assert.throws(()=>A.request({...assistantRequest,admin:true}),/consent/);
});
test('AI evidence selects only published text, never third-party URLs',()=>{
  const sources=A.evidence(approvedLesson,'كيف نطبق المبدأ الأساسي؟');
  assert.ok(sources.length>=1);
  assert.ok(sources.every(s=>s.id.startsWith('B1P')));
  assert.equal(A.evidence(approvedLesson,'غيرموجودةغيرموجودة').length,0);
  assert.throws(()=>A.evidence({...approvedLesson,status:'draft'},'المبدأ'),/published/);
});
test('AI provider request is never made if policy, role or consent fails',async()=>{
  const f=assistantFixture();f.block();
  await assert.rejects(f.call(),/disabled_by_policy/);
  await assert.rejects(f.call({...assistantRequest,consent:false}),/consent/);
  await assert.rejects(f.call(assistantRequest,people.teacher),/permission_denied/);
  assert.equal(f.calls(),0);
});
test('AI uses quoted published source + reserves no more than eight daily calls',async()=>{
  const f=assistantFixture();for(let n=0;n<8;n++){
    const result=await f.call();
    assert.equal(result.scope,A.SCOPE);
    assert.match(result.answer,/\[B1P1\]/);
    assert.ok(result.sources.length>=1);
    assert.equal(result.citationReview.status,'references_present');
    assert.equal(result.citationReview.requiresHumanReview,true);
    assert.deepEqual(result.quota,{used:n+1,limit:8,dayUtc:'2026-11-22'});
  }
  await assert.rejects(f.call(),/daily_limit/);
  assert.equal(f.calls(),8);
});
test('AI provider accepts only completed text; external fetch has no stored chat',async()=>{
  const answer=await A.provider({question:'المبدأ الأساسي',sources:[{id:'B1P1',title:'مصدر',paragraph:1,excerpt:'المبدأ الأساسي'}],
    model:'test-model',apiKey:'test-secret',fetchImpl:async(url,options)=>{
      assert.equal(url,'https://api.openai.com/v1/responses');
      assert.equal(options.headers.Authorization,'Bearer test-secret');
      const body=JSON.parse(options.body);
      assert.equal(body.store,false);
      assert.equal(body.max_output_tokens,600);
      assert.ok(!options.body.includes('student_one'));
      return {ok:true,json:async()=>({status:'completed',output:[{type:'message',
        content:[{type:'output_text',text:'الشرح موثق بـ [B1P1]'}]}]})};
    }});
  assert.match(answer,/B1P1/);
  await assert.rejects(A.provider({model:'',apiKey:'',sources:[{id:'B1P1'}]}),/not_configured/);
});
test('teacher reviews discussion reports and acts with CAS; students cannot access queue',async()=>{
  const f=discussionFixture(),post=(await f.call({action:'post',text:textBody})).item;
  await f.call({action:'moderate',postId:post.id,expectedRevision:1,
    decision:'approve',reason:'نص تعليمي مناسب'},people.teacher);
  await f.call({action:'report',postId:post.id,reason:'قد يتضمن المقطع إساءة أو معلومات خاطئة'},people.other);
  await assert.rejects(f.call({action:'reports'},people.student),/permission_denied/);
  const list=await f.call({action:'reports'},people.teacher);
  assert.equal(list.items.length,1);
  assert.equal(list.items[0].status,'unreviewed');
  const id=list.items[0].id;
  const resolved=await f.call({action:'resolveReport',reportId:id,expectedRevision:1,
    decision:'confirm',reason:'وثقت المخالفة للمراجعة'},people.teacher);
  assert.equal(resolved.status,'confirmed');
  await assert.rejects(f.call({action:'resolveReport',reportId:id,expectedRevision:1,
    decision:'dismiss',reason:'لا يوجد سبب كاف'},people.admin),/revision_conflict/);
  const key=[...f.memory.keys()].find(k=>k.endsWith('/'+id));
  f.memory.get(key).reason='edited';
  await assert.rejects(f.call({action:'reports'},people.teacher),/report_audit_integrity_failed/);
});

// V6.175 institutional policy, dual-mode budgets and live result validation.
const AP175=require('../functions/academy_assistant_policy.cjs');
const AU175=require('../functions/academy_assistant_usage.cjs');
const root175={uid:'root_admin',token:{platformRoot:true,email_verified:true}};
const path175='institutions/campus001/academy_assistant_config/current';
const save175=(f,p)=>AP175.save({db:f.db,auth:root175,input:{institutionId:'campus001',policy:p,reason:'institution approved assistant policy'},timestamp:()=>1});
test('v6175 assistant policy validates, preserves revisions and restores by CAS',async()=>{const f=fake();let r=await save175(f,{...AP175.DEFAULT,externalEnabled:false,dailyLimit:2});assert.equal(r.policy.revision,1);await assert.rejects(save175(f,AP175.DEFAULT),/conflict/);r=await save175(f,{...r.policy,externalEnabled:true});assert.equal(r.policy.revision,2);const params={db:f.db,auth:root175,input:{institutionId:'campus001',expectedRevision:2,sourceRevision:1,reason:'restore approved historic settings'},restore:true,timestamp:()=>1};assert.equal((await AP175.save(params)).policy.externalEnabled,false);assert.equal(f.memory.get(path175).revision,3);await assert.rejects(AP175.save(params),/conflict/);});
test('v6175 assistant policy is scoped, admin-only and rejects corrupted history',async()=>{const f=fake();await save175(f,AP175.DEFAULT);assert.deepEqual((await AP175.get({db:f.db,auth:people.other,input:{institutionId:'campus001'}})).policy,{...AP175.DEFAULT,revision:1});await assert.rejects(AP175.get({db:f.db,auth:people.outsider,input:{institutionId:'campus001'}}),/permission_denied/);await assert.rejects(AP175.save({db:f.db,auth:people.student,input:{}}),/root/);f.memory.get(path175+'/history/1').reason='changed illegally';await assert.rejects(AP175.history({db:f.db,auth:root175,input:{institutionId:'campus001',revision:1}}),/integrity/);});
test('v6175 independent local search never sends external request and obeys local budget',async()=>{const f=fake();await save175(f,{...AP175.DEFAULT,externalEnabled:false,localDailyLimit:1});const run=()=>Assistant.runLearningHallAssistant({db:f.db,auth:people.student,input:assistantRequest,local:true,now:()=>new Date('2026-11-22T15:00:00Z'),authorize:async()=>({lesson:approvedLesson,proof:{enrollmentRecordId:'enrollment'}}),generate:()=>{throw Error('unexpected external request');}});const r=await run();assert.equal(r.scope,'published_lesson_source_search');assert.equal(r.answer,undefined);assert.ok(r.sources.length);await assert.rejects(run(),/daily_limit/);});
test('v6175 external budget enforced across students and usage stores counts not text',async()=>{const f=assistantFixture();await save175(f,{...AP175.DEFAULT,institutionDailyLimit:2});await f.call();await f.call(assistantRequest,people.other);await assert.rejects(f.call(),/institution_daily_limit/);assert.equal(f.calls(),2);const r=await AU175.read({db:f.db,auth:root175,input:{institutionId:'campus001',days:7},now:new Date('2026-11-22T15:00:00Z')});assert.equal(r.externalTotal,2);assert.equal(r.localTotal,0);assert.ok(!JSON.stringify([...f.memory]).includes(assistantRequest.question));});
test('v6175 disabling external prevents provider invocation without removing old quota',async()=>{const f=assistantFixture();await f.call();await save175(f,{...AP175.DEFAULT,externalEnabled:false});await assert.rejects(f.call(),/disabled_by_policy/);assert.equal(f.calls(),1);});
test('v6175 provider output rejected if policy changes during generation',async()=>{const f=fake();await assert.rejects(Assistant.runLearningHallAssistant({db:f.db,auth:people.student,input:assistantRequest,authorize:async()=>({lesson:approvedLesson,proof:{enrollmentRecordId:'enrollment'}}),generate:async()=>{await save175(f,{...AP175.DEFAULT,externalEnabled:false});return 'reply [B1P1]';}}),/policy_changed/);});
test('v6175 output rejected if source changes during generation',async()=>{const f=fake();let lesson=approvedLesson;await assert.rejects(Assistant.runLearningHallAssistant({db:f.db,auth:people.student,input:assistantRequest,authorize:async()=>({lesson,proof:{enrollmentRecordId:'enrollment'}}),generate:async()=>{lesson={...lesson,revision:lesson.revision+1};return 'reply [B1P1]';}}),/source_changed/);});
test('v6175 lower quota is not treated as corrupt old usage and next UTC day resets',async()=>{const f=assistantFixture();await f.call();await f.call();await save175(f,{...AP175.DEFAULT,dailyLimit:1});await assert.rejects(f.call(),/daily_limit/);const r=await Assistant.runLearningHallAssistant({db:f.db,auth:people.student,input:assistantRequest,now:()=>new Date('2026-11-23T00:00:00Z'),authorize:async()=>({lesson:approvedLesson,proof:{enrollmentRecordId:'enrollment'}}),generate:async()=> 'reply [B1P1]'});assert.equal(r.quota.used,1);});
test('v6176 local search rechecks policy and source before returning matches',async()=>{const f=fake();await assert.rejects(Assistant.runLearningHallAssistant({db:f.db,auth:people.student,input:assistantRequest,local:true,authorize:async()=>({lesson:approvedLesson,proof:{enrollmentRecordId:'enrollment'}}),revalidate:async()=>{await save175(f,{...AP175.DEFAULT,localEnabled:false});}}),/policy_changed/);});
// V6.207: teacher-featured contributions (not a grade, staff only, CAS, audited).
test('teacher features a published contribution; students see the mark only',async()=>{
  const f=discussionFixture(),post=(await f.call({action:'post',text:textBody})).item;
  const feature={action:'feature',postId:post.id,expectedRevision:1,decision:'feature',reason:'إجابة واضحة تفيد الزملاء'};
  await assert.rejects(f.call(feature,people.teacher),/feature_transition_invalid/);
  await f.call({action:'moderate',postId:post.id,expectedRevision:1,
    decision:'approve',reason:'محتوى تعليمي واضح'},people.teacher);
  await assert.rejects(f.call({...feature,expectedRevision:2},people.other),/permission_denied/);
  await assert.rejects(f.call(feature,people.teacher),/revision_conflict/);
  const featured=await f.call({...feature,expectedRevision:2},people.teacher);
  assert.equal(featured.item.featured,true);
  assert.equal(featured.item.featuredBy,'teacher_one');
  const peer=(await f.call({action:'list'},people.other)).items[0];
  assert.equal(peer.featured,true);
  assert.equal('featuredBy' in peer,false);
  await assert.rejects(f.call({...feature,expectedRevision:3},people.teacher),/feature_transition_invalid/);
  const audit=[...f.memory.entries()].filter(([k])=>k.includes('discussion_audit/')).map(([,v])=>v.action);
  assert.deepEqual(audit.sort(),['approve','feature','post']);
  const cleared=await f.call({...feature,expectedRevision:3,decision:'unfeature',reason:'تحديث الإجابة المميزة للدرس'},people.admin);
  assert.equal(cleared.item.featured,false);
});
test('feature contract rejects bad decisions and short reasons; hiding clears the mark',async()=>{
  assert.throws(()=>D.request({...scope,action:'feature',postId:'p1',expectedRevision:1,decision:'pin',reason:'سبب كافٍ للعرض'}),/feature/);
  assert.throws(()=>D.request({...scope,action:'feature',postId:'p1',expectedRevision:1,decision:'feature',reason:'قصير'}),/feature/);
  const f=discussionFixture(),post=(await f.call({action:'post',text:textBody})).item;
  await f.call({action:'moderate',postId:post.id,expectedRevision:1,decision:'approve',reason:'محتوى تعليمي واضح'},people.teacher);
  await f.call({action:'feature',postId:post.id,expectedRevision:2,decision:'feature',reason:'إجابة واضحة تفيد الزملاء'},people.teacher);
  const hidden=await f.call({action:'moderate',postId:post.id,expectedRevision:3,decision:'hide',reason:'تمت مراجعة بلاغ الطالب'},people.teacher);
  assert.equal(hidden.item.featured,false);
  const entry=[...f.memory.keys()].find(k=>k.endsWith('/'+post.id));
  f.memory.get(entry).featured='yes';
  await assert.rejects(f.call({action:'list'},people.teacher),/record_integrity_failed/);
});
// V6.207: lesson summary and self-practice questions through the same gates.
const summaryRequest={...scope,action:'summarize',consent:true};
test('summary and practice requests take no question and keep consent',()=>{
  assert.deepEqual(A.request(summaryRequest),summaryRequest);
  assert.throws(()=>A.request({...summaryRequest,question:'سؤال غير مطلوب هنا'}),/consent/);
  assert.throws(()=>A.request({...summaryRequest,consent:false}),/consent/);
  assert.throws(()=>A.request({...summaryRequest,action:'grade'}),/consent/);
  const outline=A.outline(approvedLesson);
  assert.deepEqual(outline.map(s=>s.id),['B1P1','B1P2']);
  assert.throws(()=>A.outline({...approvedLesson,status:'draft'}),/published/);
  assert.match(A.userContent('practice','',outline),/أسئلة تدريب ذاتي/);
});
test('external summary uses lesson passages in order and the shared quota',async()=>{
  const f=fake();let seen=null;
  const run=(input)=>Assistant.runLearningHallAssistant({db:f.db,auth:people.student,input,
    now:()=>new Date('2026-11-22T15:00:00Z'),
    authorize:async()=>({lesson:approvedLesson,proof:{enrollmentRecordId:'enrollment'}}),
    generate:async(args)=>{seen=args;return 'النقطة الأولى [B1P1]';}});
  const r=await run(summaryRequest);
  assert.equal(seen.mode,'summarize');
  assert.deepEqual(seen.sources.map(s=>s.id),['B1P1','B1P2']);
  assert.equal(r.mode,'summarize');assert.equal(r.scope,A.SCOPE);
  assert.equal(r.citationReview.status,'references_present');
  assert.equal(r.quota.used,1);
  const p=await run({...summaryRequest,action:'practice'});
  assert.equal(seen.mode,'practice');assert.equal(p.quota.used,2);
});
test('local summary is extractive and local practice gives fixed review prompts',async()=>{
  const f=fake();
  const run=(input)=>Assistant.runLearningHallAssistant({db:f.db,auth:people.student,input,local:true,
    now:()=>new Date('2026-11-22T15:00:00Z'),
    authorize:async()=>({lesson:approvedLesson,proof:{enrollmentRecordId:'enrollment'}}),
    generate:()=>{throw Error('unexpected external request');}});
  const s=await run(summaryRequest);
  assert.equal(s.scope,'published_lesson_source_search');
  assert.deepEqual(s.extract,['المبدأ الأساسي يستخدم الأمثلة لترتيب المعرفة وتطبيقها. [B1P1]',
    'يمكن حل مسائل جديدة عبر تفكيك الخطوات. [B1P2]']);
  const p=await run({...summaryRequest,action:'practice'});
  assert.equal(p.prompts.length,2);
  assert.ok(p.prompts.every(q=>q.includes('«المبدأ الأساسي»')));
});
test('provider sends the mode instructions and rejects unknown modes',async()=>{
  let body=null;
  const fetchImpl=async(url,init)=>{body=JSON.parse(init.body);return {ok:true,json:async()=>({status:'completed',
    output:[{type:'message',content:[{type:'output_text',text:'سؤال [B1P1]'}]}]})};};
  const sources=A.outline(approvedLesson);
  assert.equal(await A.provider({sources,mode:'practice',fetchImpl,apiKey:'test-key',model:'model-x'}),'سؤال [B1P1]');
  assert.match(body.instructions,/أسئلة تدريب ذاتي/);
  assert.equal(body.store,false);
  await assert.rejects(A.provider({sources,mode:'grade',fetchImpl,apiKey:'test-key',model:'model-x'}),/invalid_assistant/);
});
