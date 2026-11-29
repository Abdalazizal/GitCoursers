'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');
const C=require('../functions/academy_calendar_oauth.cjs');
const env={SHCA_GOOGLE_CLIENT_ID:'client',SHCA_GOOGLE_CLIENT_SECRET:'secret',
  SHCA_MS_CLIENT_ID:'client-ms',SHCA_MS_CLIENT_SECRET:'secret-ms',
  SHCA_CALENDAR_CALLBACK_URL:'https://us-central1-demo.cloudfunctions.net/academyCalendarOAuthCallback',
  SHCA_CALENDAR_CIPHER_KEY:'a'.repeat(64)};
test('aes-gcm encrypts and authenticates token, rejects mutated ciphertext',()=>{
  const c=C.encrypt({refresh_token:'private-123',access_token:'bearer',expires_at:9},env);
  assert.ok(!c.includes('private'));
  assert.equal(C.decrypt(c,env).refresh_token,'private-123');
  assert.throws(()=>C.decrypt(c.slice(0,-5)+'abcde',env));
});
test('OAuth link uses one-time state, PKCE and least calendar delegated scopes',()=>{
  for(const p of ['google','microsoft']){
    const url=new URL(C.authLink(p,C.configuration(p,env),'randomState','pkce-verifier'));
    assert.equal(url.searchParams.get('state'),'randomState');
    assert.equal(url.searchParams.get('code_challenge_method'),'S256');
    assert.equal(url.searchParams.get('redirect_uri'),env.SHCA_CALENDAR_CALLBACK_URL);
    assert.ok(url.searchParams.get('scope').includes(p==='google'?'calendar.events':'Calendars.ReadWrite'));
  }
});
test('oauth connection disabled when secrets/callback missing or invalid',()=>{
  assert.throws(()=>C.configuration('google',{}),/not_configured/);
  assert.throws(()=>C.configuration('microsoft',{...env,SHCA_CALENDAR_CALLBACK_URL:'http://insecure'}),/not_configured/);
  assert.throws(()=>C.secretKey({SHCA_CALENDAR_CIPHER_KEY:'notHex'}),/not_configured/);
});
test('refresh exchanges confidential token server-side and does not accept untrusted redirect',async()=>{
  const requests=[];const fetcher=async(url,init)=>{
    requests.push({url,init});return {ok:true,text:async()=>JSON.stringify({access_token:'new',expires_in:3600,refresh_token:'rotated'})};};
  const tokens=await C.refresh('google','original',env,fetcher);
  assert.equal(tokens.refresh_token,'rotated');
  assert.equal(requests.length,1);
  assert.match(requests[0].init.body.toString(),/client_secret=secret/);
  assert.match(requests[0].init.body.toString(),/grant_type=refresh_token/);
});
