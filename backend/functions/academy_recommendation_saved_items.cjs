'use strict';
const {exact,integer}=require('./academy_enterprise_report_query.cjs');
const D=require('./academy_discovery_contract.cjs');
const LIMIT=200,STATES=['open','later','done','ignored'];
const key=x=>`${x.courseId}/${x.cohortId}/${x.lessonId}`;
const safeTitle=v=>typeof v==='string'&&v.trim().length>0&&v.length<=240&&!/[\x00-\x1f\x7f]/.test(v);
function validate(x){if(!exact(x,['courseId','cohortId','lessonId','courseTitle','title','sequence','remaining','returned','state','observedAtMs'])||!safeTitle(x.title)||!safeTitle(x.courseTitle)||!integer(x.sequence)||x.sequence<1||!integer(x.remaining)||!integer(x.returned)||x.remaining+x.returned<1||x.remaining+x.returned>65||!STATES.includes(x.state)||!integer(x.observedAtMs))throw Error('invalid_recommendation_saved_item');for(const k of ['courseId','cohortId','lessonId'])D.id(x[k]);return x;}
function title(v){if(typeof v!=='string')throw Error('invalid_recommendation_saved_title');return v.replace(/[\x00-\x1f\x7f]/g,' ').trim().slice(0,240)||'—';}
function capture(x,at){const item={courseId:x.courseId,cohortId:x.cohortId,lessonId:x.lessonId,courseTitle:title(x.courseTitle),title:title(x.title),sequence:x.sequence,remaining:x.remaining,returned:x.returned,state:'open',observedAtMs:at};return validate(item);}
function rank(a,b){return b.returned-a.returned||b.remaining-a.remaining||key(a).localeCompare(key(b));}
function merge(old,items,at){if(!Array.isArray(items)||items.length>2)throw Error('invalid_recommendation_saved_batch');const map=new Map(old.items.map(x=>[key(x),x]));let omitted=old.omitted;for(const x of items){const r=capture(x,at),k=key(r),before=map.get(k);if(before)map.set(k,{...r,state:before.state});else if(map.size<LIMIT)map.set(k,r);else omitted++;}return {items:[...map.values()].sort(rank),omitted};}
function summary(items){return Object.fromEntries(STATES.map(s=>[s,items.filter(x=>x.state===s).length]));}
module.exports={LIMIT,STATES,key,validate,capture,rank,merge,summary};
