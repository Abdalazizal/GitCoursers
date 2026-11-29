'use strict';
/** Strict, operator-provisioned HTTPS contract for signed SIS/HR feeds.
 * This is an adapter protocol, not a claim of a connection to any provider. */
const D=require('./academy_department_enterprise_logic.cjs');
const P=require('./academy_external_provenance_logic.cjs');
const {isIP}=require('node:net');
const INTEGRATION=/^[A-Za-z0-9_-]{3,64}$/;
const CURSOR=/^[A-Za-z0-9._~-]{1,512}$/;
const SOURCE=/^[A-Za-z0-9_.-]{3,80}$/;
const KEYS=['integrationId','institutionId','departmentId','sourceId','keyId',
  'kind','authorizationRef','serviceUid','endpoint','enabled'];
const MAX_CONFIGS=20,MAX_EVENTS=25,MAX_BYTES=256*1024;
function exact(value,keys){return !!value&&typeof value==='object'&&
  !Array.isArray(value)&&Object.keys(value).length===keys.length&&
  Object.keys(value).every(k=>keys.includes(k));}
function endpointUrl(value){
  if(typeof value!=='string'||value.length>400)throw new Error('invalid_sync_endpoint');
  let url;
  try{url=new URL(value);}catch(_){throw new Error('invalid_sync_endpoint');}
  const host=url.hostname.toLowerCase();
  if(url.protocol!=='https:'||url.port!==''||url.username||url.password||
    url.search||url.hash||!url.pathname.startsWith('/')||
    !/^[a-z0-9-]+(?:\.[a-z0-9-]+)+$/.test(host)||isIP(host)!==0||
    ['local','internal','localhost','onion'].includes(host.split('.').at(-1))||
    url.toString()!==value)
    throw new Error('invalid_sync_endpoint');
  return url;
}
function validateConfig(config){
  if(!exact(config,KEYS)||!INTEGRATION.test(config.integrationId||'')||
    !SOURCE.test(config.sourceId||'')||!SOURCE.test(config.keyId||'')||
    !['enrollment','staff'].includes(config.kind)||
    !/^SHCA-AUTH-[A-Za-z0-9-]{8,80}$/.test(config.authorizationRef||'')||
    typeof config.enabled!=='boolean')throw new Error('invalid_sync_configuration');
  D.assertInstitution(config.institutionId);D.assertId(config.departmentId);
  D.assertUid(config.serviceUid);endpointUrl(config.endpoint);
  return config;
}
function readConfig(raw){
  if(!raw)return [];
  if(typeof raw!=='string'||raw.length>20000)throw new Error('invalid_sync_configuration');
  let items;
  try{items=JSON.parse(raw);}catch(_){throw new Error('invalid_sync_configuration');}
  if(!Array.isArray(items)||items.length>MAX_CONFIGS)
    throw new Error('invalid_sync_configuration');
  const ids=new Set(),scopes=new Set();
  for(const item of items){
    validateConfig(item);
    const scope=P.keyFor(item.institutionId,item.departmentId,item.kind,
      item.sourceId,item.keyId);
    if(ids.has(item.integrationId)||scopes.has(scope))
      throw new Error('duplicate_sync_configuration');
    ids.add(item.integrationId);scopes.add(scope);
  }
  return items;
}
function readCredentials(raw,config){
  if(typeof raw!=='string'||raw.length>50000)throw new Error('sync_credentials_missing');
  let values;
  try{values=JSON.parse(raw);}catch(_){throw new Error('sync_credentials_missing');}
  if(!values||typeof values!=='object'||Array.isArray(values)||
    Object.keys(values).length>MAX_CONFIGS)throw new Error('sync_credentials_missing');
  const token=values[config.integrationId];
  if(typeof token!=='string'||token.length<20||token.length>2048||
    !/^[\x21-\x7e]+$/.test(token))throw new Error('sync_credentials_missing');
  return token;
}
function assertServiceUser(user,config){
  if(!user||user.uid!==config.serviceUid||user.disabled||!user.emailVerified||
    user.customClaims?.institutionId!==config.institutionId||
    user.customClaims?.role!=='admin')throw new Error('sync_service_principal_invalid');
  return {uid:user.uid,token:{email_verified:true,
    institutionId:config.institutionId,role:'admin'}};
}
function assertTrust(config,manifest){
  validateConfig(config);
  const policy=P.trustFor(manifest,config.institutionId,config.sourceId,
    config.keyId,config.kind,config.departmentId);
  if(policy.authorizationRef!==config.authorizationRef)
    throw new Error('sync_source_authorization_mismatch');
  return policy;
}
function feedUrl(config,cursor){
  if(cursor!==null&&cursor!==undefined&&!CURSOR.test(cursor))
    throw new Error('invalid_sync_cursor');
  const url=endpointUrl(config.endpoint);
  if(cursor)url.searchParams.set('cursor',cursor);
  return url.toString();
}
async function fetchPage({config,cursor,token,fetchImpl=globalThis.fetch}){
  if(typeof fetchImpl!=='function'||typeof token!=='string'||
    token.length<20||token.length>2048||!/^[\x21-\x7e]+$/.test(token))
    throw new Error('sync_credentials_missing');
  let response;
  try{
    response=await fetchImpl(feedUrl(config,cursor),{method:'GET',redirect:'manual',
      headers:{Authorization:`Bearer ${token}`,Accept:'application/json',
        'Cache-Control':'no-store'},signal:AbortSignal.timeout(12000)});
  }catch(_){throw new Error('sync_transport_failed');}
  if(response.status!==200)throw new Error('sync_remote_status');
  if(!/^application\/json(?:\s*;|$)/i.test(response.headers.get('content-type')||''))
    throw new Error('sync_response_type_invalid');
  const reader=response.body?.getReader();
  if(!reader)throw new Error('sync_response_empty');
  const chunks=[];let length=0;
  try{
    while(true){
      const {done,value}=await reader.read();
      if(done)break;
      length+=value.byteLength;
      if(length>MAX_BYTES){await reader.cancel();throw new Error('sync_response_too_large');}
      chunks.push(value);
    }
  }catch(error){
    if(error?.message==='sync_response_too_large')throw error;
    throw new Error('sync_transport_failed');
  }
  let page;
  try{page=JSON.parse(Buffer.concat(chunks).toString('utf8'));}
  catch(_){throw new Error('sync_response_invalid');}
  return page;
}
function validatePage(page,config,cursor,manifest,now){
  if(!exact(page,['schemaVersion','events','nextCursor'])||
    page.schemaVersion!==1||!Array.isArray(page.events)||
    page.events.length>MAX_EVENTS||!CURSOR.test(page.nextCursor||'')||
    (page.events.length>0&&page.nextCursor===cursor))
    throw new Error('invalid_sync_page');
  const ids=new Set();
  for(const envelope of page.events){
    const verified=P.verifyEnvelope(envelope,manifest,now);
    const s=verified.statement;
    if(s.institutionId!==config.institutionId||s.departmentId!==config.departmentId||
      s.sourceId!==config.sourceId||s.keyId!==config.keyId||
      s.kind!==config.kind||verified.authorizationRef!==config.authorizationRef)
      throw new Error('sync_feed_scope_mismatch');
    const eventId=P.keyFor(s.sourceId,s.eventId);
    if(ids.has(eventId))throw new Error('duplicate_sync_event');
    ids.add(eventId);
  }
  return page;
}
function publicStatus(config,state){
  return {integrationId:config.integrationId,sourceId:config.sourceId,
    kind:config.kind,keyId:config.keyId,enabled:config.enabled,
    status:state?.status||'never_run',lastRunAt:state?.lastRunAt||null,
    lastApplied:state?.lastApplied||0,lastReplayed:state?.lastReplayed||0,
    lastErrorCode:state?.lastErrorCode||null,
    receiptRevision:state?.receiptRevision||0,
    cursorConfigured:typeof state?.cursor==='string',
    leaseActive:!!(state?.leaseOwner&&state.leaseUntilMs>Date.now())};
}
module.exports={MAX_BYTES,MAX_EVENTS,validateConfig,readConfig,readCredentials,
  assertServiceUser,assertTrust,endpointUrl,feedUrl,fetchPage,validatePage,publicStatus};
