'use strict';
const {createHash}=require('node:crypto');
const modes=['legacy','snow','application'],palettes=['ice','jade','iris'],spacings=['compact','balanced','relaxed'];
function exact(value,keys){return value!==null&&typeof value==='object'&&!Array.isArray(value)&&Object.keys(value).length===keys.length&&keys.every(k=>Object.hasOwn(value,k));}
function profile(p){if(!exact(p,['version','mode','palette','spacing','radius'])||p.version!==1||!modes.includes(p.mode)||!palettes.includes(p.palette)||!spacings.includes(p.spacing)||!(p.radius===null||typeof p.radius==='number'&&Number.isFinite(p.radius)&&p.radius>=8&&p.radius<=30))throw Error('invalid');return {version:1,mode:p.mode,palette:p.palette,spacing:p.spacing,radius:p.radius};}
function revision(n){if(!Number.isSafeInteger(n)||n<0)throw Error('invalid');return n;}
function digest(p){return createHash('sha256').update(JSON.stringify(profile(p))).digest('hex');}
function checked(row){if(!row||revision(row.revision)<1||digest(row.profile)!==row.digest)throw Error('corrupt');return {revision:row.revision,profile:profile(row.profile),digest:row.digest};}
function current(row){return row===undefined?{revision:0,profile:null,digest:null}:checked(row);}
function prepare(row,data){if(!exact(data,['expectedRevision','profile']))throw Error('invalid');const expected=revision(data.expectedRevision),p=profile(data.profile),old=current(row);if(old.revision!==expected)throw Error('conflict');const hash=digest(p);if(hash===old.digest)return {changed:false,row:old};if(expected>=Number.MAX_SAFE_INTEGER)throw Error('conflict');return {changed:true,row:{revision:expected+1,profile:p,digest:hash}};}
function restore(row,previous,data){if(!exact(data,['expectedRevision','historyRevision'])||revision(data.historyRevision)<1)throw Error('invalid');if(!previous)throw Error('missing');const old=checked(previous);if(old.revision!==data.historyRevision||old.revision>=current(row).revision)throw Error('corrupt');return prepare(row,{expectedRevision:data.expectedRevision,profile:old.profile});}
module.exports={profile,revision,digest,checked,current,prepare,restore,exact};
