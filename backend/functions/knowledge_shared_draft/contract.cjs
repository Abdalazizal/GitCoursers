'use strict';
const {createHash}=require('node:crypto');
const L=require('../knowledge_collaboration_logic.cjs');
const R=require('../knowledge_share_revision.cjs');
const hash=value=>createHash('sha256').update(JSON.stringify(value)).digest('hex');
function key(uid){return hash(['share-private-draft-v1',uid]);}
function version(v){if(!Number.isSafeInteger(v)||v<0||v>=Number.MAX_SAFE_INTEGER-1)throw Error('invalid');return v;}
function content(row){if(typeof row.title!=='string'||row.title.length>180||typeof row.markdown!=='string'||Buffer.byteLength(row.markdown)>300000)throw Error('invalid');return {title:row.title,markdown:row.markdown};}
function parse(data,action){L.identifier(data.id);if(action==='read')return {};
 const expectedVersion=version(data.expectedVersion);if(action==='delete')return {expectedVersion};
 return {expectedVersion,baseRevision:R.revision(data.baseRevision),...content(data)};
}
function stored(row,uid){if(row===undefined)return {version:0,deleted:true};
 if(!row||row.uid!==uid||row.schema!==1||typeof row.deleted!=='boolean'||version(row.version)<1)throw Error('invalid');
 if(!row.deleted){R.revision(row.baseRevision);content(row);if(!Number.isSafeInteger(row.updatedAtMs)||row.updatedAtMs<0)throw Error('invalid');if(Object.hasOwn(row,'baseSnapshot')){const b=row.baseSnapshot;if(!b||typeof b!=='object'||Array.isArray(b)||Object.keys(b).length!==3||b.revision!==row.baseRevision||typeof b.title!=='string'||!b.title.trim())throw Error('invalid');content(b);}}return row;
}
function state(row){return {version:row.version,draft:row.deleted?null:{baseRevision:row.baseRevision,title:row.title,markdown:row.markdown,updatedAtMs:row.updatedAtMs}};}
function collection(db,uid){return db.collection('knowledge_private_share_drafts').doc(key(uid)).collection('private_drafts');}
module.exports={collection,key,version,content,parse,stored,state};
