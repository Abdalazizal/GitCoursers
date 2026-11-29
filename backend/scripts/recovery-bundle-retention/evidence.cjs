'use strict';
const fs=require('node:fs'),IO=require('../institution-media-backup/io.cjs'),C=require('../recovery-bundle-audit/catalog.cjs'),R=require('../recovery-bundle-cycle/receipt.cjs');
function reports({directory,inst,source}){
 const root=IO.root(directory),rows=new Map();let invalid=0,scanned=0;const dir=fs.opendirSync(root);
 try{for(let item;(item=dir.readSync())!==null;){if(++scanned>1000)throw Error('recovery_bundle_retention_report_limit');const match=/^bundle-cycle-(.+)\.json$/.exec(item.name);if(!match)continue;try{if(!C.UUID.test(match[1])||!item.isFile()||item.isSymbolicLink())throw Error('invalid');const row=R.validate(JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(IO.read(root,item.name,16384))),inst,source);if(row.runId!==match[1]||rows.has(row.runId))throw Error('invalid');rows.set(row.runId,row);}catch{invalid++;}}}finally{dir.closeSync();}
 return {rows,invalid};
}
function reconcile(audit,receipts){const rows=[];let unmatched=0;for(const entry of audit.rows){const report=receipts.get(entry.runId),p=entry.primary,r=entry.replica;
 if(entry.status!=='matched'||!report||report.status!=='verified'||[p,r].some(side=>side.status!=='verified'||['fingerprint','bundleDigest','records','assets','bytes'].some(k=>side[k]!==report[k]))){unmatched++;continue;}
 rows.push({runId:entry.runId,fingerprint:report.fingerprint,bundleDigest:report.bundleDigest,finishedAt:report.finishedAt,bytes:report.bytes});}
 return {rows,unmatched};}
module.exports={reports,reconcile};
