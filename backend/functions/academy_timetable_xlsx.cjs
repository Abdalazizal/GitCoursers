'use strict';
/** Deterministic, dependency-free XLSX for a trusted, already-approved timetable.
 * All user values are Excel inline strings (never formulas), including leading =,
 * +, -, @, and tabs. The workbook never includes student PII or official marks.
 */
const zlib=require('node:zlib');
const NAMES=['الأنشطة','الاستثناءات','المؤشرات'];
const DAYS=['الإثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'];
const CRC_TABLE=Array.from({length:256},(_,i)=>{let c=i;for(let j=0;j<8;j++)c=c&1?0xedb88320^(c>>>1):c>>>1;return c>>>0;});
function crc32(buffer){let crc=0xffffffff;for(const n of buffer)crc=CRC_TABLE[(crc^n)&255]^(crc>>>8);return (crc^0xffffffff)>>>0;}
function le16(n){const b=Buffer.alloc(2);b.writeUInt16LE(n);return b;}
function le32(n){const b=Buffer.alloc(4);b.writeUInt32LE(n>>>0);return b;}
function zip(files){const local=[],central=[];let offset=0;
  for(const [name,xml] of files){
    const raw=Buffer.from(xml,'utf8'),nameBytes=Buffer.from(name,'utf8'),packed=zlib.deflateRawSync(raw,{level:8});
    const check=crc32(raw),head=Buffer.concat([
      le32(0x04034b50),le16(20),le16(0x0800),le16(8),le16(0),le16(0),
      le32(check),le32(packed.length),le32(raw.length),le16(nameBytes.length),le16(0),nameBytes]);
    local.push(head,packed);
    central.push(Buffer.concat([le32(0x02014b50),le16(20),le16(20),le16(0x0800),le16(8),
      le16(0),le16(0),le32(check),le32(packed.length),le32(raw.length),
      le16(nameBytes.length),le16(0),le16(0),le16(0),le16(0),le32(0),le32(offset),nameBytes]));
    offset+=head.length+packed.length;
  }
  const catalog=Buffer.concat(central);
  return Buffer.concat([...local,catalog,le32(0x06054b50),le16(0),le16(0),le16(files.length),
    le16(files.length),le32(catalog.length),le32(offset),le16(0)]);
}
const xmlEsc=v=>String(v??'').replace(/&/g,'&amp;').replace(/</g,'&lt;')
  .replace(/>/g,'&gt;').replace(/"/g,'&quot;').replace(/'/g,'&apos;')
  .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/g,'');
function column(n){let out='';for(let x=n;x>0;x=Math.floor((x-1)/26))out=String.fromCharCode(65+(x-1)%26)+out;return out;}
function cell(value,row,col,header){const ref=column(col)+row,style=header? ' s="1"':'';
  if(typeof value==='number'&&Number.isFinite(value))return `<c r="${ref}"${style}><v>${value}</v></c>`;
  return `<c r="${ref}" t="inlineStr"${style}><is><t xml:space="preserve">${xmlEsc(value)}</t></is></c>`;
}
function sheet(matrix){const widths=matrix[0].map((_,idx)=>idx===0?22:idx<5?20:24);
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>`+
    `<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">`+
    `<sheetViews><sheetView rightToLeft="1" workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>`+
    `<cols>${widths.map((w,i)=>`<col min="${i+1}" max="${i+1}" width="${w}" customWidth="1"/>`).join('')}</cols>`+
    `<sheetData>${matrix.map((entries,i)=>`<row r="${i+1}">${entries.map((v,j)=>cell(v,i+1,j+1,i===0)).join('')}</row>`).join('')}</sheetData>`+
    `<autoFilter ref="A1:${column(matrix[0].length)}${Math.max(1,matrix.length)}"/>`+
    `</worksheet>`;
}
function clock(n){return `${String(Math.floor(n/3600)).padStart(2,'0')}:${String(Math.floor((n%3600)/60)).padStart(2,'0')}:${String(n%60).padStart(2,'0')}`;}
function buildTables(plan,courseId,weekId){
  const main=[['الدورة','الأسبوع','اليوم','نوع النشاط','العنوان','البداية','النهاية','المدة (ثانية)','المسار','الموقع','الدرس','الشعبة','المعلم','القاعة','الحصة الرسمية','النقاط','تنبيه قبل (ثانية)','مرئي للطالب']];
  const exceptions=[['التاريخ','اليوم','نوع الاستثناء','السبب','عنوان النشاط','البداية','النهاية','المدة (ثانية)','المسار','القاعة']];
  let total=0,visible=0,seconds=0,enabled=0;
  for(const day of plan.days){if(day.enabled)enabled++;
    for(const s of day.slots){if(!day.enabled)continue;total++;if(s.visible)visible++;seconds+=s.endSecond-s.startSecond;
      main.push([courseId,weekId,DAYS[day.day],s.type,s.title,clock(s.startSecond),clock(s.endSecond),
        s.endSecond-s.startSecond,s.track,s.location,s.lessonId,s.cohortId,s.staffId,s.resourceId,s.sessionId,
        s.points,s.reminderBeforeSeconds,s.visible?'نعم':'لا']);}}
  for(const ex of plan.exceptions){
    if(ex.closed)exceptions.push([ex.date,DAYS[ex.day],'مغلق',ex.reason,'','','','','','']);
    else if(!ex.slots.length)exceptions.push([ex.date,DAYS[ex.day],'تعويضي',ex.reason,'','','','','','']);
    for(const s of ex.closed?[]:ex.slots)exceptions.push([ex.date,DAYS[ex.day],'تعويضي',ex.reason,
      s.title,clock(s.startSecond),clock(s.endSecond),s.endSecond-s.startSecond,s.track,s.resourceId]);
  }
  const stats=[['المؤشر','القيمة'],['الدورة',courseId],['الأسبوع',weekId],['عنوان الخطة',plan.title],
    ['حالة النشر',plan.mode],['المنطقة الزمنية',plan.timezone],['عدد الأيام المفعلة',enabled],
    ['عدد الأنشطة في الأيام المفعلة',total],['عدد الأنشطة الظاهرة',visible],
    ['إجمالي الثواني المخططة',seconds],['عدد الاستثناءات',plan.exceptions.length],
    ['ملاحظة','خطة معتمدة داخليًا، لا تمثل حضورًا أو درجات رسمية']];
  return [main,exceptions,stats];
}
function workbook(plan,courseId,weekId){
  const tables=buildTables(plan,courseId,weekId);
  const content=`<?xml version="1.0" encoding="UTF-8"?>`+
    `<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">`+
    `<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>`+
    `<Default Extension="xml" ContentType="application/xml"/>`+
    `<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>`+
    `<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>`+
    NAMES.map((_,i)=>`<Override PartName="/xl/worksheets/sheet${i+1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`).join('')+
    `</Types>`;
  const workbookXml=`<?xml version="1.0" encoding="UTF-8"?>`+
    `<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">`+
    `<sheets>${NAMES.map((n,i)=>`<sheet name="${n}" sheetId="${i+1}" r:id="rId${i+1}"/>`).join('')}</sheets></workbook>`;
  const rels=`<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">`+
    NAMES.map((_,i)=>`<Relationship Id="rId${i+1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i+1}.xml"/>`).join('')+
    `<Relationship Id="rId${NAMES.length+1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>`;
  const styles=`<?xml version="1.0" encoding="UTF-8"?>`+
    `<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">`+
    `<fonts count="2"><font><sz val="11"/></font><font><b/><sz val="11"/><color rgb="FFE5C17B"/></font></fonts>`+
    `<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF14233B"/><bgColor indexed="64"/></patternFill></fill></fills>`+
    `<borders count="1"><border/></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>`+
    `<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment horizontal="right"/></xf>`+
    `<xf numFmtId="0" fontId="1" fillId="1" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment horizontal="right"/></xf></cellXfs>`+
    `</styleSheet>`;
  const rootRels=`<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">`+
    `<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>`;
  return zip([['[Content_Types].xml',content],['_rels/.rels',rootRels],['xl/workbook.xml',workbookXml],
    ['xl/_rels/workbook.xml.rels',rels],['xl/styles.xml',styles],
    ...tables.map((rows,i)=>[`xl/worksheets/sheet${i+1}.xml`,sheet(rows)])]);
}
module.exports={workbook,buildTables,zip,crc32,NAMES};
