'use strict';
const {test}=require('node:test'),A=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{initializeApp,deleteApp}=require('firebase-admin/app'),{getFirestore,Timestamp,GeoPoint}=require('firebase-admin/firestore');
const F=require('../test/helpers/recovery_fixture.cjs'),{fixture}=require('../test/helpers/recovery_cycle_fixture.cjs'),C=require('../scripts/recovery-cycle/config.cjs'),R=require('../scripts/recovery-cycle/run.cjs'),Read=require('../scripts/institution-recovery/read.cjs');
const project='demo-shca-cycle-v6192';
test('isolated Firestore emulator reads source and produces verified external archives without writes to source',async t=>{
 // Refuse every non-loopback emulator address and every production project.
 A.match(process.env.FIRESTORE_EMULATOR_HOST??'',/^(127\.0\.0\.1|localhost):\d+$/);A.equal(process.env.GCLOUD_PROJECT,project);
 const app=initializeApp({projectId:project},'cycle-emulator-v6192');t.after(()=>deleteApp(app));const db=getFirestore(app),types={Timestamp,GeoPoint},root=db.collection('institutions').doc(F.inst);
 await root.set({name:'local emulator test'});for(const row of F.F.structure())await root.collection('academy_catalog').doc(row.recordId).set(row);
 const {raw}=fixture(t),config={...raw,sourceProject:project},options={config,approval:C.preview(config).approval,types,password:F.password,env:{GOOGLE_CLOUD_PROJECT:project},snapshot:()=>Read.snapshot({db,types,sourceProject:project,institutionId:F.inst})};
 const r=await R.run(options);A.equal(r.stage,'complete');A.equal(r.status,'review_required');A.equal(r.archive.records,7);A.deepEqual(fs.readFileSync(path.join(config.primaryDirectory,r.archive.file)),fs.readFileSync(path.join(config.replicaDirectory,r.archive.file)));A.equal((await root.collection('academy_catalog').get()).size,7);A.equal((await root.get()).data().name,'local emulator test');
});
