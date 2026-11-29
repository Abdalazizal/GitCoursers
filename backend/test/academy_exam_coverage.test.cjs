'use strict';
const {test}=require('node:test'); const a=require('node:assert/strict'); const {outcomeCoverage:c}=require('../functions/academy_exam_coverage.cjs');
test('coverage distinguishes missing, undeclared and unlinked outcomes',()=>{const r=c({outcomeIds:['a','b'],questions:[{points:5,outcomeIds:['a','a','x']},{points:3,outcomeIds:[]}]});a.deepEqual(r,{outcomes:[{outcomeId:'a',questionCount:1,points:5},{outcomeId:'b',questionCount:0,points:0},{outcomeId:'x',questionCount:1,points:5}],uncoveredOutcomeIds:['b'],undeclaredOutcomeIds:['x'],unlinkedQuestions:1});});
test('empty exam coverage',()=>a.deepEqual(c({}),{outcomes:[],uncoveredOutcomeIds:[],undeclaredOutcomeIds:[],unlinkedQuestions:0}));
