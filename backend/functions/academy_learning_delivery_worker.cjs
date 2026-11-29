'use strict';
const R=require('./academy_learning_delivery_record.cjs');
const Lease=require('./academy_learning_delivery_lease.cjs');
const A=require('./academy_learning_delivery_authorize.cjs');
const C=require('./academy_learning_delivery_channels.cjs');
const Pref=require('./academy_learning_delivery_preferences.cjs');
async function processOne({db,ref,channel,now=Date.now,lookupUser,messaging,apiKey,from,fetcher}){const job=await Lease.claim({db,ref,channel,at:now()});if(!job)return 'not_claimed';let outcome;try{let user=await lookupUser(job.recipientUid);let reason=await A.authorize({db,ref,job,user,at:now()});if(reason)outcome={status:'skipped',reason};else{const check=async()=>{const latest=await lookupUser(job.recipientUid);if(channel==='email'&&Pref.emailHash(latest)!==Pref.emailHash(user))return 'email_changed';return A.authorize({db,ref,job,user:latest,at:now()});};outcome=channel==='push'?await C.push({db,job,messaging,check}):await C.email({job,user,apiKey,from,check,fetcher});}}catch(e){outcome=e?.code==='auth/user-not-found'?{status:'skipped',reason:'account_missing'}:{status:'retry',reason:'temporary_delivery_failure'};}
const state=await Lease.finalize({db,ref,job,outcome,at:now()});return state==='queued'?'retry':state||'lease_lost';}
async function tick(args){const {db,channel,now=Date.now}=args;if(!R.CHANNELS.includes(channel))throw Error('invalid_learning_delivery_channel');const snap=await db.collectionGroup('academy_learning_delivery_jobs').where('channel','==',channel).where('status','in',R.ACTIVE).where('readyAtMs','<=',now()).orderBy('readyAtMs').limit(20).get(),stats={scanned:snap.size,accepted:0,skipped:0,retry:0,failed:0,not_claimed:0,lease_lost:0,invalid:0};for(let i=0;i<snap.docs.length;i+=4)await Promise.all(snap.docs.slice(i,i+4).map(async d=>{try{stats[await processOne({...args,ref:d.ref})]++;}catch(_){stats.invalid++;}}));return stats;}
module.exports={processOne,tick};
