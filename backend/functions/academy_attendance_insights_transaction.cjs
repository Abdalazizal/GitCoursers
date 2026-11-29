'use strict';
const D=require('./academy_department_enterprise_logic.cjs');
const T=require('./academy_department_enterprise_transaction.cjs');
const S=require('./academy_attendance_transaction.cjs');
const L=require('./academy_attendance_insights_logic.cjs');
/** Exported for local fake-Firestore tests; live callable wraps authentication. */
async function report({db,input,auth,documentIdField="__name__"}){
  const v=L.request(input);
  D.assertActor(auth,v.institutionId,'admin');
  const p=T.paths(db,v.institutionId,v.departmentId);
  const catalog=await p.catalog.get();
  if(!catalog.exists||catalog.data().type!=='department'||
    catalog.data().status!=='published'||catalog.data().institutionId!==v.institutionId)
    throw Error('department_not_published');
  const granted=await p.access.doc(T.accessKey(v.departmentId,auth.uid)).get();
  D.assertAccess(auth,granted.exists?granted.data():null,v.departmentId,'approve');
  let query=S.collections(p).sheets.where('departmentId','==',v.departmentId)
    .orderBy(documentIdField);
  if(v.cursor)query=query.startAfter(v.cursor);
  const snap=await query.limit(v.pageSize+1).get();
  const raw=snap.docs.slice(0,v.pageSize);
  const nextCursor=snap.docs.length>v.pageSize?raw.at(-1).id:null;
  const rows=await Promise.all(raw.map(async doc=>{
    const row=L.verified(doc.data(),v.institutionId,v.departmentId,doc.id);
    const audit=await S.collections(p).audit.doc(`${row.recordId}_r${row.revision}`).get();
    if(!audit.exists||!D.auditMatches(row,audit.data()))
      throw Error('attendance_audit_integrity_failed');
    return row;
  }));
  const selected=L.rowsForPage(rows,v);
  const meta={firstId:raw[0]?.id||null,lastId:raw.at(-1)?.id||null,
    nextCursor,isComplete:nextCursor===null};
  return {scope:'department_audited_attendance_page_only',
    window:{from:v.from,to:v.to},filters:{cohortId:v.cohortId??null,
      sessionId:v.sessionId??null},
    page:{size:v.pageSize,scanned:raw.length,matched:selected.length,...meta,
      coverage:meta.isComplete?'all_department_sheets_examined_within_page_chain':
        'partial_department_page_more_records_exist'},
    insights:L.calc(selected),
    csv:v.format==='csv'?L.csv(selected,meta):undefined,
    asOf:new Date().toISOString(),
    officialAcademicGradeEvidence:false};
}
module.exports={report};
