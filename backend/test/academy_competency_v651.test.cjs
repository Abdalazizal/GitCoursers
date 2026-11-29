'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const {Readable}=require('node:stream');
const net=require('node:net');
const fs=require('node:fs'),path=require('node:path');
const G=require('../functions/academy_competencies_logic.cjs');
const C=require('../functions/academy_competency_criterion_links.cjs');
const AV=require('../functions/academy_competency_malware.cjs');
const Recon=require('../functions/academy_competency_reconcile.cjs');
const Policy=require('../functions/academy_competency_retention_policy.cjs');
const E=require('../functions/academy_competency_evidence_logic.cjs');
const sample={rubric:[{id:'criterion_a',title:'التحليل',weight:60},
  {id:'criterion_b',title:'التطبيق',weight:40}]};
const rows=[{criterionId:'criterion_a',assignmentIds:['homework_1'],questionIds:['q1']},
  {criterionId:'criterion_b',assignmentIds:[],questionIds:['q2']}];
test('criterion alignment rejects duplicate, missing and cross-criterion identifiers',()=>{
  assert.deepEqual(C.payload(sample,rows),rows);
  assert.throws(()=>C.payload(sample,[rows[0]]),/invalid_criterion_links/);
  assert.throws(()=>C.payload(sample,[rows[0],rows[0]]),/invalid_criterion_links/);
  assert.throws(()=>C.payload(sample,[{...rows[0],questionIds:['q1','q1']},rows[1]]),
    /invalid_criterion_links/);
  assert.throws(()=>C.payload(sample,[{...rows[0],questionIds:['../etc']},rows[1]]),
    /invalid_identifier/);
  assert.throws(()=>C.payload(sample,[{...rows[0],teacherApproved:true},rows[1]]),
    /invalid_criterion_links/);
});
test('criterion gap percentages use only approved rubric rows, never training or official scores',()=>{
  const assessments=Array.from({length:6},(_,i)=>({status:i===5?'submitted':'approved',
    criteria:[{criterionId:'criterion_a',score:i%2?50:90},
      {criterionId:'criterion_b',score:i%2?80:60}]}));
  const result=C.gaps(assessments,sample.rubric,70);
  assert.equal(result[0].assessed,5);
  assert.equal(result[0].belowThreshold,2);
  assert.equal(result[0].gapRatePercent,40);
  assert.equal(result[1].belowThreshold,3);
  assert.equal(result[1].gapRatePercent,60);
  assert.equal(result[0].weight,60);
  assert.equal(C.gaps(assessments.slice(0,4),sample.rubric,70)[0].assessed,null);
  assert.throws(()=>C.gaps(assessments,sample.rubric,101),/threshold/);
});
test('AV accepts only explicit clean or infected clamd protocol; no fail-open',()=>{
  assert.deepEqual(AV.parseResult('stream: OK\0'),{status:'clean'});
  assert.deepEqual(AV.parseResult('stream: Eicar-Test-Signature FOUND\0'),
    {status:'infected',signature:'Eicar-Test-Signature'});
  for(const response of ['ERROR\0','stream: SCAN FAILED\0','stream: Maybe OK\0'])
    assert.throws(()=>AV.parseResult(response),/untrusted_response/);
  assert.equal(AV.PATH.test('../academy_competency_evidence/foo'),false);
  assert.equal(AV.PATH.test('academy_competency_evidence/academy_inst/ev_0123456789ABCDEFGHIJKL'),true);
});
test('ClamAV real socket INSTREAM protocol streams chunks without sending unbounded files',async()=>{
  let total=0,ended=false;
  const server=net.createServer(socket=>{
    let buffer=Buffer.alloc(0),header=false;
    socket.on('data',data=>{
      buffer=Buffer.concat([buffer,data]);
      if(!header){const end=buffer.indexOf(0);
        if(end===-1)return;
        assert.equal(buffer.subarray(0,end).toString(),'zINSTREAM');
        buffer=buffer.subarray(end+1);header=true;
      }
      while(buffer.length>=4){const n=buffer.readUInt32BE();
        if(buffer.length<4+n)return;
        buffer=buffer.subarray(4+n);total+=n;
        if(n===0){ended=true;socket.write('stream: OK\0');return;}
      }
    });
  });
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  try{
    const file={createReadStream:()=>Readable.from([Buffer.from('ABC'),Buffer.from('DEF')])};
    const scan=await AV.scanClamd(file,{host:'127.0.0.1',port:server.address().port,
      timeoutMs:4000});
    assert.equal(scan.status,'clean');assert.equal(scan.bytes,6);
    assert.equal(total,6);assert.equal(ended,true);
  }finally{server.close();}
});
test('scanner configuration absence fails closed and scanner cannot mark unknown clean',async()=>{
  await assert.rejects(AV.scanClamd({createReadStream:()=>Readable.from([])},
    {host:'',port:3310}),/not_configured/);
  const noMatch=await AV.processObject({db:null,storage:null,
    object:{name:'arbitrary.jpg'}});
  assert.deepEqual(noMatch,{skipped:true});
});
test('retention policy requires an independently reviewed year and detailed reason',()=>{
  const n=new Date('2026-11-22T00:00:00Z');
  assert.equal(Policy.reviewedLongEnough({status:'approved',
    reviewedAtUtc:'2025-11-20T00:00:00Z'},n),true);
  assert.equal(Policy.reviewedLongEnough({status:'approved',
    reviewedAtUtc:'2026-11-21T00:00:00Z'},n),false);
  assert.equal(Policy.reviewedLongEnough({status:'submitted',
    reviewedAtUtc:'2020-01-01T00:00:00Z'},n),false);
  assert.equal(Policy.reviewedLongEnough({status:'approved'},n),false);
  assert.throws(()=>Policy.reason('short'),/justification_required/);
  assert.equal(Policy.requestId('ev_0123456789ABCDEFGHIJKL').startsWith('ret_ev_'),true);
});
test('reconciliation avoids immediate orphan deletion and uses stable audit keys',()=>{
  const now=new Date('2026-11-22T00:00:00Z');
  assert.equal(Recon.orphanAge('2026-11-21T00:00:01Z',now),false);
  assert.equal(Recon.orphanAge('2026-11-20T00:00:00Z',now),true);
  assert.equal(Recon.orphanAge('invalid',now),false);
  assert.equal(Recon.key('path',1),Recon.key('path','1'));
  assert.notEqual(Recon.key('path',1),Recon.key('path',2));
});
test('V6.51 security: permission, source provenance, quotas and private status guards exist',()=>{
  const source=p=>fs.readFileSync(path.join(__dirname,'../..',p),'utf8');
  const entry=source('backend/functions/academy_competencies.cjs');
  assert.match(entry,/officialFormativeCompare/);
  assert.match(entry,/startsWith\('criterion'\)/);
  assert.match(source('backend/functions/academy_competency_official_compare.cjs'),
    /verifyPublishedGrade/);
  assert.match(source('backend/functions/academy_competency_malware_trigger.cjs'),/onObjectFinalized/);
  assert.match(source('backend/functions/academy_competency_evidence_transaction.cjs'),/assertClean/);
  assert.match(source('backend/functions/academy_competency_retention_policy.cjs'),
    /retention_independent_review_required/);
  assert.match(source('backend/functions/academy_competency_reconcile.cjs'),/sweepRecords/);
  assert.match(source('lib/features/academy/academy_criterion_insights_screen.dart'),
    /criterionGaps/);
  const rules=source('firestore.rules');
  for(const coll of ['academy_competency_malware_scans',
    'academy_competency_retention_requests','academy_competency_criterion_links'])
    assert.match(rules,new RegExp('match /institutions/\\{institutionId\\}/'+coll));
  assert.match(source('storage.rules'),/allow get, list, update, delete: if false/);
});
test('analytical processing remains bounded with large synthetic input',()=>{
  const dataset=Array.from({length:10000},(_,i)=>({status:i%11===0?'submitted':'approved',
    criteria:[{criterionId:'criterion_a',score:i%101},
      {criterionId:'criterion_b',score:(100-i%101)}]}));
  const result=C.gaps(dataset,sample.rubric,70);
  assert.equal(result.length,2);
  assert.ok(result[0].assessed>8000);
  assert.equal(result[0].assessed+dataset.filter(x=>x.status!=='approved').length,10000);
  assert.equal(Recon.MAX_OBJECTS,25);
  assert.equal(E.MAX_BYTES,6*1024*1024);
});
