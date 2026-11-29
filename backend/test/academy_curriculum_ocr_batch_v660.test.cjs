'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const O=require('../functions/academy_curriculum_ocr_batch_logic.cjs');
const config={project:'academy-project-123',location:'eu',processor:'process123',bucket:'academy-project.appspot.com'};
test('batch OCR accepts a private cloud Storage PDF, writes only output into private prefix',async()=>{
  let requested;
  const result=await O.batchRequest({...config,
    inputPath:'academy_curriculum_sync/inst01/user01/assets/AAAAAAAAAAAAAAAAAA',
    outputPrefix:'academy_curriculum_ocr_output/inst01/user01/ocrb_aaaaaaaaaaaaaaaaaaa/',
    token:'token-example-valid',fetcher:async(url,init)=>{
      requested={url,payload:JSON.parse(init.body)};
      return {ok:true,json:async()=>({name:'projects/academy-project-123/locations/eu/operations/123456'})};
    }});
  assert.match(requested.url,/processors\/process123:batchProcess/);
  assert.equal(requested.payload.inputDocuments.gcsDocuments.documents[0].mimeType,'application/pdf');
  assert.match(requested.payload.documentOutputConfig.gcsOutputConfig.gcsUri,/academy_curriculum_ocr_output/);
  assert.match(result,/operations\/123456$/);
});
test('batch OCR status does not accept operation URLs from another project or region',async()=>{
  await assert.rejects(O.batchStatus({...config,operationName:'projects/foreign/locations/us/operations/123',
    token:'valid-token-example',fetcher:async()=>({ok:true,json:async()=>({done:true})})}),
    /ocr_provider_invalid_operation/);
  const pending=await O.batchStatus({...config,
    operationName:'projects/academy-project-123/locations/eu/operations/123456',
    token:'valid-token-example',fetcher:async()=>({ok:true,json:async()=>({done:false})})});
  assert.equal(pending.done,false);
});
test('batch OCR merges text but keeps human review requirement',()=>{
  const merged=O.mergeOutput([
    {document:{text:'الوحدة الأولى',pages:[{}]}},
    {document:{text:'الدرس الثاني',pages:[{}]}}
  ]);
  assert.match(merged.text,/الوحدة الأولى/);assert.equal(merged.pages,2);
  assert.equal(merged.requiresHumanReview,true);
});
test('batch OCR rejects invalid config and missing provider operation',async()=>{
  assert.throws(()=>O.configuration({...config,location:'https://x'}),/ocr_service_not_configured/);
  await assert.rejects(O.batchRequest({...config,token:'token-example-valid',inputPath:'x',
    outputPrefix:'y'}),/ocr_invalid_gcs_uri/);
});
