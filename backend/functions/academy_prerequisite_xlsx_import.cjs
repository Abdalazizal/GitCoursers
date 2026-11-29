'use strict';
/** V6.56 workbook import. Strict, compressed-size-limited OOXML subset:
 * 2 sheets: Policies and Conditions. No formulas, macros, remote links,
 * DTDs, active content, or user-authored policy IDs are accepted.
 */
const zlib=require('node:zlib');
const crypto=require('node:crypto');
const Logic=require('./academy_prerequisite_logic.cjs');
const Bulk=require('./academy_prerequisite_bulk.cjs');
const {workbook}=require('./academy_prerequisite_cohort_xlsx.cjs');
const {crc32}=require('./academy_timetable_xlsx.cjs');
const HEAD1=['key','title','targetType','targetId','cohortId','strategy','effect','description'];
const HEAD2=['policyKey','order','type','id','minScore','startOn','endOn','requiredCount'];
const MAX_SIZE=90000,MAX_RAW=2*1024*1024;
function template(){return workbook([[HEAD1,['example','درس متقدم','lesson','lesson_advanced','','all','block','مسودة قابلة للتعديل']],
  [HEAD2,['example',1,'lesson','lesson_basic',100,'','',1]]]);}
function unzip(data){
  if(!Buffer.isBuffer(data)||data.length>MAX_SIZE||data.length<80)throw Error('prerequisite_xlsx_size_rejected');
  const end=data.lastIndexOf(Buffer.from([0x50,0x4b,0x05,0x06]));
  if(end<0||end+22>data.length||data.readUInt16LE(end+4)||data.readUInt16LE(end+6))
    throw Error('prerequisite_xlsx_zip_invalid');
  const count=data.readUInt16LE(end+10),dirSize=data.readUInt32LE(end+12),
    start=data.readUInt32LE(end+16),files=new Map();
  if(count<4||count>45||start+dirSize>end)throw Error('prerequisite_xlsx_zip_invalid');
  let off=start,total=0;
  for(let i=0;i<count;i++){
    if(off+46>data.length||data.readUInt32LE(off)!==0x02014b50)
      throw Error('prerequisite_xlsx_zip_invalid');
    const flags=data.readUInt16LE(off+8),method=data.readUInt16LE(off+10),
      checksum=data.readUInt32LE(off+16),packed=data.readUInt32LE(off+20),
      unpacked=data.readUInt32LE(off+24),len=data.readUInt16LE(off+28),
      extra=data.readUInt16LE(off+30),comment=data.readUInt16LE(off+32),
      localOff=data.readUInt32LE(off+42);
    if(!len||len>200||packed>MAX_SIZE||unpacked>MAX_RAW||
      flags&1||![0,8].includes(method)||off+46+len+extra+comment>data.length)
      throw Error('prerequisite_xlsx_zip_unsupported');
    const name=data.subarray(off+46,off+46+len).toString('utf8');
    if(name.includes('..')||name.startsWith('/')||name.includes('\\')||files.has(name)||
      /(?:vbaProject|externalLink|embeddings|activeX|oleObject)/i.test(name))
      throw Error('prerequisite_xlsx_zip_unsafe');
    total+=unpacked;if(total>MAX_RAW)throw Error('prerequisite_xlsx_zip_bomb');
    if(localOff+30>data.length||data.readUInt32LE(localOff)!==0x04034b50)
      throw Error('prerequisite_xlsx_zip_invalid');
    const localLen=data.readUInt16LE(localOff+26),localExtra=data.readUInt16LE(localOff+28),
      bytesStart=localOff+30+localLen+localExtra;
    if(bytesStart+packed>data.length)throw Error('prerequisite_xlsx_zip_invalid');
    const payload=data.subarray(bytesStart,bytesStart+packed);
    const raw=method===8?zlib.inflateRawSync(payload,{maxOutputLength:MAX_RAW}):payload;
    if(raw.length!==unpacked||crc32(raw)!==checksum)throw Error('prerequisite_xlsx_checksum_invalid');
    const xml=raw.toString('utf8');
    if(/\.(?:xml|rels)$/i.test(name)&&
      (/<\!DOCTYPE|<\!ENTITY|TargetMode\s*=\s*[\"']External[\"']|\b(?:externalLink|oleObject|vbaProject)\b/i.test(xml)))
      throw Error('prerequisite_xlsx_zip_unsafe');
    files.set(name,xml);off+=46+len+extra+comment;
  }
  if(off!==start+dirSize)throw Error('prerequisite_xlsx_zip_invalid');
  return files;
}
function decoded(value){
  if(/&(?!amp;|lt;|gt;|quot;|apos;|#(?:x[0-9a-fA-F]+|[0-9]+);)/.test(value))
    throw Error('prerequisite_xlsx_entity_unsupported');
  return value.replace(/&(#x[0-9a-fA-F]+|#[0-9]+|amp|lt|gt|quot|apos);/g,(_,e)=>{
    if(e[0]==='#'){const num=e[1].toLowerCase()==='x'?parseInt(e.slice(2),16):parseInt(e.slice(1),10);
      if(!num||num>0x10ffff||num<32)throw Error('prerequisite_xlsx_invalid_entity');
      return String.fromCodePoint(num);}
    return {amp:'&',lt:'<',gt:'>',quot:'"',apos:"'"}[e];
  });
}
function xmlCheck(xml){if(typeof xml!=='string'||xml.length>MAX_RAW||/<!DOCTYPE|<!ENTITY|<\?xml-stylesheet|<f(?:\s|>)/i.test(xml))
  throw Error('prerequisite_xlsx_unsafe_xml');}
function shared(files){const xml=files.get('xl/sharedStrings.xml');if(!xml)return [];
  xmlCheck(xml);const chunks=[...xml.matchAll(/<si(?:\s[^>]*)?>([\s\S]*?)<\/si>/g)];
  if(chunks.length>1000)throw Error('prerequisite_xlsx_string_limit');
  return chunks.map(m=>[...m[1].matchAll(/<t(?:\s[^>]*)?>([\s\S]*?)<\/t>/g)]
    .map(x=>decoded(x[1])).join(''));
}
function sheet(xml,strings){xmlCheck(xml);const output=[];const seenRows=new Set();
  for(const match of xml.matchAll(/<row\b([^>]*)>([\s\S]*?)<\/row>/g)){
    const number=/\br="(\d+)"/.exec(match[1]);
    if(!number||Number(number[1])<1||Number(number[1])>400||seenRows.has(number[1]))
      throw Error('prerequisite_xlsx_row_invalid');seenRows.add(number[1]);
    const row=[],seen=new Set();
    for(const cell of match[2].matchAll(/<c\b([^>]*?)(?:\s*\/>|>([\s\S]*?)<\/c>)/g)){
      const ref=/\br="([A-Z]+)(\d+)"/.exec(cell[1]);
      if(!ref||ref[2]!==number[1]||ref[1].length!==1||ref[1]<'A'||ref[1]>'H'||seen.has(ref[1]))
        throw Error('prerequisite_xlsx_cell_invalid');seen.add(ref[1]);
      const type=/\bt="([^"]+)"/.exec(cell[1])?.[1]||'n',body=cell[2]||'';
      let text='';
      if(type==='inlineStr')text=[...body.matchAll(/<t(?:\s[^>]*)?>([\s\S]*?)<\/t>/g)]
        .map(m=>decoded(m[1])).join('');
      else if(type==='s'||type==='n'||type==='str'){
        text=decoded(/<v>([\s\S]*?)<\/v>/.exec(body)?.[1]||'');
        if(type==='s'){const index=Number(text);
          if(!Number.isSafeInteger(index)||index<0||index>=strings.length)throw Error('prerequisite_xlsx_shared_index_invalid');
          text=strings[index];}
      }else throw Error('prerequisite_xlsx_unsupported_cell');
      if(text.length>1500)throw Error('prerequisite_xlsx_cell_too_long');
      row[ref[1].charCodeAt(0)-65]=text;
    }
    output.push(row);
  }
  if(!output.length)throw Error('prerequisite_xlsx_empty_sheet');
  return output.map(r=>Array.from({length:8},(_,i)=>r[i]??''));
}
function parse(buffer){const files=unzip(buffer),strings=shared(files);
  if(!files.has('xl/workbook.xml')||!files.has('xl/worksheets/sheet1.xml')||
    !files.has('xl/worksheets/sheet2.xml'))throw Error('prerequisite_xlsx_missing_sheets');
  const a=sheet(files.get('xl/worksheets/sheet1.xml'),strings),
    b=sheet(files.get('xl/worksheets/sheet2.xml'),strings);
  if(JSON.stringify(a[0])!==JSON.stringify(HEAD1)||JSON.stringify(b[0])!==JSON.stringify(HEAD2))
    throw Error('prerequisite_xlsx_schema_mismatch');
  if(a.length<2||a.length>9||b.length<2||b.length>129)
    throw Error('prerequisite_xlsx_batch_limit');
  const profiles=new Map();
  for(const r of a.slice(1)){
    if(!/^[A-Za-z0-9_-]{1,64}$/.test(r[0])||profiles.has(r[0]))throw Error('prerequisite_xlsx_duplicate_key');
    profiles.set(r[0],{title:r[1],description:r[7],targetType:r[2],targetId:r[3],
      cohortId:r[4],strategy:r[5],effect:r[6],startOn:'',endOn:'',requiredCount:1,
      conditions:[],replacesPolicyId:''});
  }
  const ranks=new Set();
  for(const r of b.slice(1)){
    const p=profiles.get(r[0]),order=Number(r[1]);
    if(!p||!Number.isSafeInteger(order)||order<1||order>16||ranks.has(`${r[0]}:${order}`))
      throw Error('prerequisite_xlsx_condition_invalid');ranks.add(`${r[0]}:${order}`);
    const num=Number(r[4]),count=Number(r[7]);
    if(!Number.isSafeInteger(num)||!Number.isSafeInteger(count))throw Error('prerequisite_xlsx_numeric_invalid');
    const detail={type:r[2],id:r[3],minScore:num};
    p.conditions.push({order,detail});
    if(p.conditions.length===1){p.startOn=r[5];p.endOn=r[6];p.requiredCount=count;}
    else if(p.startOn!==r[5]||p.endOn!==r[6]||p.requiredCount!==count)
      throw Error('prerequisite_xlsx_policy_fields_conflict');
  }
  return [...profiles].map(([key,p])=>{
    p.conditions.sort((x,y)=>x.order-y.order);
    if(!p.conditions.length||p.conditions.some((x,i)=>x.order!==i+1))throw Error('prerequisite_xlsx_missing_conditions');
    p.conditions=p.conditions.map(x=>x.detail);
    return {key,profile:Logic.profile(p)};
  });
}
function idFor(key,buffer,uid){return 'pr_'+crypto.createHash('sha256').update(Buffer.concat([
  Buffer.from(uid+'\0'+key+'\0'),buffer])).digest('base64url').slice(0,22);}
async function run({db,input,auth,serverTimestamp}){
  if(typeof input.xlsxBase64!=='string'||input.xlsxBase64.length>125000||
    !/^[A-Za-z0-9+/]+={0,2}$/.test(input.xlsxBase64))throw Error('prerequisite_xlsx_invalid_base64');
  const bytes=Buffer.from(input.xlsxBase64,'base64');
  if(bytes.toString('base64')!==input.xlsxBase64)throw Error('prerequisite_xlsx_invalid_base64');
  const policies=parse(bytes),items=policies.map(p=>({policyId:idFor(p.key,bytes,auth.uid),profile:p.profile}));
  // Reuse exactly the same role checks, source integrity checks, transaction
  // validation and audit writes as JSON import. Never create published policies.
  const preview=input.action==='xlsxPreview';
  const result=await Bulk.run({db,input:{...input,action:preview?'batchPreview':'batchCreateDrafts',items},
    auth,serverTimestamp});
  return {...result,format:'validated_xlsx',source:'server_parsed_ooxml',
    doesNotPublish:true};
}
module.exports={template,unzip,parse,sheet,shared,idFor,run,HEAD1,HEAD2};
