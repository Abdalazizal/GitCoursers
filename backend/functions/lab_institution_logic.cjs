'use strict';
function id(v){if(typeof v!=='string'||! /^[A-Za-z0-9_-]{1,128}$/.test(v))throw Error('invalid');return v;}
function str(v,max){if(typeof v!=='string'||!v.trim()||Buffer.byteLength(v)>max)throw Error('invalid');return v.trim();}
function integer(v,min,max){if(!Number.isSafeInteger(v)||v<min||v>max)throw Error('invalid');return v;}
function design(d,uid){if(!Array.isArray(d.steps)||!d.steps.length||d.steps.length>100||!Array.isArray(d.criteria)||!d.criteria.length||d.criteria.length>30)throw Error('invalid');const steps=d.steps.map(x=>str(x,2000));const criteria=d.criteria.map(x=>({title:str(x.title,300),points:integer(x.points,1,100)}));if(criteria.reduce((s,x)=>s+x.points,0)!==100)throw Error('invalid');return {owner:uid,title:str(d.title,300),description:str(d.description,8000),steps,criteria,timeSeconds:integer(d.timeSeconds,1,604800),attemptLimit:integer(d.attemptLimit,1,100),published:false,revision:1};}
function owner(row,uid){if(!row||row.owner!==uid)throw Error('denied');}
function publish(row,uid){owner(row,uid);return {...row,published:true,revision:row.revision+1};}
function submit(row,uid,d,count){if(!row?.published||row.owner===uid)throw Error('denied');if(count>=row.attemptLimit)throw Error('limit');return {student:uid,labId:id(d.labId),labRevision:row.revision,criteria:row.criteria,text:str(d.text,80000),attempt:count+1,state:'pending_review'};}
function review(lab,row,uid,d){owner(lab,uid);if(!row||row.state!=='pending_review')throw Error('conflict');if(!Array.isArray(d.scores)||d.scores.length!==row.criteria.length)throw Error('invalid');const scores=d.scores.map((v,i)=>integer(v,0,row.criteria[i].points));return {...row,scores,score:scores.reduce((a,b)=>a+b,0),feedback:str(d.feedback,8000),reviewer:uid,state:'reviewed'};}
module.exports={id,design,owner,publish,submit,review};
function start(row,uid,count,active,now){if(!row?.published||row.owner===uid)throw Error('denied');if(count>=row.attemptLimit)throw Error('limit');if(active&&active.revision===row.revision){if(active.deadline<=now)throw Error('conflict');return active;}return {revision:row.revision,startedAt:now,deadline:now+row.timeSeconds*1000};}
function timedSubmit(row,uid,d,count,active,now){if(!active||active.revision!==row?.revision||now>=active.deadline||now<active.startedAt)throw Error('conflict');return {...submit(row,uid,d,count),startedAtMs:active.startedAt,elapsedSeconds:Math.floor((now-active.startedAt)/1000)};}
function update(row,uid,d){owner(row,uid);if(row.published||d.expectedRevision!==row.revision)throw Error('conflict');return {...row,...design(d,uid),answerKey:null,revision:row.revision+1};}
module.exports.start=start;module.exports.timedSubmit=timedSubmit;module.exports.update=update;
// Aggregates reviewed attempts only; pending work never counts as zero.
function analytics(rows){let reviewed=0,pending=0,total=0,elapsed=0,timed=0;const students=new Set();for(const r of rows){students.add(r.student);if(r.state==='reviewed'){if(!Number.isFinite(r.score)||r.score<0||r.score>100)throw Error('conflict');reviewed++;total+=r.score;}else if(r.state==='pending_review')pending++;if(Number.isFinite(r.elapsedSeconds)){elapsed+=r.elapsedSeconds;timed++;}}return {attempts:rows.length,students:students.size,reviewed,pending,averageScore:reviewed?total/reviewed:null,averageSeconds:timed?elapsed/timed:null};}
function abandon(row){if(!row?.active||!Number.isSafeInteger(row.count)||row.count<0)throw Error('conflict');return {count:row.count+1};}
module.exports.analytics=analytics;module.exports.abandon=abandon;
// Explicit assignment: legacy published labs are private until assigned.
function audience(row,uid){return !!row&&(row.owner===uid||(row.published===true&&Array.isArray(row.audience)&&row.audience.includes(uid)));}
function assignment(row,uid,values){owner(row,uid);if(!Array.isArray(values)||values.length>500)throw Error('invalid');const ids=[...new Set(values.map(id))];if(ids.includes(uid))throw Error('invalid');return ids;}
function requireAudience(row,uid){if(!audience(row,uid))throw Error('denied');}
module.exports.audience=audience;module.exports.assignment=assignment;module.exports.requireAudience=requireAudience;

// Current roster completion, distinct students, best reviewed score per student.
function rosterReport(lab,uid,rows){owner(lab,uid);const roster=new Set(lab.audience??[]), by=new Map();for(const r of rows){if(!roster.has(r.student))continue;const v=by.get(r.student)??{student:r.student,attempts:0,reviewed:0,bestScore:null};v.attempts++;if(r.state==='reviewed'&&Number.isFinite(r.score)){v.reviewed++;v.bestScore=v.bestScore===null?r.score:Math.max(v.bestScore,r.score);}by.set(r.student,v);}const students=[...roster].map(student=>by.get(student)??{student,attempts:0,reviewed:0,bestScore:null});return {assigned:roster.size,submitted:by.size,completion:roster.size?100*by.size/roster.size:null,students};}
function publishOnce(row,uid){owner(row,uid);if(row.published)return row;return publish(row,uid);}
module.exports.rosterReport=rosterReport;module.exports.publishOnce=publishOnce;

// Optional deterministic text grading; never executes student code.
function grading(row,uid,d){owner(row,uid);if(row.published||d.expectedRevision!==row.revision)throw Error('conflict');if(d.answers===null)return {answerKey:null,revision:row.revision+1};if(!Array.isArray(d.answers)||d.answers.length!==row.criteria.length)throw Error('invalid');return {answerKey:d.answers.map(x=>str(x,2000)),revision:row.revision+1};}
function autoGrade(lab,row){if(!Array.isArray(lab.answerKey)||lab.answerKey.length!==row.criteria.length)return row;const answers=row.text.split('\n');const scores=row.criteria.map((c,i)=>answers.length===row.criteria.length&&answers[i].trim()===lab.answerKey[i]?c.points:0);return {...row,scores,score:scores.reduce((a,b)=>a+b,0),state:'reviewed',feedback:'تقييم آلي بالمطابقة النصية',gradingMode:'exact_text'};}
function publicLab(row,uid){const {answerKey,...safe}=row;return {...safe,...(row.owner===uid?{answerKey:answerKey??null}:{}),audience:row.owner===uid?(row.audience??[]):[]};}
module.exports.grading=grading;module.exports.autoGrade=autoGrade;module.exports.publicLab=publicLab;

// Owner-controlled reusable private templates; no roster or submissions copied.
function template(row,uid,title){owner(row,uid);const copy=design({...row,title},uid);return {...copy,answerKey:row.answerKey??null};}
function templatePage(value){return value==null?null:id(value);}
module.exports.template=template;module.exports.templatePage=templatePage;

function renameTemplate(row,uid,d){owner(row,uid);if(d.expectedTitle!==row.title)throw Error('conflict');return {title:str(d.title,300)};}
module.exports.renameTemplate=renameTemplate;

function editTemplate(row,uid,d){
 owner(row,uid);
 const revision=row.revision??1;
 if(!Number.isSafeInteger(revision)||revision<1||revision>=Number.MAX_SAFE_INTEGER||d.expectedRevision!==revision)throw Error('conflict');
 const next=design(d,uid);
 const answers=d.answerKey??null;
 if(answers!==null&&(!Array.isArray(answers)||answers.length!==next.criteria.length))throw Error('invalid');
 return {...next,answerKey:answers===null?null:answers.map(x=>str(x,2000)),revision:revision+1};
}
module.exports.editTemplate=editTemplate;

// Full private template for its owner's editor (labGetTemplate).
function templateView(docId,row,uid){
 owner(row,uid);
 return {id:id(docId),title:row.title,description:row.description,steps:row.steps,criteria:row.criteria,
  timeSeconds:row.timeSeconds,attemptLimit:row.attemptLimit,answerKey:row.answerKey??null,revision:row.revision??1};
}
module.exports.templateView=templateView;
