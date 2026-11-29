'use strict';
const assert = require('node:assert/strict');
const test = require('node:test');
const {setup} = require('./fixtures/exam_workflow.cjs');
const {feedbackJourney} = require('./fixtures/exam_feedback_journey.cjs');
const {studentFeedback, publishedMarks} = require('../functions/academy_exam_feedback.cjs');

test('official item and outcome breakdown waits for closing and only changes when the recheck is approved',
  async () => { await feedbackJourney(await setup()); });

const exam = {status:'approved', endAt:'2026-11-17T07:00:00Z', passPoints:2, maxPoints:3,
  questions:[{id:'q', points:3, outcomeIds:['o']}]};
const at = exam.endAt;
const old = {status:'approved', officialRevision:3, marks:{q:2},
  official:{revision:3, earned:2, maxPoints:3, percent:66.67, passed:true}};

test('historical clean approvals supply rounded totals and a frozen snapshot for the next appeal', () => {
  assert.deepEqual(publishedMarks(old),{revision:3,marks:{q:2}});
  assert.deepEqual(studentFeedback(exam,old,at).outcomes,[{id:'o',earned:2,possible:3,questions:1}]);
});
test('historical ongoing regrades without a published snapshot hide their unapproved item awards', () => {
  assert.equal(studentFeedback(exam,{...old,status:'marked',officialRevision:5,marks:{q:3}},at),null);
});
test('a mismatched snapshot revision or total fails closed', () => {
  for (const [revision,q] of [[6,2],[3,1]]) {
    assert.throws(() => studentFeedback(exam,{...old,publishedMarks:{revision,marks:{q}}},at), /exam_feedback/);
  }
});
