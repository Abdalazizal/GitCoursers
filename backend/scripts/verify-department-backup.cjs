#!/usr/bin/env node
'use strict';
/** Offline integrity check. This tool NEVER restores or modifies Firestore. */
const {readFileSync}=require('node:fs');
const B=require('../functions/academy_department_backup_logic.cjs');
const path=process.argv[2];
if(!path||process.argv.length!==3){
  process.stderr.write('Usage: node scripts/verify-department-backup.cjs /secure/path/backup.json\n');
  process.exitCode=2;
}else{
  try{
    const envelope=JSON.parse(readFileSync(path,'utf8'));
    const verified=B.verifySnapshot(envelope);
    process.stdout.write(JSON.stringify({status:'digest_verified_not_origin_signed',
      institutionId:verified.payload.institutionId,
      departmentId:verified.payload.departmentId,asOf:verified.payload.asOf,
      sha256:verified.sha256,counts:verified.counts},null,2)+'\n');
  }catch(_){
    process.stderr.write('Backup failed scope or SHA-256 verification. No restore attempted.\n');
    process.exitCode=1;
  }
}
