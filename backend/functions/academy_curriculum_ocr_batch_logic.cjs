'use strict';
const crypto=require('node:crypto');
const {normalizeResponse}=require('./academy_curriculum_ocr_logic.cjs');
function configuration({project,location,processor,bucket}){
  if(!/^[a-z][a-z0-9-]{4,62}$/.test(project||'')||
     !/^[a-z]+(?:-[a-z]+\d+)?$/.test(location||'')||
     !/^[A-Za-z0-9_-]{3,100}$/.test(processor||'')||
     !/^[a-zA-Z0-9._-]{3,222}$/.test(bucket||''))throw Error('ocr_service_not_configured');
  return `https://${location}-documentai.googleapis.com/v1/projects/${project}/locations/${location}`;
}
function requestBody(gcsInput,gcsOutput){
  if(typeof gcsInput!=='string'||!gcsInput.startsWith('gs://')||
     typeof gcsOutput!=='string'||!gcsOutput.startsWith('gs://'))throw Error('ocr_invalid_gcs_uri');
  return {inputDocuments:{gcsDocuments:{documents:[{gcsUri:gcsInput,mimeType:'application/pdf'}]}},
    documentOutputConfig:{gcsOutputConfig:{gcsUri:gcsOutput}}};
}
async function batchRequest({project,location,processor,bucket,inputPath,outputPrefix,token,fetcher=fetch}){
  const base=configuration({project,location,processor,bucket});
  if(!/^academy_curriculum_sync\/[A-Za-z0-9_-]{3,80}\/[A-Za-z0-9_-]{1,120}\/assets\/[A-Za-z0-9_-]{12,80}$/.test(inputPath||'')||
     !/^academy_curriculum_ocr_output\/[A-Za-z0-9_-]{3,80}\/[A-Za-z0-9_-]{1,120}\/ocrb_[A-Za-z0-9_-]{19}\/$/.test(outputPrefix||''))
    throw Error('ocr_invalid_gcs_uri');
  if(typeof token!=='string'||token.length<10)throw Error('ocr_credentials_unavailable');
  const response=await fetcher(`${base}/processors/${processor}:batchProcess`,{
    method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json'},
    body:JSON.stringify(requestBody(`gs://${bucket}/${inputPath}`,`gs://${bucket}/${outputPrefix}`))});
  if(!response.ok)throw Error('ocr_provider_rejected_'+response.status);
  const json=await response.json();
  if(typeof json.name!=='string'||!json.name.startsWith(`projects/${project}/locations/${location}/operations/`)||
      json.name.length>320)throw Error('ocr_provider_invalid_operation');
  return json.name;
}
async function batchStatus({project,location,processor,bucket,operationName,token,fetcher=fetch}){
  const base=configuration({project,location,processor,bucket});
  if(typeof operationName!=='string'||
     !operationName.startsWith(`projects/${project}/locations/${location}/operations/`)||
     !/^[A-Za-z0-9_/-]{20,320}$/.test(operationName))throw Error('ocr_provider_invalid_operation');
  const response=await fetcher(`${base}/${operationName.split('/').slice(4).join('/')}`,{
    headers:{Authorization:`Bearer ${token}`}});
  if(!response.ok)throw Error('ocr_provider_rejected_'+response.status);
  const data=await response.json();
  if(!data.done)return {done:false};
  if(data.error)return {done:true,error:String(data.error.message||'failed').slice(0,250)};
  return {done:true,success:true};
}
function mergeOutput(pages){
  if(!Array.isArray(pages)||pages.length<1||pages.length>100)throw Error('ocr_batch_invalid_output');
  let text='',number=0;
  for(const page of pages){
    const doc=page.document||page;
    const parsed=normalizeResponse({document:doc});
    number+=parsed.pages;
    if(text.length<400000)text+='\n'+parsed.text;
  }
  const truncated=text.length>400000;
  return {text:text.substring(0,400000),pages:number,truncated,
    requiresHumanReview:true,confidence:null};
}
function newJobId(){return `ocrb_${crypto.randomBytes(14).toString('base64url')}`;}
module.exports={configuration,requestBody,batchRequest,batchStatus,mergeOutput,newJobId};
