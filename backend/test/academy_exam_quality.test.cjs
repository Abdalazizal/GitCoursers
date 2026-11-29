'use strict';
const {test}=require('node:test');const a=require('node:assert/strict');const {examQuality:q}=require('../functions/academy_exam_quality.cjs');
test('overlapping outcomes never double count points',()=>{const r=q({outcomeIds:['a','b','c'],questions:[{points:6,outcomeIds:['a','b']},{points:4,outcomeIds:['x']}]});a.equal(r.linkedPoints,6);a.equal(r.pointAlignmentPercent,60);a.equal(r.outcomeCoveragePercent,66.67);a.equal(r.questionAlignmentPercent,50);a.deepEqual(r.issues,[{code:'question_with_undeclared_outcome',questionIndex:1},{code:'uncovered_outcome',outcomeId:'c'}]);});
test('empty denominators are unknown rather than perfect',()=>{const r=q({});a.equal(r.outcomeCoveragePercent,null);a.equal(r.pointAlignmentPercent,null);});
test('invalid points and unlinked questions are flagged',()=>{const r=q({questions:[{points:-2,outcomeIds:[]}]});a.equal(r.totalPoints,0);a.equal(r.issues.length,2);});

test('issue summary counts affected questions once',()=>{const r=q({outcomeIds:['a'],questions:[{points:0,outcomeIds:[]},{points:2,outcomeIds:['x']}]});a.equal(r.issueCount,4);a.equal(r.affectedQuestionCount,2);a.equal(r.issueCounts.uncovered_outcome,1);});
test('clean exam has empty summary',()=>{const r=q({outcomeIds:['a'],questions:[{points:1,outcomeIds:['a']}]});a.deepEqual(r.issueCounts,{});a.equal(r.issueCount,0);a.equal(r.affectedQuestionCount,0);});
