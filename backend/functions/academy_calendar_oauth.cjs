'use strict';
const crypto=require('node:crypto');
const CAL=require('./academy_calendar_sync_logic.cjs');
const REDIRECT_ENV='SHCA_CALENDAR_CALLBACK_URL';
const PROVIDER_ENV={google:['SHCA_GOOGLE_CLIENT_ID','SHCA_GOOGLE_CLIENT_SECRET'],
  microsoft:['SHCA_MS_CLIENT_ID','SHCA_MS_CLIENT_SECRET']};
function configuration(service,env=process.env){CAL.provider(service);
  const keys=PROVIDER_ENV[service],clientId=env[keys[0]],clientSecret=env[keys[1]],callback=env[REDIRECT_ENV];
  if(!clientId||!clientSecret||!callback||!/^https:\/\/[^/]+\//.test(callback))
    throw Error('calendar_provider_not_configured');
  if(new URL(callback).username||new URL(callback).password||new URL(callback).hash)throw Error('calendar_callback_config_invalid');
  return {clientId,clientSecret,callback};
}
function secretKey(env=process.env){const source=env.SHCA_CALENDAR_CIPHER_KEY;
  if(!source||!/^[a-f0-9]{64}$/i.test(source))throw Error('calendar_cipher_not_configured');
  return Buffer.from(source,'hex');}
function encrypt(plaintext,env=process.env){const iv=crypto.randomBytes(12);
  const cipher=crypto.createCipheriv('aes-256-gcm',secretKey(env),iv);
  const encrypted=Buffer.concat([cipher.update(JSON.stringify(plaintext),'utf8'),cipher.final()]);
  return Buffer.concat([iv,cipher.getAuthTag(),encrypted]).toString('base64url');
}
function decrypt(value,env=process.env){if(typeof value!=='string'||value.length>20000)throw Error('calendar_token_invalid');
  const packed=Buffer.from(value,'base64url');if(packed.length<29)throw Error('calendar_token_invalid');
  const decipher=crypto.createDecipheriv('aes-256-gcm',secretKey(env),packed.subarray(0,12));
  decipher.setAuthTag(packed.subarray(12,28));
  return JSON.parse(Buffer.concat([decipher.update(packed.subarray(28)),decipher.final()]).toString());
}
function oauthUrls(service){CAL.provider(service);
  if(service==='google')return {authorize:'https://accounts.google.com/o/oauth2/v2/auth',
    token:'https://oauth2.googleapis.com/token',revoke:'https://oauth2.googleapis.com/revoke',
    scope:'https://www.googleapis.com/auth/calendar.events'};
  return {authorize:'https://login.microsoftonline.com/common/oauth2/v2.0/authorize',
    token:'https://login.microsoftonline.com/common/oauth2/v2.0/token',
    scope:'offline_access Calendars.ReadWrite User.Read'};
}
function authLink(service,{clientId,callback},state,verifier){const params=new URLSearchParams({
  client_id:clientId,redirect_uri:callback,response_type:'code',scope:oauthUrls(service).scope,
  state,code_challenge:crypto.createHash('sha256').update(verifier).digest('base64url'),
  code_challenge_method:'S256',response_mode:'query'});
  if(service==='google'){params.set('access_type','offline');params.set('prompt','consent');}
  return `${oauthUrls(service).authorize}?${params}`;
}
async function postForm(url,body,fetcher=fetch){const ctl=new AbortController();const time=setTimeout(()=>ctl.abort(),15000);
  try{const response=await fetcher(url,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},
    body:new URLSearchParams(body),signal:ctl.signal,redirect:'error'});
    const text=await response.text();if(text.length>15000)throw Error('calendar_provider_response_too_large');
    if(!response.ok)throw Error('calendar_provider_oauth_failed_'+response.status);
    const row=JSON.parse(text);if(!row.access_token)throw Error('calendar_access_token_missing');
    return row;
  }finally{clearTimeout(time);}
}
function tokenBody(service,config,extra){return {client_id:config.clientId,client_secret:config.clientSecret,...extra};}
async function exchangeCode(service,code,verifier,env=process.env,fetcher=fetch){
  const config=configuration(service,env);
  return postForm(oauthUrls(service).token,tokenBody(service,config,{
    grant_type:'authorization_code',code,code_verifier:verifier,redirect_uri:config.callback}),fetcher);
}
async function refresh(service,refreshToken,env=process.env,fetcher=fetch){
  const config=configuration(service,env);
  return postForm(oauthUrls(service).token,tokenBody(service,config,{
    grant_type:'refresh_token',refresh_token:refreshToken}),fetcher);
}
async function revokeGoogle(token,fetcher=fetch){
  const ctl=new AbortController();const time=setTimeout(()=>ctl.abort(),15000);
  try{const result=await fetcher(oauthUrls('google').revoke,{
    method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},
    body:new URLSearchParams({token}),signal:ctl.signal,redirect:'error'});
    return result.ok;
  }catch{return false;}finally{clearTimeout(time);}
}
module.exports={configuration,secretKey,encrypt,decrypt,oauthUrls,authLink,
  exchangeCode,refresh,revokeGoogle,postForm};
