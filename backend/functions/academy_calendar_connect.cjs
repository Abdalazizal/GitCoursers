'use strict';
const {checkInstitutionSession,requireInstitutionSession}=require('./academy_institution_live_session.cjs');
const crypto=require('node:crypto');
const {onCall,onRequest,HttpsError}=require('firebase-functions/v2/https');
const {onSchedule}=require('firebase-functions/v2/scheduler');
const {defineSecret,defineString}=require('firebase-functions/params');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth}=require('firebase-admin/auth');
const {assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
const {logger}=require('firebase-functions');
const CAL=require('./academy_calendar_sync_logic.cjs');
const OA=require('./academy_calendar_oauth.cjs');
const Sync=require('./academy_calendar_sync_transaction.cjs');
const names=['SHCA_CALENDAR_CIPHER_KEY','SHCA_GOOGLE_CLIENT_ID','SHCA_GOOGLE_CLIENT_SECRET',
  'SHCA_MS_CLIENT_ID','SHCA_MS_CLIENT_SECRET'];
const secrets=Object.fromEntries(names.map(x=>[x,defineSecret(x)]));
const redirect=defineString('SHCA_CALENDAR_CALLBACK_URL',{default:''});
function env(){return Object.fromEntries([...names.map(n=>[n,secrets[n].value()]),
  ['SHCA_CALENDAR_CALLBACK_URL',redirect.value()]]);}
function cleanError(e){const message=String(e?.message||'calendar_failed');
  // Never return provider token details, response payloads, authorization codes.
  return /^[a-z][a-z0-9_]{2,90}$/.test(message)?message:'calendar_operation_failed';}
async function authenticated(request){const auth=request.auth,input=request.data||{};
  if(!auth?.uid)throw Error('permission_denied');
  const inst=CAL.id(input.institutionId);
  const user=await getAuth().getUser(auth.uid);
  checkInstitutionSession(auth,user);
  assertTrustedIdentity(user,auth,inst);
  Sync.authorize(auth,inst);
  return {auth,inst,input};}
function connectUrl(params){return `https://example.invalid/?${params}`;}
exports.academyCalendarConnect=onCall({region:'us-central1',enforceAppCheck:true,
  secrets:Object.values(secrets),timeoutSeconds:30,maxInstances:10},async(request)=>{
  try{
    const {auth,inst,input}=await authenticated(request);
    const ctx=Sync.refs(getFirestore(),inst);
    if(input.action==='status'){
      const service=CAL.provider(input.provider),id=Sync.encryptedId(inst,auth.uid,service);
      const account=await ctx.accounts.doc(id).get();
      return {connected:account.exists&&account.data()?.status==='connected',provider:service};
    }
    if(input.action==='disconnect'){
      const service=CAL.provider(input.provider),id=Sync.encryptedId(inst,auth.uid,service);
      const ref=ctx.accounts.doc(id),snap=await ref.get();
      let googleRevoked=false;
      if(snap.exists&&snap.data().status==='connected'){
        Sync.validateAccount(snap.data(),inst,auth.uid,service);
        if(service==='google'){
          const tokens=OA.decrypt(snap.data().cipher,env());
          googleRevoked=await OA.revokeGoogle(tokens.refreshToken||tokens.accessToken);
        }
        await ref.update({status:'disconnected',cipher:null,disconnectedAt:new Date()});
      }
      return {disconnected:true,provider:service,providerRevocationConfirmed:googleRevoked,
        note:service==='microsoft'?'remove_consent_in_microsoft_account_permissions':
          (googleRevoked?'google_token_revoked':'google_provider_revoke_not_confirmed')};
    }
    if(input.action!=='start')throw Error('calendar_connection_action_invalid');
    const service=CAL.provider(input.provider),config=OA.configuration(service,env());
    const nonce=crypto.randomBytes(32).toString('base64url');
    const verifier=crypto.randomBytes(48).toString('base64url');
    const stateId=CAL.digest(nonce);
    await getFirestore().collection('academy_calendar_oauth_pending').doc(stateId).create({
      institutionId:inst,ownerUid:auth.uid,service,
      actor:{uid:auth.uid,token:{email_verified:true,auth_time:auth.token.auth_time,role:auth.token.role,institutionId:inst,...(auth.token.platformRoot===undefined?{}:{platformRoot:auth.token.platformRoot})}},
      verifierCipher:OA.encrypt({verifier},env()),createdAt:new Date(),
      expiresAt:new Date(Date.now()+10*60000)});
    return {url:OA.authLink(service,config,nonce,verifier),
      expiresInSeconds:600,provider:service};
  }catch(e){throw new HttpsError('failed-precondition',cleanError(e));}
});
exports.academyCalendarOAuthCallback=onRequest({region:'us-central1',timeoutSeconds:30,
  maxInstances:10,secrets:Object.values(secrets)},async(req,res)=>{
  res.set('Content-Type','text/html; charset=utf-8');
  res.set('Cache-Control','no-store');
  res.set('X-Content-Type-Options','nosniff');
  res.set('Content-Security-Policy',"default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'");
  const html=(message)=>`<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8">`+
    `<title>ربط التقويم الأكاديمي</title><style>body{background:#0b1528;color:#e5c17b;`+
    `font:18px sans-serif;text-align:center;padding:60px}</style><h2>${message}</h2>`+
    `<p>يمكنك إغلاق هذه الصفحة والعودة إلى الأكاديمية.</p></html>`;
  if(req.method!=='GET'){res.status(405).send(html('طريقة الطلب غير مسموحة'));return;}
  const state=req.query.state,code=req.query.code;
  if(typeof state!=='string'||state.length>256||typeof code!=='string'||code.length>2048){
    res.status(400).send(html('رابط التفويض غير مكتمل'));return;}
  const db=getFirestore(),ref=db.collection('academy_calendar_oauth_pending').doc(CAL.digest(state));
  try{
    const pending=await db.runTransaction(async(tx)=>{
      const s=await tx.get(ref),data=s.exists?s.data():null;
      if(!data||data.consumed===true||data.expiresAt.toMillis()<=Date.now())
        throw Error('calendar_oauth_state_invalid');
      tx.update(ref,{consumed:true,consumedAt:new Date()});return data;
    });
    if(pending.actor?.uid!==pending.ownerUid||pending.actor?.token?.institutionId!==pending.institutionId)throw Error('permission_denied');
    await requireInstitutionSession(pending.actor);Sync.authorize(pending.actor,pending.institutionId);
    const {verifier}=OA.decrypt(pending.verifierCipher,env());
    const credentials=await OA.exchangeCode(pending.service,code,verifier,env());
    if(typeof credentials.refresh_token!=='string'||!credentials.refresh_token)
      throw Error('calendar_offline_access_required');
    const ctx=Sync.refs(db,pending.institutionId);
    const accountId=Sync.encryptedId(pending.institutionId,pending.ownerUid,pending.service);
    const tokens={accessToken:credentials.access_token,refreshToken:credentials.refresh_token,
      expiresAt:Date.now()+Math.min(Number(credentials.expires_in)||300,36000)*1000};
    await requireInstitutionSession(pending.actor);
    await ctx.accounts.doc(accountId).set({institutionId:pending.institutionId,
      ownerUid:pending.ownerUid,provider:pending.service,status:'connected',
      cipher:OA.encrypt(tokens,env()),connectedAt:new Date(),tokenUpdatedAt:new Date()});
    await ref.delete();
    res.status(200).send(html('تم ربط التقويم، ويمكنك العودة إلى التطبيق'));
  }catch{
    res.status(400).send(html('لم يكتمل الربط. أعد التفويض من داخل التطبيق'));
  }
});
exports.academyCalendarReconcile=onCall({region:'us-central1',enforceAppCheck:true,
  timeoutSeconds:180,maxInstances:5,secrets:Object.values(secrets)},async request=>{
  try{
    const {auth,inst,input}=await authenticated(request),db=getFirestore();
    const args={db,input:{...input,institutionId:inst},auth,env:env()};
    switch(input.action){
      case 'sync':return await Sync.sync(args);
      case 'inbox':return await Sync.reviews(args);
      case 'proposeRemote':return await Sync.proposeRemote(args);
      case 'keepLocal':return await Sync.keepLocal(args);
      case 'dismiss':return await Sync.acknowledge(args);
      default:throw Error('calendar_sync_action_invalid');
    }
  }catch(e){throw new HttpsError('failed-precondition',cleanError(e));}
});

/** Scheduled reconciliation of only events already mapped to academic schedules.
 * No user-wide calendar scan. The job revalidates current Auth custom claims
 * and course staff grants before syncing, and caps provider API calls. */
exports.academyCalendarBackgroundReconcile=onSchedule({schedule:'every 15 minutes',
  region:'us-central1',timeZone:'Etc/UTC',maxInstances:1,
  timeoutSeconds:540,secrets:Object.values(secrets)},async()=>{
  const db=getFirestore(),authApi=getAuth();
  const accounts=await db.collectionGroup('academy_calendar_connections')
    .where('status','==','connected').limit(31).get();
  if(accounts.size>30)throw Error('calendar_background_connection_page_limit');
  for(const doc of accounts.docs){
    const a=doc.data();
    try{
      const user=await authApi.getUser(a.ownerUid),claims=user.customClaims||{};
      if(user.disabled||!user.emailVerified||claims.institutionId!==a.institutionId||
        !['teacher','admin'].includes(claims.role))continue;
      const auth={uid:a.ownerUid,token:{...claims,email_verified:user.emailVerified}};
      const links=await Sync.refs(db,a.institutionId).links
        .where('connectionId','==',doc.id).limit(141).get();
      if(links.size>140)throw Error('calendar_background_link_limit');
      const weeks=new Set(links.docs.map(x=>`${x.data().courseId}|${x.data().weekId}`));
      if(weeks.size>24)throw Error('calendar_background_week_limit');
      for(const pair of weeks){const [courseId,weekId]=pair.split('|');
        await Sync.sync({db,auth,input:{institutionId:a.institutionId,
          provider:a.provider,courseId,weekId},env:env()});
      }
    }catch(error){
      // Never log credentials, owner UID, provider responses or event bodies.
      logger.warn('Calendar background reconciliation pending retry',{
        provider:a.provider,errorCode:cleanError(error)});
    }
  }
});
