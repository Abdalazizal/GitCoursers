'use strict';
const fs=require('node:fs'),path=require('node:path'),P=require('../recovery-replica/paths.cjs');
const UUID=/^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/;
const MAX_ENTRIES=500,MAX_RUNS=20;
function runId(v){if(typeof v!=='string'||!UUID.test(v))throw Error('recovery_bundle_audit_invalid_run');return v;}
function selection(ids){if(!Array.isArray(ids)||ids.length<1||ids.length>MAX_RUNS||new Set(ids).size!==ids.length)throw Error('recovery_bundle_audit_selection');return ids.map(runId).sort();}
function inspectPath(root,id){const dir=path.join(root,`bundle-${runId(id)}`);try{const s=fs.lstatSync(dir);return s.isDirectory()&&!s.isSymbolicLink()?'present':'invalid';}catch(e){if(e.code==='ENOENT')return 'missing';throw e;}}
function scan(root){let scanned=0,ignored=0;const rows=new Map(),d=fs.opendirSync(root);try{for(let e;(e=d.readSync())!==null;){if(++scanned>MAX_ENTRIES)throw Error('recovery_bundle_audit_catalog_limit');const id=e.name.startsWith('bundle-')?e.name.slice(7):'';if(!UUID.test(id)){ignored++;continue;}rows.set(id,e.isDirectory()&&!e.isSymbolicLink()?'present':'invalid');}}finally{d.closeSync();}return {rows,ignored};}
function catalog(primary,replica){const {from,to}=P.roots(primary,replica),a=scan(from),b=scan(to);const ids=[...new Set([...a.rows.keys(),...b.rows.keys()])].sort();return {scope:'academic_media_bundle_catalog_v1',rows:ids.map(id=>({runId:id,primary:a.rows.get(id)??'missing',replica:b.rows.get(id)??'missing'})),ignoredPrimary:a.ignored,ignoredReplica:b.ignored,liveContentsVerified:false};}
module.exports={UUID,runId,selection,inspectPath,catalog,MAX_RUNS};
