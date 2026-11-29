'use strict';
const crypto = require('node:crypto');
const TYPES = new Set(['field', 'department', 'discipline', 'track', 'program', 'course', 'lesson']);
const ACTIONS = new Set(['submit', 'approve', 'reject']);
const ID = /^[A-Za-z0-9_-]{1,120}$/;
const TRACK_LEVELS = new Set(['beginner','intermediate','advanced']);
const TRACK_MODES = new Set(['self_paced','blended','instructor_led']);
const PROGRAM_MODES = new Set(['self_paced','live_online','in_person','blended']);
const DEPT_LANGUAGES = new Set(['ar', 'en', 'bilingual']);
function departmentProfile(input) {
  const code=input.departmentCode ?? '';
  const owner=input.academicOwner ?? '';
  const mission=input.mission ?? '';
  const objectives=input.learningObjectives ?? [];
  const capacity=input.studentCapacity ?? 0;
  const review=input.reviewCycleMonths ?? 12;
  const language=input.language ?? 'ar';
  const color=input.departmentColor ?? '#234E70';
  const keywords=input.departmentKeywords ?? [];
  if(typeof code!=='string' || (code && !/^[A-Za-z0-9_-]{2,32}$/.test(code)) ||
      typeof owner!=='string' || owner.length>180 ||
      typeof mission!=='string' || mission.length>2000 ||
      !Array.isArray(objectives) || objectives.length>12 ||
      objectives.some(v=>typeof v!=='string'||!v.trim()||v.length>300) ||
      !Number.isSafeInteger(capacity) || capacity<0 || capacity>1000000 ||
      !Number.isSafeInteger(review) || review<1 || review>36 ||
      !DEPT_LANGUAGES.has(language) ||
      typeof color!=='string' || !/^#[0-9a-fA-F]{6}$/.test(color) ||
      !Array.isArray(keywords) || keywords.length>20 ||
      keywords.some(v=>typeof v!=='string'||!v.trim()||v.length>80))
    throw new Error('invalid_department_profile');
  return {departmentCode:code.trim(),academicOwner:owner.trim(),mission:mission.trim(),
    learningObjectives:objectives.map(v=>v.trim()),studentCapacity:capacity,
    reviewCycleMonths:review,language,departmentColor:color,
    departmentKeywords:keywords.map(v=>v.trim())};
}
function requiredParentType(type) {
  return type==='department'||type==='discipline'?'field':
    type==='track'?'discipline':type==='program'?'track':type==='course'?'program':
    type==='lesson'?'course':null;
}
function assertPublishedParent(type,parent,institutionId,parentId) {
  const expected=requiredParentType(type);
  if(expected && (!parent || parent.type!==expected || parent.status!=='published' ||
      (institutionId && parent.institutionId!==institutionId) ||
      (parentId && parent.recordId!==parentId)))
    throw new Error('parent_not_published');
}
function trackProfile(input) {
  const entry=input.entryRequirements ?? '';
  const outcomes=input.learningOutcomes ?? [];
  const hours=input.plannedHours ?? 0;
  const level=input.level || null;
  const deliveryMode=input.deliveryMode || null;
  if(typeof entry!=='string' || entry.length>2000 || !Array.isArray(outcomes) ||
      outcomes.length>12 || outcomes.some(value=>typeof value!=='string' ||
        !value.trim() || value.length>300) ||
      !Number.isSafeInteger(hours) || hours<0 || hours>2000 ||
      (level!==null && !TRACK_LEVELS.has(level)) ||
      (deliveryMode!==null && !TRACK_MODES.has(deliveryMode)))
    throw new Error('invalid_payload');
  return {entryRequirements:entry.trim(),learningOutcomes:outcomes.map(v=>v.trim()),
    plannedHours:hours,level,deliveryMode};
}
function validProgramDate(value) {
  if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(value)||
      value.startsWith('0000-'))return false;
  const date=new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf())&&date.toISOString().slice(0,10)===value;
}
function programProfile(input) {
  const instructors=input.instructors ?? [];
  const deliveryMode=input.deliveryMode || null;
  const startDate=input.startDate ?? '';
  const endDate=input.endDate ?? '';
  const enrollmentDeadline=input.enrollmentDeadline ?? '';
  const seatCapacity=input.seatCapacity ?? null;
  const completionPercent=input.completionPercent ?? null;
  const certificateTitle=input.certificateTitle ?? '';
  if(!Array.isArray(instructors)||instructors.length>10||
      instructors.some(name=>typeof name!=='string'||!name.trim()||name.trim().length>80)||
      new Set(instructors.map(name=>name.trim())).size!==instructors.length||
      (deliveryMode!==null&&!PROGRAM_MODES.has(deliveryMode))||
      [startDate,endDate,enrollmentDeadline].some(date=>
        typeof date!=='string'||(date!==''&&!validProgramDate(date)))||
      (startDate&&endDate&&startDate>endDate)||
      (endDate&&enrollmentDeadline&&enrollmentDeadline>endDate)||
      (seatCapacity!==null&&(!Number.isSafeInteger(seatCapacity)||
        seatCapacity<1||seatCapacity>100000))||
      (completionPercent!==null&&(!Number.isSafeInteger(completionPercent)||
        completionPercent<1||completionPercent>100))||
      typeof certificateTitle!=='string'||certificateTitle.length>120)
    throw new Error('invalid_payload');
  return {instructors:instructors.map(name=>name.trim()),deliveryMode,
    startDate,endDate,enrollmentDeadline,seatCapacity,completionPercent,
    certificateTitle:certificateTitle.trim()};
}
function courseProfile(input) {
  const courseCode=input.courseCode??'';
  const entryRequirements=input.entryRequirements??'';
  const learningOutcomes=input.learningOutcomes??[];
  const instructors=input.instructors??[];
  const level=input.level??null;
  const deliveryMode=input.deliveryMode??null;
  const completionPercent=input.completionPercent??null;
  const outline=input.outline??[];
  if(typeof courseCode!=='string'||
      (courseCode!==''&&!/^[A-Za-z0-9_-]{2,32}$/.test(courseCode))||
      typeof entryRequirements!=='string'||entryRequirements.length>2000||
      !Array.isArray(learningOutcomes)||learningOutcomes.length>12||
      learningOutcomes.some(v=>typeof v!=='string'||!v.trim()||v.length>300)||
      !Array.isArray(instructors)||instructors.length>10||
      instructors.some(v=>typeof v!=='string'||!v.trim()||v.length>80)||
      new Set(instructors.map(v=>v.trim())).size!==instructors.length||
      (level!==null&&!TRACK_LEVELS.has(level))||
      (deliveryMode!==null&&!PROGRAM_MODES.has(deliveryMode))||
      (completionPercent!==null&&(!Number.isSafeInteger(completionPercent)||
        completionPercent<1||completionPercent>100))||
      !Array.isArray(outline)||outline.length>100)
    throw new Error('invalid_course_profile');
  const ids=new Set();let plannedSeconds=0;
  for(const unit of outline){
    if(!unit||typeof unit!=='object'||Array.isArray(unit)||
       Object.keys(unit).sort().join(',')!=='durationSeconds,id,outcome,title'||
       typeof unit.id!=='string'||!ID.test(unit.id)||ids.has(unit.id)||
       typeof unit.title!=='string'||!unit.title.trim()||unit.title.length>160||
       typeof unit.outcome!=='string'||!unit.outcome.trim()||unit.outcome.length>300||
       !Number.isSafeInteger(unit.durationSeconds)||unit.durationSeconds<1||
       unit.durationSeconds>86400)
      throw new Error('invalid_course_outline');
    ids.add(unit.id);
    plannedSeconds+=unit.durationSeconds;
  }
  if(plannedSeconds>864000)throw new Error('invalid_course_outline');
  return {courseCode:courseCode.trim(),entryRequirements:entryRequirements.trim(),
    learningOutcomes:learningOutcomes.map(v=>v.trim()),
    instructors:instructors.map(v=>v.trim()),level,deliveryMode,completionPercent,
    outline:outline.map(v=>({id:v.id,title:v.title.trim(),
      outcome:v.outcome.trim(),durationSeconds:v.durationSeconds})),plannedSeconds};
}
function safeExternalUrl(value) {
  if(typeof value!=='string'||value.length>1000)return false;
  try {
    const url=new URL(value);
    const host=url.hostname.toLowerCase();
    return url.protocol==='https:'&&!url.username&&!url.password&&!url.hash&&
      host.includes('.')&&!host.endsWith('.')&&!/^(localhost|.*\.localhost|127\..*|10\..*|192\.168\..*|169\.254\..*|0\..*)$/.test(host)&&
      !/^172\.(1[6-9]|2\d|3[01])\./.test(host);
  } catch { return false; }
}
function lessonProfile(input) {
  const unitId=input.unitId??'';
  const sequence=input.sequence??0;
  const durationSeconds=input.durationSeconds??0;
  const prerequisites=input.prerequisites??[];
  const contentBlocks=input.contentBlocks??[];
  if(typeof unitId!=='string'||(unitId!==''&&!ID.test(unitId))||
      !Number.isSafeInteger(sequence)||sequence<0||sequence>100||
      !Number.isSafeInteger(durationSeconds)||durationSeconds<0||durationSeconds>86400||
      !Array.isArray(prerequisites)||prerequisites.length>8||
      prerequisites.some(id=>typeof id!=='string'||!ID.test(id)||id===input.recordId)||
      new Set(prerequisites).size!==prerequisites.length||
      !Array.isArray(contentBlocks)||contentBlocks.length>20)
    throw new Error('invalid_lesson_profile');
  for(const block of contentBlocks) {
    if(!block||typeof block!=='object'||Array.isArray(block)||
        !['text','video','file','link'].includes(block.kind)||
        typeof block.title!=='string'||!block.title.trim()||block.title.length>160)
      throw new Error('invalid_lesson_content');
    if(block.kind==='text') {
      if(Object.keys(block).sort().join(',')!=='body,kind,title'||
          typeof block.body!=='string'||!block.body.trim()||block.body.length>3000)
        throw new Error('invalid_lesson_content');
    } else if(Object.keys(block).sort().join(',')!=='kind,title,url'||
        !safeExternalUrl(block.url))throw new Error('invalid_lesson_content');
  }
  return {unitId,sequence,durationSeconds,prerequisites:[...prerequisites],
    contentBlocks:contentBlocks.map(block=>block.kind==='text'
      ?{kind:'text',title:block.title.trim(),body:block.body.trim()}
      :{kind:block.kind,title:block.title.trim(),url:block.url})};
}
function assertPublishable(row) {
  if(row.type==='program')programProfile(row);
  if(row.type==='department' && (!row.departmentCode || !row.academicOwner?.trim() ||
      !row.mission?.trim() || !Array.isArray(row.learningObjectives) ||
      row.learningObjectives.length===0))throw new Error('department_not_ready');
  if(row.type==='track' && (!row.entryRequirements?.trim() ||
      !Array.isArray(row.learningOutcomes) || row.learningOutcomes.length===0 ||
      !Number.isSafeInteger(row.plannedHours) || row.plannedHours<1 ||
      !TRACK_LEVELS.has(row.level) || !TRACK_MODES.has(row.deliveryMode)))
    throw new Error('track_not_ready');
  if(row.type==='program' && (!Array.isArray(row.instructors)||
      row.instructors.length===0||!row.deliveryMode||
      !validProgramDate(row.startDate)||!validProgramDate(row.endDate)||
      !Number.isSafeInteger(row.completionPercent)||row.completionPercent<1||
      row.completionPercent>100))throw new Error('program_not_ready');
  if(row.type==='course') {
    const normalized=courseProfile(row);
    if(!row.courseCode||!row.learningOutcomes?.length||!row.instructors?.length||
       !row.level||!row.deliveryMode||!row.completionPercent||
       !row.outline?.length||row.plannedSeconds<1||
       normalized.plannedSeconds!==row.plannedSeconds)
      throw new Error('course_not_ready');
  }
  if(row.type==='lesson') {
    lessonProfile(row);
    if(!row.unitId||row.sequence<1||row.durationSeconds<1||
        !row.contentBlocks?.length)throw new Error('lesson_not_ready');
  }
}
function assertNoPublishedChildren(children) {
  if(!Array.isArray(children) || children.some(row=>row.status==='published'))
    throw new Error('published_children');
}
function assertActor(auth, institutionId, operation) {
  if (!auth || !auth.uid || auth.token?.email_verified !== true ||
      auth.token?.institutionId !== institutionId) throw new Error('unauthenticated_or_wrong_institution');
  const role = auth.token.role;
  if (operation === 'edit' && !['teacher', 'admin'].includes(role)) throw new Error('permission_denied');
  if (operation === 'review' && role !== 'admin') throw new Error('permission_denied');
  return auth.uid;
}
function validatePayload(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input) ||
      !/^[A-Za-z0-9_-]{3,80}$/.test(input.institutionId || '') ||
      !ID.test(input.recordId || '') ||
      !TYPES.has(input.type) || !['draft', 'submitted'].includes(input.status || 'draft') ||
      typeof input.title !== 'string' || !input.title.trim() || input.title.length > 180 ||
      (requiredParentType(input.type) && !ID.test(input.parentId || '')) ||
      (input.type==='discipline' && input.departmentId != null &&
        !ID.test(input.departmentId)) ||
      JSON.stringify(input).length > (input.type==='course'?30000:
        input.type==='lesson'?65000:12000))
    throw new Error('invalid_payload');
  return {institutionId:input.institutionId,recordId:input.recordId,type:input.type,
    title:input.title.trim(),parentId:requiredParentType(input.type) ? input.parentId : null,
    ...(input.type==='discipline'?{departmentId:input.departmentId || null}:{}),
    description:typeof input.description === 'string' ? input.description.slice(0,2000) : '',
    metadata: input.metadata && typeof input.metadata === 'object' && !Array.isArray(input.metadata)
      ? input.metadata : {},
    ...(input.type==='department'?departmentProfile(input):{}),
    ...(input.type==='track'?trackProfile(input):{}),
    ...(input.type==='program'?programProfile(input):{}),
    ...(input.type==='course'?courseProfile(input):{}),
    ...(input.type==='lesson'?lessonProfile(input):{})};
}
function planEdit(auth, input, previous) {
  const row = validatePayload(input);
  const actor = assertActor(auth,row.institutionId,'edit');
  const revision = previous?.revision || 0;
  if (!Number.isSafeInteger(input.expectedRevision) || input.expectedRevision !== revision)
    throw new Error('revision_conflict');
  if (previous && (previous.type !== row.type || previous.institutionId !== row.institutionId ||
      previous.recordId !== row.recordId)) throw new Error('immutable_identity');
  return {...row, revision:revision + 1, status:'draft', lastEditorUid:actor,
    lastReviewerUid:previous?.lastReviewerUid || null};
}
function planDecision(auth, input, previous) {
  if (!previous || !ACTIONS.has(input.action)) throw new Error('invalid_decision');
  const actor = assertActor(auth,previous.institutionId,input.action === 'submit' ? 'edit':'review');
  if (!Number.isSafeInteger(input.expectedRevision) || input.expectedRevision !== previous.revision)
    throw new Error('revision_conflict');
  if (input.action === 'submit' && previous.status !== 'draft' ||
      input.action !== 'submit' && previous.status !== 'submitted') throw new Error('invalid_transition');
  if (input.action === 'approve' && previous.lastEditorUid === actor)
    throw new Error('separation_of_duties');
  if (input.action === 'approve') assertPublishable(previous);
  return {...previous, revision:previous.revision+1,
    status:input.action === 'submit'?'submitted':input.action === 'approve'?'published':'draft',
    lastReviewerUid:input.action === 'submit'?previous.lastReviewerUid:actor};
}
function auditEvent(action,actor,before,after) {
  return {action,actorUid:actor,recordId:after.recordId,institutionId:after.institutionId,
    previousRevision:before?.revision || 0,newRevision:after.revision,
    previousStatus:before?.status || null,newStatus:after.status,
    digest:crypto.createHash('sha256').update(JSON.stringify(after)).digest('hex')};
}
module.exports={assertActor,validatePayload,planEdit,planDecision,auditEvent,
  requiredParentType,assertPublishedParent,assertNoPublishedChildren,assertPublishable,
  courseProfile,lessonProfile,safeExternalUrl};
