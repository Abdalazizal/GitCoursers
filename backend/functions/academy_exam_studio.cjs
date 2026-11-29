'use strict';
const {outcomeCoverage} = require('./academy_exam_coverage.cjs');
const {examQuality} = require('./academy_exam_quality.cjs');

const D = require('./academy_department_enterprise_logic.cjs');
const T = require('./academy_department_enterprise_transaction.cjs');
const E = require('./academy_examination_logic.cjs');
const {fileObjectiveKeys,readObjectiveKeys} = require('./academy_exam_objective_key.cjs');
const {resolveExamOccurrence,liveCalendar,wallTime} = require('./academy_exam_eligibility.cjs');

const DAY = 86400000;
const PAGE = 8;
const STATES = new Set(['draft','submitted','approved','rejected','cancelled']);
const EXAM_FIELDS = ['institutionId','departmentId','examId','cohortId','courseId','title',
  'resourceId','startAt','endAt','proctorUids','questions','outcomeIds','passPoints','examKind'];

function keys(input, allowed) {
  if (!input || typeof input !== 'object' || Array.isArray(input) ||
      Object.keys(input).some(key => !allowed.includes(key))) throw new Error('invalid_exam_request');
}

async function currentStaff(auth, input, getUser) {
  if (!input || !auth) throw new Error('permission_denied');
  D.assertActor(auth,input.institutionId);
  if (input.expectedActorUid !== undefined && input.expectedActorUid !== auth.uid)
    throw new Error('permission_denied');
  const user = await getUser(auth.uid);
  if (!user || user.uid !== auth.uid || user.disabled || !user.emailVerified ||
      user.customClaims?.institutionId !== input.institutionId || user.customClaims.role !== auth.token.role)
    throw new Error('permission_denied');
}

async function access(tx, p, auth, right) {
  const department = await T.publishedDepartment(tx,p.catalog,p.root.id,p.catalog.id);
  const grant = await T.accessFor(tx,p,auth,right);
  if (grant.institutionId !== p.root.id) throw new Error('department_permission_denied');
  return {department,grant};
}

async function page(tx, q, cursor, map) {
  let query = q.orderBy('__name__');
  if (cursor != null) query = query.startAfter(D.assertId(cursor));
  const snap = await tx.get(query.limit(PAGE+1));
  const docs = snap.docs.slice(0,PAGE);
  const rows = await Promise.all(docs.map(map));
  return {items:rows.filter(Boolean),nextCursor:snap.size > PAGE ? docs.at(-1).id : null};
}

async function departments(tx, root, auth, cursor) {
  const query = root.collection('academy_department_access').where('userUid','==',auth.uid);
  return page(tx, query, cursor, async doc => {
    const grant = doc.data();
    if (grant.active !== true || grant.institutionId !== root.id || grant.userUid !== auth.uid ||
        !Array.isArray(grant.rights) || !grant.rights.includes('view') ||
        doc.id !== T.accessKey(grant.departmentId,auth.uid)) return null;
    const id = D.assertId(grant.departmentId);
    const snap = await tx.get(root.collection('academy_catalog').doc(id));
    const dept = snap.data();
    if (!dept || dept.recordId !== id || dept.type !== 'department' ||
        dept.institutionId !== root.id || dept.status !== 'published') return null;
    return {id,title:dept.title || id,rights:grant.rights};
  });
}

function checkScope(p, exam, examId) {
  if (exam.examId !== examId || exam.institutionId !== p.root.id || exam.departmentId !== p.catalog.id)
    throw new Error('department_permission_denied');
}

async function readExisting(tx, p, ref) {
  const snap = await tx.get(ref);
  if (!snap.exists) throw new Error('not_found');
  const exam = snap.data();
  checkScope(p,exam,ref.id);
  const audit = await E.verifyExamAudit(tx,p.root,exam);
  const {updatedAt,...definition} = exam;
  return {exam:definition,audit};
}

async function list(tx, p, input) {
  if (input.status != null && !STATES.has(input.status)) throw new Error('invalid_exam_status');
  const q = p.root.collection('academy_examinations').where('departmentId','==',p.catalog.id);
  return page(tx, q, input.cursor, async doc => {
    const exam = doc.data();
    checkScope(p,exam,doc.id);
    if (input.status != null && exam.status !== input.status) return null;
    await E.verifyExamAudit(tx,p.root,exam);
    const {examId,title,status,revision,startAt,editorUid} = exam;
    return {examId,title,status,revision,startAt,editorUid};
  });
}

async function canReview(tx, root, auth, exam, grant) {
  if (auth.token.role !== 'admin' || !grant.rights.includes('approve') || exam.editorUid === auth.uid)
    return false;
  // An earlier editor remains a contributor even when someone else revises the draft.
  const edits = root.collection('academy_examination_audit').where('examId','==',exam.examId)
    .where('actorUid','==',auth.uid).where('action','==','save').limit(1);
  return (await tx.get(edits)).empty;
}

function assignableRoom(row) {
  return row.type === 'resource' && ['classroom','online','lab'].includes(row.current?.kind);
}

async function availableStaff(getUser, uid, institutionId) {
  try {
    const user = await getUser(D.assertUid(uid));
    D.assertIdentity(user,uid,institutionId,'staff');
    return true;
  } catch (error) {
    if (error.code === 'auth/user-not-found' || error.message === 'auth/user-not-found' ||
        error.message === 'unverified_department_identity') return false;
    throw error;
  }
}

async function publishedCourse(tx, p, department, cohort) {
  const {specializationId,trackId} = cohort.current;
  if (!trackId || !specializationId) return false;
  const catalog = p.root.collection('academy_catalog');
  const ids = [trackId,specializationId,department.parentId];
  if (ids.some(id => typeof id !== 'string')) return false;
  const [track,discipline,field] = (await Promise.all(ids.map(id => tx.get(catalog.doc(D.assertId(id)))))).map(s => s.data());
  return [track,discipline,field].every((row,i) => row && row.institutionId === p.root.id &&
    row.recordId === ids[i] && row.status === 'published') &&
    track.type === 'track' && track.parentId === specializationId &&
    discipline.type === 'discipline' && discipline.departmentId === department.recordId &&
    discipline.parentId === department.parentId && field.type === 'field';
}

async function resources(tx, p, department, getUser) {
  const rows = await T.departmentRows(tx,p);
  const relevant = rows.filter(r => r.current?.active === true &&
    (['term','cohort','staff'].includes(r.type) || assignableRoom(r)));
  await Promise.all(relevant.map(r => T.assertLatestAudit(tx,p,r)));
  const terms = new Set(relevant.filter(r => r.type === 'term').map(r => r.recordId));
  const cohorts = await Promise.all(relevant.filter(r => r.type === 'cohort' && terms.has(r.current.termId))
    .map(async row => await publishedCourse(tx,p,department,row) ?
      {id:row.recordId,title:row.current.title,courseId:row.current.trackId} : null));
  const staff = new Map(relevant.filter(r => r.type === 'staff').map(r => [r.current.userUid,r]));
  const proctors = await Promise.all([...staff.values()].map(async row =>
    await availableStaff(getUser,row.current.userUid,p.root.id) ?
      {uid:row.current.userUid,title:row.current.title} : null));
  return {cohorts:cohorts.filter(Boolean),proctors:proctors.filter(Boolean),
    resources:relevant.filter(assignableRoom).map(r => ({id:r.recordId,title:r.current.title}))};
}

// Index only requested local minute boundaries. Scanning UTC makes both
// copies of a repeated wall minute observable; a skipped minute has no entry.
// The scan is bounded to nine days plus the exclusive midnight endpoint.
function utcSlots(events, timeZone, from, to) {
  if (!events.length) return [];
  const minute = 60000;
  const formatter = new Intl.DateTimeFormat('en-CA',{timeZone,year:'numeric',month:'2-digit',
    day:'2-digit',hour:'2-digit',hourCycle:'h23',minute:'2-digit',second:'2-digit'});
  const key = (date,minutes) => new Date(Date.parse(date+'T00:00:00Z') + minutes*minute).toISOString().slice(0,16);
  const boundaries = new Map();
  for (const event of events) {
    for (const m of [event.startMinute,event.endMinute]) boundaries.set(key(event.date,m),new Set());
  }
  const first = Date.parse(from+'T00:00:00Z') - DAY;
  const last = Date.parse(to+'T00:00:00Z') + 2*DAY;
  for (let instant=first;instant<=last;instant+=minute) {
    const local = wallTime(instant,formatter);
    const localMinute = Math.floor(local.millisecond/minute);
    const hour = String(Math.floor(localMinute/60)).padStart(2,'0');
    const mins = String(localMinute%60).padStart(2,'0');
    const matches = boundaries.get(local.date+'T'+hour+':'+mins);
    if (!matches) continue;
    const edge = instant-local.millisecond%minute;
    // Some historical IANA offsets include seconds. Verify the exact boundary.
    const actual = wallTime(edge,formatter);
    if (actual.date === local.date && actual.millisecond === localMinute*minute) matches.add(edge);
  }
  const items = [];
  for (const e of events) {
    const starts = boundaries.get(key(e.date,e.startMinute));
    const ends = boundaries.get(key(e.date,e.endMinute));
    if (starts.size !== 1 || ends.size !== 1) continue;
    const [start] = starts, [end] = ends;
    if (end-start !== (e.endMinute-e.startMinute)*minute) continue;
    items.push({sessionId:e.sessionId,cohortId:e.cohortId,resourceId:e.resourceId,
      date:e.date,startMinute:e.startMinute,endMinute:e.endMinute,
      startAt:new Date(start).toISOString(),endAt:new Date(end).toISOString()});
  }
  return items;
}

async function slots(tx, p, department, input) {
  const {from,to} = input;
  if (!D.validDate(from) || !D.validDate(to) || from>to || Date.parse(to)-Date.parse(from)>6*DAY)
    throw new Error('invalid_slot_date_range');
  const cohortId = D.assertId(input.cohortId);
  const rows = await T.departmentRows(tx,p);
  if (rows.some(row=>row.departmentId!==p.catalog.id || row.institutionId!==p.root.id))
    throw new Error('department_data_scope_mismatch');
  const live = new Map(rows.filter(r=>r.current?.active===true).map(r=>[r.recordId,r]));
  const cohort = live.get(cohortId);
  if (cohort?.type!=='cohort') throw new Error('department_permission_denied');
  const term = live.get(cohort.current.termId);
  if (term?.type!=='term' || !await publishedCourse(tx,p,department,cohort)) throw new Error('course_not_published');

  const events = liveCalendar(rows,from,to).filter(e=>e.cohortId===cohortId && e.termId===term.recordId);
  if (events.length>100) throw new Error('exam_slot_limit');
  const deps = new Set([cohort,term]);
  // Cancellations, moves and holidays can remove a meeting from the calendar
  // even when there is no resulting event to validate.
  for (const r of live.values()) {
    if (r.type==='holiday' && r.current.termId===term.recordId ||
        r.type==='exception' && live.get(r.current.sessionId)?.current.cohortId===cohortId ||
        r.type==='session' && r.current.cohortId===cohortId) deps.add(r);
  }
  for (const e of events) {
    const session = live.get(e.sessionId), room = live.get(e.resourceId), staff = live.get(e.staffId);
    if (session?.type!=='session' || (session.current.trackId!=null && session.current.trackId!==cohort.current.trackId) ||
        !room || !assignableRoom(room) || staff?.type!=='staff' || !D.timeRange(e.startMinute,e.endMinute))
      throw new Error('exam_slot_dependency_invalid');
    deps.add(room);deps.add(staff);
  }
  await Promise.all([...deps].map(r=>T.assertLatestAudit(tx,p,r)));
  return {timeZone:term.current.timeZone,items:utcSlots(events,term.current.timeZone,from,to)};
}

// Every exam is at most 24 hours. A single-field time-range index covers all
// possible overlaps, including legacy exams or shared proctors across departments.
async function scheduling(tx, p, department, exam, getUser) {
  const {cohort,resource,rows} = await resolveExamOccurrence(tx,p.root,exam);
  if (!assignableRoom(resource)) throw new Error('exam_room_unavailable');
  if (!await publishedCourse(tx,p,department,cohort)) throw new Error('course_not_published');
  await Promise.all(exam.proctorUids.map(async uid => {
    const staff = rows.find(r => r.type === 'staff' && r.current?.active === true && r.current.userUid === uid);
    if (!staff || !await availableStaff(getUser,uid,p.root.id)) throw new Error('exam_proctor_unavailable');
    await T.assertLatestAudit(tx,p,staff);
  }));
  const earliest = new Date(Date.parse(exam.startAt)-DAY).toISOString();
  const q = p.root.collection('academy_examinations').where('startAt','>',earliest)
    .where('startAt','<',exam.endAt).limit(1001)
    .select('examId','departmentId','institutionId','startAt','endAt','status','cohortId','resourceId','proctorUids');
  const snap = await tx.get(q);
  if (snap.size > 1000) throw new Error('exam_schedule_scan_limit');
  const candidates = snap.docs.map(doc => {
    const row = doc.data();
    if (row.institutionId !== p.root.id || row.examId !== doc.id) throw new Error('exam_schedule_integrity_failed');
    return row;
  }).filter(r => r.status === 'approved');
  const departmentsById = new Map(candidates.map(r => [r.examId,r.departmentId]));
  return E.conflicts(exam,candidates).map(c => departmentsById.get(c.examId) === p.catalog.id ? c : {...c,examId:null});
}

function validateSize(exam) {
  // Covers UTF-8 stems, options, rubrics and field-name overhead below Firestore's 1 MiB document limit.
  if (Buffer.byteLength(JSON.stringify(exam),'utf8') > 850000) throw new Error('exam_definition_too_large');
  if ([exam.examId,...exam.questions.map(q => q.id)].some(id => /^__.*__$/.test(id)))
    throw new Error('reserved_exam_identifier');
}

async function runExamStudio({db,auth,input,getUser}) {
  await currentStaff(auth,input,getUser);
  const extra = {departments:['cursor'],list:['departmentId','cursor','status'],get:['departmentId','examId'],
    key:['departmentId','examId','expectedRevision'],resources:['departmentId'],slots:['departmentId','cohortId','from','to'],preview:['departmentId','exam']};
  if (!Object.hasOwn(extra,input.action)) throw new Error('invalid_exam_request');
  keys(input,['action','institutionId','expectedActorUid',...extra[input.action]]);
  const root = db.collection('institutions').doc(input.institutionId);
  if (input.action === 'departments') return db.runTransaction(tx => departments(tx,root,auth,input.cursor));
  const p = T.paths(db,input.institutionId,input.departmentId);
  return db.runTransaction(async tx => {
    const {department,grant} = await access(tx,p,auth,'view');
    switch (input.action) {
      case 'list': return list(tx,p,input);
      case 'get': {
        const ref = root.collection('academy_examinations').doc(D.assertId(input.examId));
        const {exam} = await readExisting(tx,p,ref);
        return {exam,canReview:await canReview(tx,root,auth,exam,grant)};
      }
      case 'key': {
        const ref = root.collection('academy_examinations').doc(D.assertId(input.examId));
        const {exam} = await readExisting(tx,p,ref);
        if (!grant.rights.includes('edit') &&
            !(exam.status === 'submitted' && await canReview(tx,root,auth,exam,grant)))
          throw new Error('department_permission_denied');
        if (!Number.isSafeInteger(input.expectedRevision) || exam.revision !== input.expectedRevision)
          throw new Error('revision_conflict');
        return {examId:exam.examId,revision:exam.revision,answerKeys:await readObjectiveKeys(tx,root,exam)};
      }
      case 'resources': return resources(tx,p,department,getUser);
      case 'slots': return slots(tx,p,department,input);
      case 'preview': {
        const raw = input.exam;
        if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new Error('invalid_exam');
        if ((Object.hasOwn(raw,'institutionId') && raw.institutionId !== p.root.id) ||
            (Object.hasOwn(raw,'departmentId') && raw.departmentId !== p.catalog.id))
          throw new Error('department_permission_denied');
        const exam = E.buildExam({...raw,institutionId:p.root.id,departmentId:p.catalog.id});
        validateSize(exam);
        return {maxPoints:exam.maxPoints,questionCount:exam.questions.length,coverage:outcomeCoverage(exam),quality:examQuality(exam),
          conflicts:await scheduling(tx,p,department,exam,getUser)};
      }
    }
  });
}

function writeExam(tx, p, ref, next, uid, action, previous, serverTimestamp) {
  const audit = p.root.collection('academy_examination_audit').doc(next.examId + '_r' + next.revision);
  tx.set(ref,{...next,updatedAt:serverTimestamp()});
  tx.create(audit,{examId:next.examId,revision:next.revision,actorUid:uid,action,digestVersion:2,
    digest:E.digest(next),...(previous?{priorDigest:previous.digest}:{}),createdAt:serverTimestamp()});
  return {examId:next.examId,revision:next.revision,status:next.status};
}

async function saveExam({db,auth,input,getUser,serverTimestamp}) {
  await currentStaff(auth,input,getUser);
  // Older clients can round-trip a fetched definition. The planner regenerates
  // its totals, workflow, identities and revision exclusively on the server.
  keys(input,[...EXAM_FIELDS,'expectedRevision','expectedActorUid','maxPoints','status',
    'revision','editorUid','reviewerUid','reason','updatedAt','objectiveKey','answerKeys']);
  const p = T.paths(db,input.institutionId,input.departmentId);
  D.assertId(input.examId);
  if (/^__.*__$/.test(input.examId)) throw new Error('reserved_exam_identifier');
  const ref = p.root.collection('academy_examinations').doc(input.examId);
  return db.runTransaction(async tx => {
    await access(tx,p,auth,'edit');
    const snap = await tx.get(ref);
    const prior = snap.exists ? snap.data() : null;
    if (prior) checkScope(p,prior,ref.id);
    const previous = prior ? await E.verifyExamAudit(tx,p.root,prior) : null;
    const next = E.saveDraft(auth,input,prior);
    validateSize(next);
    next.objectiveKey = await fileObjectiveKeys(tx,p.root,next,prior,input);
    return writeExam(tx,p,ref,next,auth.uid,'save',previous,serverTimestamp);
  });
}

async function readFences(tx, root, exam) {
  // Two simultaneous approvals for different exams must contend on at least
  // one common document, even when the schedule query originally found neither.
  const days = new Set([exam.startAt.slice(0,10),new Date(Date.parse(exam.endAt)-1).toISOString().slice(0,10)]);
  return Promise.all([...days].sort().map(async day => {
    const ref = root.collection('academy_exam_schedule_fences').doc(day);
    const snap = await tx.get(ref);
    const version = snap.exists ? snap.data().version : 0;
    if (!Number.isSafeInteger(version) || version < 0 || version >= Number.MAX_SAFE_INTEGER)
      throw new Error('exam_schedule_integrity_failed');
    return {ref,version:version+1};
  }));
}

async function decideExam({db,auth,input,getUser,serverTimestamp}) {
  await currentStaff(auth,input,getUser);
  keys(input,['institutionId','departmentId','examId','action','reason','expectedRevision','expectedActorUid']);
  const p = T.paths(db,input.institutionId,input.departmentId);
  return db.runTransaction(async tx => {
    const {department,grant} = await access(tx,p,auth,input.action === 'submit' ? 'edit' : 'approve');
    const ref = p.root.collection('academy_examinations').doc(D.assertId(input.examId));
    const {exam,audit} = await readExisting(tx,p,ref);
    if (!['reject','cancel'].includes(input.action) && input.reason != null && input.reason !== '')
      throw new Error('invalid_decision_reason');
    const reason = typeof input.reason === 'string' ? input.reason.trim() : input.reason;
    const next = E.decide(auth,exam,input.action,input.expectedRevision,reason);
    if (input.action !== 'submit' && !await canReview(tx,p.root,auth,exam,grant)) throw new Error('separation_of_duties');
    if (input.action === 'submit' || input.action === 'approve') await readObjectiveKeys(tx,p.root,exam);
    if (input.action === 'cancel') await E.assertNoExamAttempts(tx,p.root,exam.examId);
    if (input.action === 'approve') {
      const fences = await readFences(tx,p.root,exam);
      const conflicts = await scheduling(tx,p,department,exam,getUser);
      if (conflicts.length) throw new Error('exam_schedule_conflict');
      for (const {ref:day,version} of fences) tx.set(day,{version});
    }
    return writeExam(tx,p,ref,next,auth.uid,input.action,audit,serverTimestamp);
  });
}

module.exports = {runExamStudio,saveExam,decideExam};
