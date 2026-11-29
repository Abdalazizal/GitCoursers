'use strict';
const crypto=require('node:crypto');
const ALLOWED={'image/png':{ext:['png'],sign:Buffer.from([137,80,78,71,13,10,26,10])},
 'image/jpeg':{ext:['jpg','jpeg'],sign:Buffer.from([255,216,255])},
 'application/pdf':{ext:['pdf'],sign:Buffer.from('%PDF-')}};
const MAX_FILE=5*1024*1024,MAX_TEXT=160000;
function readFile(input){
  if(input.consent!==true)throw Error('ocr_consent_required');
  const mime=input.mimeType,valid=ALLOWED[mime];
  if(!valid||typeof input.fileName!=='string'||input.fileName.length>150||
    !valid.ext.some(ext=>input.fileName.toLowerCase().endsWith('.'+ext))||
    typeof input.base64!=='string'||input.base64.length>Math.ceil(MAX_FILE*4/3)+4||
    !/^[A-Za-z0-9+/]+={0,2}$/.test(input.base64))throw Error('ocr_invalid_file');
  const data=Buffer.from(input.base64,'base64');
  if(!data.length||data.length>MAX_FILE||!data.subarray(0,valid.sign.length).equals(valid.sign)||
    data.toString('base64')!==input.base64)throw Error('ocr_invalid_file');
  if(mime==='application/pdf'&& /\/Encrypt\b/.test(data.toString('latin1')))
    throw Error('ocr_encrypted_pdf');
  return {mime,data,sha256:crypto.createHash('sha256').update(data).digest('hex')};
}
function normalizeResponse(result){
  const d=result?.document;
  if(!d||typeof d.text!=='string')throw Error('ocr_provider_invalid_response');
  const text=d.text.substring(0,MAX_TEXT),pages=Array.isArray(d.pages)?d.pages:[];
  if(!text.trim())throw Error('ocr_no_text_found');
  const c=pages.flatMap(p=>Array.isArray(p.blocks)?p.blocks:[])
    .map(b=>b.layout?.confidence).filter(v=>typeof v==='number'&&Number.isFinite(v));
  return {text,pages:pages.length,confidence:c.length?Math.round(c.reduce((a,b)=>a+b,0)/c.length*1000)/1000:null,
    truncated:d.text.length>MAX_TEXT,requiresHumanReview:true};
}
async function requestDocumentAi(file,{project,location,processor,fetcher=fetch,tokenProvider}){
  if(!/^[a-z][a-z0-9-]{4,62}$/.test(project||'')||
    !/^[a-z]+(?:-[a-z]+\d+)?$/.test(location||'')||
    !/^[A-Za-z0-9_-]{3,100}$/.test(processor||''))throw Error('ocr_service_not_configured');
  const token=await tokenProvider();
  if(typeof token!=='string'||token.length<10)throw Error('ocr_credentials_unavailable');
  const url=`https://${location}-documentai.googleapis.com/v1/projects/${project}/locations/${location}/processors/${processor}:process`;
  const response=await fetcher(url,{method:'POST',headers:{'Authorization':`Bearer ${token}`,'Content-Type':'application/json'},
    body:JSON.stringify({rawDocument:{content:file.data.toString('base64'),mimeType:file.mime}})});
  if(!response.ok)throw Error('ocr_provider_rejected_'+response.status);
  return normalizeResponse(await response.json());
}
module.exports={ALLOWED,MAX_FILE,readFile,normalizeResponse,requestDocumentAi};
