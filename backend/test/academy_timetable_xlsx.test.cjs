'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const zlib=require('node:zlib');
const X=require('../functions/academy_timetable_xlsx.cjs');
const S=require('../functions/academy_daily_schedule_logic.cjs');
function inspect(file){const seen=new Map();let offset=0;
  while(offset<file.length&&file.readUInt32LE(offset)===0x04034b50){
    const compression=file.readUInt16LE(offset+8),crc=file.readUInt32LE(offset+14);
    const compressed=file.readUInt32LE(offset+18),uncompressed=file.readUInt32LE(offset+22);
    const nameSize=file.readUInt16LE(offset+26),extra=file.readUInt16LE(offset+28);
    const name=file.subarray(offset+30,offset+30+nameSize).toString('utf8');
    const dataStart=offset+30+nameSize+extra,packed=file.subarray(dataStart,dataStart+compressed);
    const data=compression===8?zlib.inflateRawSync(packed):packed;
    assert.equal(data.length,uncompressed);assert.equal(X.crc32(data),crc);
    seen.set(name,data.toString('utf8'));offset=dataStart+compressed;
  }
  assert.equal(file.readUInt32LE(offset),0x02014b50);
  assert.equal(file.readUInt32LE(file.length-22),0x06054b50);
  assert.equal(file.readUInt16LE(file.length-12),seen.size);
  return seen;
}
const slot=(name='أمن الشبكات')=>({id:'slot_a',type:'lesson',startSecond:32401,
  endSecond:32402,track:'main',title:name,description:'مفهوم المتطلبات',location:'المختبر',
  lessonId:'lesson_1',cohortId:'cohort_1',staffId:'teacher_1',resourceId:'room_1',sessionId:'',
  points:2,reminderBeforeSeconds:0,color:'navy',visible:true});
const days=()=>Array.from({length:7},(_,day)=>({day,enabled:true,title:'يوم',notes:'',slots:day===0?[slot()]:[]}));
function sample(){return S.canonical({mode:'published',title:'جدول عربي',timezone:'Asia/Aden',notes:'',
  days:days(),exceptions:[{date:'2026-11-24',day:1,closed:true,reason:'عطلة معتمدة',slots:[]}]},
  {lessonIds:['lesson_1'],startOn:'2026-11-23',endOn:'2026-11-30'});}
test('native XLSX has real valid ZIP structure, worksheet content types and three sheets',()=>{
  const buffer=X.workbook(sample(),'course_1','week_1'),files=inspect(buffer);
  assert.equal(files.size,8);
  assert.match(files.get('[Content_Types].xml'),/spreadsheetml\.sheet\.main\+xml/);
  assert.match(files.get('xl/workbook.xml'),/الأنشطة/);
  assert.match(files.get('xl/workbook.xml'),/الاستثناءات/);
  assert.match(files.get('xl/workbook.xml'),/المؤشرات/);
  assert.match(files.get('xl/worksheets/sheet1.xml'),/أمن الشبكات/);
  assert.match(files.get('xl/worksheets/sheet1.xml'),/09:00:01/);
  assert.match(files.get('xl/worksheets/sheet1.xml'),/<v>1<\/v>/);
  assert.match(files.get('xl/worksheets/sheet1.xml'),/rightToLeft="1"/);
  assert.match(files.get('xl/worksheets/sheet2.xml'),/عطلة معتمدة/);
  assert.match(files.get('xl/worksheets/sheet3.xml'),/جدول عربي/);
});
test('untrusted Excel-looking text remains inert inline strings and XML escaped',()=>{
  const plan=sample();plan.days[0].slots[0].title='=HYPERLINK("http://evil.invalid", "& <س>")';
  const files=inspect(X.workbook(plan,'course_1','week_1'));
  const xml=files.get('xl/worksheets/sheet1.xml');
  assert.ok(xml.includes('t="inlineStr"'));
  assert.ok(xml.includes('=HYPERLINK(&quot;http://evil.invalid&quot;, &quot;&amp; &lt;س&gt;&quot;)'));
  assert.ok(!xml.includes('<f>'));
  assert.ok(!xml.includes('<HYPERLINK'));
});
test('staff-only table retains approved exception and resource metadata, not student grades',()=>{
  const tables=X.buildTables(sample(),'course_1','week_1');
  assert.equal(tables[0].length,2);
  assert.equal(tables[0][1][12],'teacher_1');
  assert.equal(tables[0][1][13],'room_1');
  assert.equal(tables[1][1][2],'مغلق');
  assert.equal(tables[2].find(row=>row[0]==='عدد الأنشطة في الأيام المفعلة')[1],1);
  assert.ok(!JSON.stringify(tables).includes('studentUid'));
});
test('native XLSX exporter is deterministic for identical approved schedule',()=>{
  const a=X.workbook(sample(),'course_1','week_1');
  const b=X.workbook(sample(),'course_1','week_1');
  assert.ok(a.equals(b));
});
