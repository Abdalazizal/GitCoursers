'use strict';
const {test} = require('node:test');
const {setup} = require('./fixtures/exam_workflow.cjs');
const {examAuthoringJourney} = require('./fixtures/exam_authoring_journey.cjs');

test('a bank question stays frozen through a scheduling conflict, independent approval, student submission and official publication',
  async () => { await examAuthoringJourney(await setup()); });
