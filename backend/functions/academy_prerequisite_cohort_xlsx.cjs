'use strict';
/** Arabic right-to-left Excel export of completed, privacy-cleared aggregate ONLY. */
const {zip}=require('./academy_timetable_xlsx.cjs');
const xml=v=>String(v??'').replace(/&/g,'&amp;').replace(/</g,'&lt;')
  .replace(/>/g,'&gt;').replace(/"/g,'&quot;').replace(/'/g,'&apos;')
  .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/g,'');
function cell(value,r,c){const ref=String.fromCharCode(65+c)+r;
  if(typeof value==='number'&&Number.isFinite(value))return `<c r="${ref}"><v>${value}</v></c>`;
  // Excel inlineStr, never formula. Preserve strings starting with formula prefixes as text.
  return `<c r="${ref}" t="inlineStr"><is><t xml:space="preserve">${xml(value)}</t></is></c>`;
}
function sheet(rows){return '<?xml version="1.0" encoding="UTF-8"?>'+
  '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'+
  '<sheetViews><sheetView rightToLeft="1" workbookViewId="0"/></sheetViews><sheetData>'+
  rows.map((columns,i)=>`<row r="${i+1}">${columns.map((v,j)=>cell(v,i+1,j)).join('')}</row>`).join('')+
  '</sheetData></worksheet>';}
function workbook(rows){
  if(!Array.isArray(rows)||rows.length!==2||rows.some(s=>!Array.isArray(s)||!s.length||
     s.some(row=>!Array.isArray(row)||row.length>8)))throw Error('prerequisite_xlsx_invalid_data');
  const names=['مؤشرات الشعبة','نطاق التقرير'];
  const types='<?xml version="1.0" encoding="UTF-8"?>'+
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'+
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'+
    '<Default Extension="xml" ContentType="application/xml"/>'+
    '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'+
    names.map((_,i)=>`<Override PartName="/xl/worksheets/sheet${i+1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`).join('')+
    '</Types>';
  const wb='<?xml version="1.0" encoding="UTF-8"?>'+
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'+
    names.map((n,i)=>`<sheet name="${n}" sheetId="${i+1}" r:id="rId${i+1}"/>`).join('')+'</sheets></workbook>';
  const wbRel='<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'+
    names.map((_,i)=>`<Relationship Id="rId${i+1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i+1}.xml"/>`).join('')+'</Relationships>';
  const rel='<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>';
  return zip([['[Content_Types].xml',types],['_rels/.rels',rel],['xl/workbook.xml',wb],
    ['xl/_rels/workbook.xml.rels',wbRel],...rows.map((entries,i)=>[`xl/worksheets/sheet${i+1}.xml`,sheet(entries)])]);
}
function fromReport(report,metadata){
  if(!report?.complete||report.privacySuppressed||report.stale||
    !Number.isSafeInteger(report.eligible)||report.eligible<5)
    throw Error('prerequisite_cohort_report_not_publishable');
  return workbook([[['المؤشر','القيمة'],['الطلاب المقبولون',report.eligible],
    ['استوفوا الشروط',report.satisfied],['المقفلون',report.blocked],
    ['الإعفاءات وخارج الفترة',report.waived],['الإرشادي',report.advisory],
    ['نسبة الاستيفاء %',report.satisfiedRate],['نسبة القفل %',report.blockedRate]],
    [['الحقل','القيمة'],['معرف الدورة',metadata.courseId],
    ['معرف الشعبة',metadata.cohortId],['معرف السياسة',metadata.policyId],
    ['تاريخ اكتمال المسح',report.completedAtUtc],
    ['المنهج','أعضاء الشعبة النشطون المقبولون فقط دون تكرار'],
    ['سلامة التقرير','مكتمل وليس قرار فتح محتوى مباشر'],
    ['الخصوصية','بيانات مجمعة فقط، بلا معرفات طلاب']]]);
}
module.exports={workbook,fromReport,xml};
