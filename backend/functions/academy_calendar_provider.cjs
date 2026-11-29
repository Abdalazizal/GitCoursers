'use strict';
const CAL=require('./academy_calendar_sync_logic.cjs');
class ProviderError extends Error{constructor(status){super(`calendar_provider_http_${status}`);this.status=status;}}
function safeEventId(id){if(typeof id!=='string'||id.length>500||id.includes('/')||id.includes('\\')||id.includes('\0'))throw Error('calendar_external_event_invalid');return encodeURIComponent(id);}
function url(service,externalId){CAL.provider(service);
  return service==='google'
    ? `https://www.googleapis.com/calendar/v3/calendars/primary/events${externalId?'/'+safeEventId(externalId):''}`
    : `https://graph.microsoft.com/v1.0/me/events${externalId?'/'+safeEventId(externalId):''}`;
}
async function request(service,accessToken,verb,externalId,body=null,etag=null,fetcher=fetch){
  CAL.provider(service);
  if(typeof accessToken!=='string'||accessToken.length<6)throw Error('calendar_access_token_invalid');
  const headers={Authorization:`Bearer ${accessToken}`,Accept:'application/json'};
  if(body!==null)headers['Content-Type']='application/json';
  if(etag)headers['If-Match']=etag;
  if(service==='microsoft')headers.Prefer='outlook.body-content-type=\"text\"';
  const ctl=new AbortController();const timer=setTimeout(()=>ctl.abort(),12000);
  try{
    const r=await fetcher(url(service,externalId),{method:verb,headers,
      body:body===null?undefined:JSON.stringify(body),signal:ctl.signal,redirect:'error'});
    if(!r.ok)throw new ProviderError(r.status);
    if(r.status===204)return null;
    const text=await r.text();if(text.length>150000)throw Error('calendar_event_too_large');
    return JSON.parse(text);
  }finally{clearTimeout(timer);}
}
async function create(service,token,item,fetcher=fetch){const body=CAL.expectedEvent(service,item);
  let response;try{response=await request(service,token,'POST',null,body,null,fetcher);}
  catch(e){if(e instanceof ProviderError&&e.status===409){
      // Retry after a write/Firestore crash: only accept the same managed event.
      const event=await read(service,token,service==='google'?body.id:body.transactionId,fetcher);
      if(!event|| (service==='google'&&event.extendedProperties?.private?.shcaKey!==item.key))throw e;
      response=event;
    }else throw e;}
  const id=response?.id,version=response?.etag||response?.['@odata.etag']||response?.changeKey;
  if(typeof id!=='string'||!version)throw Error('calendar_provider_event_receipt_missing');
  return {id,version};}
async function read(service,token,externalId,fetcher=fetch){
  try{return await request(service,token,'GET',externalId,null,null,fetcher);}
  catch(e){if(e instanceof ProviderError&&e.status===404)return null;throw e;}
}
async function modify(service,token,externalId,item,etag,fetcher=fetch){
  if(!etag)throw Error('calendar_precondition_required');
  const response=await request(service,token,'PATCH',externalId,CAL.expectedEvent(service,item),etag,fetcher);
  const version=response?.etag||response?.['@odata.etag']||response?.changeKey;
  if(!version)throw Error('calendar_provider_update_receipt_missing');
  return {id:externalId,version};
}
module.exports={ProviderError,url,request,read,create,modify};
