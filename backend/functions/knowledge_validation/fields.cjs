'use strict';
const text=(v,max,min=0)=>typeof v==='string'&&v.length<=max&&v.trim().length>=min;
const version=v=>Number.isSafeInteger(v)&&v>=1;
const obj=v=>!!v&&typeof v==='object'&&!Array.isArray(v);
const date=v=>typeof v==='string'&&v.length<=40&&/^\d{4}-\d{2}-\d{2}T/.test(v)&&Number.isFinite(Date.parse(v));
const normalized=v=>v.toLowerCase().replace(/[\u064b-\u065f\u0670\u0640]/g,'').replace(/[أإآٱ]/g,'ا').replace(/ى/g,'ي').replace(/ة/g,'ه').replace(/\s+/g,' ').trim();
function tags(v){return Array.isArray(v)&&v.length<=20&&v.every(t=>typeof t==='string'&&t.length>=1&&t.length<=48)&&new Set(v.map(normalized)).size===v.length;}
function folder(v){if(!text(v,400))return false;const p=v.split('/').map(s=>s.trim()).filter(Boolean);return p.length>=1&&p.length<=4&&p.every(s=>s.length<=40)&&p.join('/').length<=80;}
function optional(row,key,check){return !Object.hasOwn(row,key)||check(row[key]);}
module.exports={text,version,obj,date,tags,folder,optional};
