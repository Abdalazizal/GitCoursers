'use strict';const {test}=require('node:test'),A=require('node:assert/strict'),F=require('./helpers/rehearsal_fixture.cjs');
test('interruption before commit leaves target unchanged',async()=>{const a=F.args();a.db.failNextAt(1);await A.rejects(F.run(a),/interrupted/);A.equal(a.db.map.size,0);A.equal((await F.run(a)).createdRecords,7);});
test('verification interruption after commit is safe to retry without duplication',async()=>{const a=F.args();a.db.failNextAt(2);await A.rejects(F.run(a),/interrupted/);A.equal(a.db.map.size,8);A.equal((await F.run(a)).createdRecords,0);});
