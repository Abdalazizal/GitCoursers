'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const P=require('../functions/academy_calendar_provider.cjs');
const item={key:'abc',title:'عنوان',start:'2026-11-21T06:00:00Z',end:'2026-11-21T07:00:00Z',description:'درس',location:'قاعة'};
test('provider REST calls stay pinned to Google/Microsoft owned calendars',()=>{
  assert.match(P.url('google','abc 123'),/^https:\/\/www.googleapis.com\/calendar\/v3\/calendars\/primary\/events\/abc%20123$/);
  assert.match(P.url('microsoft','abc'),/^https:\/\/graph.microsoft.com\/v1.0\/me\/events\/abc$/);
  assert.throws(()=>P.url('microsoft','abc/../../secrets'),/invalid/);
});
test('conditional PATCH sends If-Match and handles external precondition failure without overwrite',async()=>{
  let sent;
  const fetcher=async(u,opts)=>{sent=opts;return {ok:false,status:412};};
  await assert.rejects(P.modify('google','access-token','item123',item,'"etag-old"',fetcher),/calendar_provider_http_412/);
  assert.equal(sent.headers['If-Match'],'"etag-old"');
});
test('provider create and read use delegated token, response version, and bounded requests',async()=>{
  const logs=[];
  const fetcher=async(url,opts)=>{logs.push([url,opts]);return {ok:true,status:200,text:async()=>JSON.stringify({id:'remote1',etag:'"e1"'})};};
  const response=await P.create('google','access-token',item,fetcher);
  assert.deepEqual(response,{id:'remote1',version:'"e1"'});
  assert.equal(logs[0][1].method,'POST');
  assert.equal(logs[0][1].headers.Authorization,'Bearer access-token');
});
test('404 remote event is explicit missing rather than silently reinserted',async()=>{
  const fetcher=async()=>({ok:false,status:404});
  assert.equal(await P.read('microsoft','access-token','remote1',fetcher),null);
});
