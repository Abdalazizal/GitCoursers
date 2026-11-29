'use strict';const {test}=require('node:test'),A=require('node:assert/strict'),C=require('../scripts/recovery-cycle/coverage.cjs');
const entry=(name,fingerprint,status='verified')=>({name,fingerprint,status});
test('coverage distinguishes historical filename gap from content gap',()=>{const a={entries:[entry('a','fp1'),entry('b','fp1'),entry('c','fp2')]},b={entries:[entry('a','fp1'),entry('d','fp3')]};const r=C.compare(a,b);A.deepEqual(r,{primaryOnlyFiles:2,replicaOnlyFiles:1,primaryOnlyFingerprints:1,replicaOnlyFingerprints:1,matchingFiles:1});A.equal(C.requiresReview(r),true);});
test('coverage never counts unverified entries as valid matches',()=>{const a={entries:[entry('a','fp1')]},b={entries:[entry('a','fp1','unverified')]};A.equal(C.compare(a,b).matchingFiles,0);A.equal(C.compare(a,b).primaryOnlyFiles,1);});
test('matching verified files pass coverage review',()=>{const a={entries:[entry('a','fp1'),entry('b','fp1')]};A.equal(C.requiresReview(C.compare(a,a)),false);});
