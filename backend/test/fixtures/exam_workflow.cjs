'use strict';

const assert = require('node:assert/strict');
const D = require('../../functions/academy_department_enterprise_transaction.cjs');
const A = require('../../functions/academy_attendance_transaction.cjs');
const E = require('../../functions/academy_examination_logic.cjs');

const institutionId = 'academy_fixture';
const departmentId = 'department_math';
const examId = 'exam_algebra';
const root = 'institutions/' + institutionId;
const appointment = '2026-11-17';
function peopleFor(institutionId) {
  const person = (uid, role) => ({uid, token: {institutionId, role, email_verified: true}});
  return {
    student: person('learner_one', 'student'),
    classmate: person('learner_two', 'student'),
    outsider: person('not_enrolled', 'student'),
    teacher: person('teacher_original', 'teacher'),
    reviewer: person('admin_reviewer', 'admin'),
    coordinator: person('admin_coordinator', 'admin'),
    appealReviewer: person('admin_appeals', 'admin'),
    rechecker: person('teacher_recheck', 'teacher'),
    finalReviewer: person('admin_final', 'admin'),
  };
}
const people = peopleFor(institutionId);
const defaultTenant = institutionId;

function mapOrder(value) {
  if (value instanceof Date) return new Date(value);
  if (Array.isArray(value)) return value.map(mapOrder);
  if (value && typeof value === 'object') return Object.fromEntries(
    Object.entries(value).sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0)
      .map(([key, item]) => [key, mapOrder(item)]));
  return value;
}

class Document {
  constructor(db, path) { this.db = db; this.path = path; this.id = path.split('/').at(-1); }
  collection(name) { return new Collection(this.db, this.path + '/' + name); }
  get() { return Promise.resolve(this.db.snap(this)); }
}
class Collection {
  constructor(db, path, filters = [], max = Infinity, order = null, after = null) {
    Object.assign(this, {db, path, filters, max, order, after});
  }
  doc(id) {
    assert.ok(typeof id === 'string' && id && !id.includes('/'), 'invalid document id');
    return new Document(this.db, this.path + '/' + id);
  }
  where(field, op, value) {
    assert.ok(['==', '>', '<'].includes(op));
    return new Collection(this.db, this.path, [...this.filters, [field, value, op]], this.max, this.order, this.after);
  }
  orderBy(field, direction = 'asc') {
    assert.equal(field, '__name__');
    assert.equal(direction, 'asc');
    return new Collection(this.db, this.path, this.filters, this.max, field, this.after);
  }
  startAfter(id) {
    assert.equal(this.order, '__name__');
    assert.equal(typeof id, 'string');
    return new Collection(this.db, this.path, this.filters, this.max, this.order, id);
  }
  limit(max) { return new Collection(this.db, this.path, this.filters, max, this.order, this.after); }
  select(...fields) { const copy = this.limit(this.max); copy.fields = fields; return copy; }
  get() { return Promise.resolve(this.db.query(this)); }
}

// No persisted write is visible until the callback succeeds and all writes validate.
// Firestore orders map keys and requires all transactional reads to precede writes.
class Store {
  constructor() { this.rows = new Map(); this.tail = Promise.resolve(); }
  collection(name) { return new Collection(this, name); }
  snap(ref) {
    return {id: ref.id, ref, exists: this.rows.has(ref.path), data: () => structuredClone(this.rows.get(ref.path))};
  }
  query(q) {
    const prefix = q.path + '/';
    let matches = [...this.rows.entries()].filter(([path, row]) =>
      path.startsWith(prefix) && !path.slice(prefix.length).includes('/') &&
      q.filters.every(([field, value, op]) => {
        const actual = field.split('.').reduce((obj, key) => obj?.[key], row);
        return op === '>' ? actual > value : op === '<' ? actual < value : actual === value;
      })
    );
    if (q.order === '__name__') {
      const key = path => Buffer.from(path.slice(prefix.length), 'utf8');
      matches.sort(([a], [b]) => key(a).compare(key(b)));
      if (q.after !== null) {
        const cursor = Buffer.from(q.after, 'utf8');
        matches = matches.filter(([path]) => key(path).compare(cursor) > 0);
      }
    }
    const docs = matches.slice(0, q.max).map(([path]) => this.snap(new Document(this, path)));
    if (q.fields) for (const snap of docs) {
      const row = snap.data();
      snap.data = () => Object.fromEntries(q.fields.filter(k => Object.hasOwn(row, k)).map(k => [k, row[k]]));
    }
    return {docs, size: docs.length, empty: docs.length === 0};
  }
  put(path, row) { this.rows.set(path, mapOrder(structuredClone(row))); }
  runTransaction(work) {
    const run = async () => {
      const writes = [];
      const add = (kind, r, v) => { writes.push([kind, r.path, structuredClone(v)]); };
      const read = async r => {
        assert.equal(writes.length, 0, 'Firestore forbids reads after staged writes');
        return r instanceof Collection ? this.query(r) : this.snap(r);
      };
      const tx = {
        get: read, getAll: (...refs) => Promise.all(refs.map(read)),
        set: (r, v) => add('set', r, v), create: (r, v) => add('create', r, v),
        update: (r, v) => add('update', r, v),
      };
      const result = await work(tx);
      const committed = new Map(this.rows);
      for (const [kind, path, row] of writes) {
        if (kind === 'create' && committed.has(path)) throw new Error('Document already exists: ' + path);
        if (kind === 'update' && !committed.has(path)) throw new Error('Document missing: ' + path);
        committed.set(path, mapOrder(kind === 'update' ? {...committed.get(path), ...row} : row));
      }
      this.rows = committed;
      return result;
    };
    const request = this.tail.then(run);
    this.tail = request.catch(() => {});
    return request;
  }
}

async function setup({attendance = ['present', 'late'], db = new Store(), tenant = defaultTenant,
  seed, stamp} = {}) {
  const institutionId = tenant;
  const root = 'institutions/' + institutionId;
  const people = peopleFor(institutionId);
  const state = {time: '2026-11-17T06:20:00.000Z'};
  const now = () => state.time;
  const serverTimestamp = stamp ?? now;
  const identities = new Map(Object.values(people).map(({uid, token}) => [uid,
    {uid, disabled: false, emailVerified: true, customClaims: {role: token.role, institutionId}}]));
  const getUser = async uid => {
    if (!identities.has(uid)) throw new Error('auth/user-not-found');
    return structuredClone(identities.get(uid));
  };
  const context = {db, serverTimestamp, now};
  const scope = {institutionId, departmentId};
  const put = (key, row) => seed ? seed(root + '/' + key, row) : db.put(root + '/' + key, row);
  const byCollection = name => db.query(new Collection(db, root + '/' + name)).docs.map(s => s.data());
  const base = {institutionId, status: 'published'};
  for (const [recordId, type, parentId] of [
    ['field_1', 'field', null], [departmentId, 'department', 'field_1'],
    ['spec_1', 'discipline', 'field_1'], ['track_1', 'track', 'spec_1'],
  ]) await put('academy_catalog/' + recordId, {...base, ...(type === 'discipline' ? {departmentId} : {}),
    recordId, parentId, type});
  for (const actor of Object.values(people).filter(u => u.token.role !== 'student')) {
    const rights = actor.token.role === 'admin' ? ['view', 'edit', 'approve', 'schedule', 'enroll'] : ['view', 'edit', 'schedule'];
    await put('academy_department_access/' + D.accessKey(departmentId, actor.uid), {
      ...scope, userUid: actor.uid, active: true, rights,
    });
  }

  async function departmentRecord(recordId, type, payload, mode = 'upsert', expectedRevision = 0) {
    const identityUid = payload?.userUid ?? payload?.studentUid;
    const verifiedIdentity = identityUid ? await getUser(identityUid) : undefined;
    const args = {...context, verifiedIdentity};
    const saved = await D.save({...args, auth: people.coordinator, input: {...scope,
      type, mode, recordId, expectedRevision, ...(mode === 'retire' ? {reason: 'Registration withdrawn by registrar'} : {payload})}});
    const submitted = await D.decide({...args, auth: people.coordinator, input: {
      ...scope, recordId, expectedRevision: saved.revision, action: 'submit'}});
    return D.decide({...args, auth: people.reviewer, input: {
      ...scope, recordId, expectedRevision: submitted.revision, action: 'approve'}});
  }
  await departmentRecord('term_1', 'term', {title: 'Fall', startDate: '2026-09-01', endDate: '2026-12-31', timeZone: 'Asia/Aden'});
  await departmentRecord('staff_1', 'staff', {title: 'Lecturer', userUid: people.teacher.uid, role: 'teacher', weeklyCapacityHours: 20});
  await departmentRecord('room_1', 'resource', {title: 'Hall', kind: 'classroom', capacityStudents: 30, units: 1, location: 'A01'});
  await departmentRecord('cohort_1', 'cohort', {title: 'Group', termId: 'term_1', specializationId: 'spec_1', trackId: 'track_1', capacityStudents: 30});
  const students = [people.student, people.classmate];
  for (const [i, u] of students.entries()) await departmentRecord('enroll_' + (i + 1), 'enrollment', {
    studentUid: u.uid, cohortId: 'cohort_1', enrolledOn: '2026-09-03', sourceReference: 'registrar-reference'});
  await departmentRecord('session_1', 'session', {title: 'Algebra', termId: 'term_1', cohortId: 'cohort_1',
    trackId: 'track_1', staffId: 'staff_1', resourceId: 'room_1', weekday: 2, startMinute: 540, endMinute: 600});
  const sheet = await A.save({...context, auth: people.teacher, input: {...scope, sessionId: 'session_1',
    date: appointment, mode: 'record', expectedRevision: 0, evidenceReference: 'proctor-roll-20261117',
    entries: students.map((u, i) => ({studentUid: u.uid, status: attendance[i]}))}});
  for (const [action, auth, revision] of [['submit', people.teacher, 1], ['approve', people.reviewer, 2]]) {
    await A.decide({...context, auth, input: {...scope, recordId: sheet.recordId, action, expectedRevision: revision}});
  }

  const draft = E.saveDraft(people.teacher, {...scope, examId, cohortId: 'cohort_1', courseId: 'track_1',
    title: 'Algebra final', resourceId: 'room_1', proctorUids: [people.teacher.uid],
    startAt: '2026-11-17T06:00:00.000Z', endAt: '2026-11-17T07:00:00.000Z',
    passPoints: 6, outcomeIds: ['out_1'], expectedRevision: 0, questions: [
      {id: 'q1', kind: 'multiple_choice', stem: '2+2', points: 4, options: ['four', 'five'], outcomeIds: ['out_1']},
      {id: 'q2', kind: 'essay', stem: 'Explain your answer', points: 6, rubric: 'private-marker-rubric', outcomeIds: ['out_1']},
    ]});
  const submit = E.decide(people.teacher, draft, 'submit', 1);
  const exam = E.decide(people.reviewer, submit, 'approve', 2);
  let priorDigest;
  for (const [record, action, actor] of [[draft, 'save', people.teacher], [submit, 'submit', people.teacher], [exam, 'approve', people.reviewer]]) {
    const digest = E.digest(record);
    await put('academy_examination_audit/' + examId + '_r' + record.revision,
      {examId, revision: record.revision, action, actorUid: actor.uid, digest, digestVersion: 2, ...(priorDigest ? {priorDigest} : {}), createdAt: serverTimestamp()});
    priorDigest = digest;
  }
  await put('academy_examinations/' + examId, {...exam, updatedAt: serverTimestamp()});
  return {db, now, getUser, byCollection, state, departmentRecord, identities, people, attendanceId: sheet.recordId};
}

module.exports = {setup, people, institutionId, departmentId, examId, root};
