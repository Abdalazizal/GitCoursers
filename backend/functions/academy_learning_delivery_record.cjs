'use strict';
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const CHANNELS=['push','email'],ACTIVE=['queued','sending'],TERMINAL=['accepted','skipped','failed'];
const HOUR=3600000,TTL=6*HOUR,RETENTION=30*24*HOUR,LEASE=2*60000,MAX_ATTEMPTS=3;
const hash=v=>createHash('sha256').update(JSON.stringify(v)).digest('hex');
function id(inst,notice,channel){return hash([inst,notice,channel]);}
const validMs=v=>Number.isSafeInteger(v)&&v>0;
function check(row,key){if(!row||!L.INST.test(row.institutionId||'')||!L.UID.test(row.recipientUid||'')||!/^ln_[a-f0-9]{48}$/.test(row.noticeId||'')||!CHANNELS.includes(row.channel)||key!==id(row.institutionId,row.noticeId,row.channel)||row.jobId!==key||![...ACTIVE,...TERMINAL].includes(row.status)||!validMs(row.createdAtMs)||row.expiresAtMs!==row.createdAtMs+TTL||!validMs(row.readyAtMs)||!Number.isSafeInteger(row.attempts)||row.attempts<0||row.attempts>MAX_ATTEMPTS||(row.status==='sending'?typeof row.leaseToken!=='string'||!row.leaseToken:row.leaseToken!==null)||(TERMINAL.includes(row.status)?!validMs(row.finishedAtMs)||row.purgeAtMs!==row.finishedAtMs+RETENTION:row.finishedAtMs!==null||row.purgeAtMs!==null))throw Error('learning_delivery_integrity');return row;}
function append(tx,root,notice,at=Date.now()){if(notice.eventType==='calendarReminder')return;if(!validMs(at))throw Error('learning_delivery_clock');for(const channel of CHANNELS){const key=id(root.id,notice.notificationId,channel);const row={jobId:key,institutionId:root.id,recipientUid:notice.recipientUid,noticeId:notice.notificationId,channel,status:'queued',createdAtMs:at,expiresAtMs:at+TTL,readyAtMs:at,attempts:0,leaseToken:null,finishedAtMs:null,purgeAtMs:null,outcome:null};tx.create(root.collection('academy_learning_delivery_jobs').doc(key),row);}}
// Keep jobs institution-local: collection-group worker, owner data never exposed to admin reports.
const jobs=root=>root.collection('academy_learning_delivery_jobs');
function location(ref){const p=ref.path.split('/');if(p.length!==4||p[0]!=='institutions'||p[2]!=='academy_learning_delivery_jobs'||!L.INST.test(p[1])||!/^[a-f0-9]{64}$/.test(p[3]))throw Error('learning_delivery_location');return p[1];}
module.exports={CHANNELS,ACTIVE,TERMINAL,TTL,RETENTION,LEASE,MAX_ATTEMPTS,hash,id,jobs,location,check,append,validMs};
