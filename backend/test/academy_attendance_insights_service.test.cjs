'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const D=require('../functions/academy_department_enterprise_logic.cjs');
const T=require('../functions/academy_department_enterprise_transaction.cjs');
const Api=require('../functions/academy_attendance_insights_transaction.cjs');
const inst='school_01',dept='dept_1';
const base=`institutions/${inst}`;
const auth={uid:'admin_a',token:{institutionId:inst,role:'admin',email_verified:true}};
class Ref{
  constructor(db,path){this.db=db;this.path=path;this.id=path.split('/').at(-1);}
  collection(name){return new Collection(this.db,`${this.path}/${name}`);}
  async get(){const val=this.db.values.get(this.path);
    return {exists:val!=null,data:()=>structuredClone(val)};}
}
class Collection{
  constructor(db,path){this.db=db;this.path=path;}
  doc(id){return new Ref(this.db,`${this.path}/${id}`);}
  where(field,op,value){assert.equal(op,'==');return new Query(this.db,this.path,[{field,value}]);}
}
class Query{
  constructor(db,path,filters,start=null,limitValue=1e8){
    Object.assign(this,{db,path,filters,start,limitValue});}
  orderBy(field){assert.equal(field.toString(),'__name__');return this;}
  startAfter(id){return new Query(this.db,this.path,this.filters,id,this.limitValue);}
  limit(n){return new Query(this.db,this.path,this.filters,this.start,n);}
  async get(){const docs=[...this.db.values].filter(([path,row])=>
    path.startsWith(this.path+'/')&&!path.slice(this.path.length+1).includes('/')&&
    this.filters.every(({field,value})=>row[field]===value)&&
    (!this.start||path.split('/').at(-1)>this.start))
    .sort(([a],[b])=>a.localeCompare(b))
    .slice(0,this.limitValue).map(([path,row])=>({id:path.split('/').at(-1),
      data:()=>structuredClone(row)}));
    return {size:docs.length,docs};}
}
class DB{
  constructor(count=120){this.values=new Map();
    this.put(`academy_catalog/${dept}`,{institutionId:inst,recordId:dept,
      type:'department',status:'published'});
    this.put(`academy_department_access/${T.accessKey(dept,auth.uid)}`,
      {institutionId:inst,departmentId:dept,userUid:auth.uid,rights:['view','approve'],active:true});
    for(let i=0;i<count;i++)this.putSheet(i);
  }
  collection(name){return new Collection(this,name);}
  put(rel,data){this.values.set(`${base}/${rel}`,structuredClone(data));}
  putSheet(i){const id=`att_${String(i).padStart(4,'0')}`;
    const row={recordId:id,institutionId:inst,departmentId:dept,
      sessionId:'session_1',date:'2026-11-17',revision:3,
      workflowStatus:'approved',current:{active:true,
        occurrence:{cohortId:i%2?'cohort_2':'cohort_1'},
        entries:Array.from({length:6},(_,j)=>({studentUid:`student_${j+1}`,
          status:j===0?'absent':'present'}))}};
    this.put(`academy_department_attendance/${id}`,row);
    this.put(`academy_department_attendance_audit/${id}_r3`,
      D.auditEvent('approve',auth.uid,null,row,'2026-11-20T08:00:00Z'));
  }
}
const request=(rest={})=>({institutionId:inst,departmentId:dept,
  from:'2026-11-01',to:'2026-11-30',pageSize:30,...rest});
test('audited records paginate through 123 sheets without duplicates or false global rates',async()=>{
  const db=new DB(123),ids=new Set();let cursor,total=0,pages=0;
  do {
    const r=await Api.report({db,input:request({cursor}),auth});
    assert.ok(r.page.scanned<=30);
    assert.ok(r.insights.approvedSheetsCounted<=30);
    assert.match(r.insights.scope,/page_not_sis/);
    if(r.page.firstId)assert.ok(!ids.has(r.page.firstId));
    if(r.page.firstId)ids.add(r.page.firstId);
    total+=r.page.scanned;pages++;
    cursor=r.page.nextCursor;
    if(cursor)assert.equal(r.page.isComplete,false);
    else assert.equal(r.page.isComplete,true);
  }while(cursor);
  assert.equal(total,123);assert.equal(pages,5);
});
test('non-admin and admin without live grant cannot read detailed report',async()=>{
  const db=new DB(5);
  await assert.rejects(Api.report({db,input:request(),auth:{uid:'teacher_a',
    token:{institutionId:inst,role:'teacher',email_verified:true}}}),/permission_denied/);
  await assert.rejects(Api.report({db,input:request(),auth:{uid:'other_admin',
    token:auth.token}}),/department_permission_denied/);
});
test('altering a saved record or its latest approval audit fails closed',async()=>{
  const db=new DB(5);db.values.get(`${base}/academy_department_attendance/att_0000`)
    .current.entries[0].status='present';
  await assert.rejects(Api.report({db,input:request(),auth}),/attendance_audit_integrity_failed/);
  const other=new DB(5);other.values.delete(`${base}/academy_department_attendance_audit/att_0000_r3`);
  await assert.rejects(Api.report({db:other,input:request(),auth}),/attendance_audit_integrity_failed/);
});
test('pagination continues across dates and cohort filters without inventing full coverage',async()=>{
  const db=new DB(61);
  const a=await Api.report({db,input:request({cohortId:'cohort_1',pageSize:20}),auth});
  assert.equal(a.page.scanned,20);
  assert.equal(a.page.matched,10);
  assert.ok(a.page.nextCursor);
  const b=await Api.report({db,input:request({cursor:a.page.nextCursor,
    cohortId:'cohort_1',pageSize:20}),auth});
  assert.equal(b.page.matched,10);
});
test('CSV contains only the authorized, latest-audited current page',async()=>{
  const db=new DB(35);
  const response=await Api.report({db,input:request({format:'csv'}),auth});
  assert.match(response.csv,/PAGE_ONLY_NOT_INSTITUTION_COMPLETE/);
  assert.equal(response.csv.split('\r\n').filter(x=>x.startsWith('\"att_')).length,30);
  assert.equal(response.page.isComplete,false);
});
