'use strict';
const {test}=require('node:test'),a=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),S=require('../scripts/workspace-archive-schedule.cjs');
test('scheduled runs preserve source and previous copies, dedupe same day, verify actual disk',()=>{
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'shca-schedule-'));try{
  const source=path.join(dir,'input.json'),destination=path.join(dir,'external');fs.mkdirSync(destination);const initial='{"schemaVersion":3,"collections":{"notes":[{"id":"a"}]}}';fs.writeFileSync(source,initial);
  const args={scope:'u',source,destination,password:'strong-password-123',clock:()=>new Date('2026-11-26T05:00:00Z')};
  const first=S.run(args);a.equal(first.status,'created_verified');a.equal(S.run(args).status,'existing_verified');a.equal(fs.readdirSync(destination).length,1);
  a.throws(()=>S.run({...args,password:'other-password-123'}));a.equal(fs.readFileSync(source,'utf8'),initial);
  a.equal(S.run({...args,clock:()=>new Date('2026-11-27T05:00:00Z')}).status,'created_verified');a.equal(fs.readdirSync(destination).length,2);
  fs.writeFileSync(source,'{"schemaVersion":3,"collections":{"notes":[{"id":"b"}]}}');a.equal(S.run(args).status,'created_verified');a.equal(fs.readdirSync(destination).length,3);
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});
test('malformed input or invalid destination never creates a backup',()=>{const dir=fs.mkdtempSync(path.join(os.tmpdir(),'shca-schedule-'));try{const source=path.join(dir,'input.json');fs.writeFileSync(source,'{}');a.throws(()=>S.run({scope:'--guest',source,destination:dir,password:'strong-password-123'}));a.equal(fs.readdirSync(dir).length,1);}finally{fs.rmSync(dir,{recursive:true,force:true});}});
