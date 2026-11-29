'use strict';
const {txAll}=require('./tx_all.cjs');
/** V6.42: read-only reconciliation with APPROVED department sessions.
 * This never writes attendance or modifies the authoritative weekly sessions.
 * All four official record types and their latest revision receipts are checked
 * before a planner's resource claims can be approved.
 */
const D=require('./academy_department_enterprise_logic.cjs');
const R=require('./academy_schedule_resources.cjs');
const W=require('./academy_week_control_logic.cjs');
const LIMIT=120;
async function records(tx,root,deptId,type){
  const snap=await tx.get(root.collection('academy_department_records')
    .where('departmentId','==',deptId).where('type','==',type).limit(LIMIT+1));
  if(snap.size>LIMIT)throw Error('schedule_official_source_limit');
  return snap.docs.map(d=>{
    const row=d.data();
    if(row.recordId!==d.id||row.institutionId!==root.id||
      row.departmentId!==deptId||row.type!==type)
      throw Error('schedule_official_source_integrity_failed');
    return row;
  }).filter(r=>r.current?.active===true);
}
async function audited(tx,root,deptId,row){
  if(row.departmentId!==deptId||row.institutionId!==root.id||
    !Number.isSafeInteger(row.revision)||row.revision<1)
    throw Error('schedule_official_source_integrity_failed');
  const snap=await tx.get(root.collection('academy_department_audit')
    .doc(`${row.recordId}_r${row.revision}`));
  if(!snap.exists||!D.auditMatches(row,snap.data()))
    throw Error('schedule_official_source_audit_failed');
  return {...row.current,recordId:row.recordId,type:row.type};
}
async function check(tx,root,departmentId,plan,week,courseId,weekId){
  const claims=R.occurrences(plan,week,W.key(courseId,weekId),courseId);
  if(!claims.length)return {compared:0,officialSessions:0};
  const targetId=new Set(claims.map(c=>c.sessionId).filter(Boolean));
  const byKind={cohort:new Set(),staff:new Set(),resource:new Set()};
  claims.forEach(c=>byKind[c.kind].add(c.id));
  const [rawSessions,rawTerms,rawHolidays,rawExceptions]=await txAll([
    records(tx,root,departmentId,'session'),records(tx,root,departmentId,'term'),
    records(tx,root,departmentId,'holiday'),records(tx,root,departmentId,'exception')]);
  const selected=rawSessions.filter(r=>targetId.has(r.recordId)||
    ['cohort','staff','resource'].some(k=>byKind[k].has(r.current[`${k}Id`])));
  const termIds=new Set(selected.map(r=>r.current.termId));
  const selectedTerms=rawTerms.filter(r=>termIds.has(r.recordId));
  if(selectedTerms.length!==termIds.size)throw Error('schedule_official_term_missing');
  const selectedSessionsIds=new Set(selected.map(r=>r.recordId));
  const selectedExceptions=rawExceptions.filter(r=>selectedSessionsIds.has(r.current.sessionId));
  const selectedHolidays=rawHolidays.filter(r=>termIds.has(r.current.termId));
  const [sessions,terms,holidays,exceptions]=await txAll([
    txAll(selected.map(row=>audited(tx,root,departmentId,row))),
    txAll(selectedTerms.map(row=>audited(tx,root,departmentId,row))),
    txAll(selectedHolidays.map(row=>audited(tx,root,departmentId,row))),
    txAll(selectedExceptions.map(row=>audited(tx,root,departmentId,row))),
  ]);
  // A date-scoped lookup also captures sessions moved into a date from earlier
  // days, via the exception records in the independently approved source.
  const from=week.startOn,to=new Date(Date.parse(`${week.endOn}T00:00:00Z`)-86400000)
    .toISOString().slice(0,10);
  const entries=D.calendar({from,to,terms,holidays,sessions,exceptions});
  const sessionMap=new Map(sessions.map(s=>[s.recordId,s]));
  // Existing official sessions may use a different institutional time zone.
  // Refuse wall-clock comparison without a verified conversion policy.
  for(const session of sessions){
    const term=terms.find(t=>t.recordId===session.termId);
    if(term?.timeZone&&term.timeZone!==plan.timezone)
      throw Error('schedule_official_timezone_mismatch');
  }
  for(const claim of claims){
    const linked=claim.sessionId;
    if(linked){
      const session=sessionMap.get(linked);
      if(!session)throw Error('schedule_official_session_missing');
      const term=terms.find(t=>t.recordId===session.termId);
      if(term?.timeZone&&term.timeZone!==plan.timezone)
        throw Error('schedule_official_timezone_mismatch');
    }
    const matching=entries.filter(e=>e.date===claim.date&&
      claim.startSecond<e.endMinute*60&&e.startMinute*60<claim.endSecond&&
      e[`${claim.kind}Id`]===claim.id);
    if(linked){
      const same=matching.find(e=>e.sessionId===linked);
      if(!same||same.startMinute*60!==claim.startSecond||
        same.endMinute*60!==claim.endSecond)
        throw Error('schedule_official_session_mismatch');
      // A different official event for the same resource/date is still a clash.
      if(matching.some(e=>e.sessionId!==linked))
        throw Error('schedule_official_resource_conflict');
    }else if(matching.length)throw Error('schedule_official_resource_conflict');
  }
  return {compared:claims.length,officialSessions:entries.length};
}
module.exports={LIMIT,records,audited,check};
