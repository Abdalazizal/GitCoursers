'use strict';
const {read,writeNew}=require('../workspace-archive-io.cjs'),E=require('./cipher.cjs'),M=require('../../functions/institution_readiness/manifest.cjs'),D=require('../../functions/institution_readiness/compare.cjs');
function load(file,password,inst){return E.open(read(file,E.MAX_FILE),password,inst);}
function exportNew(file,m,password,inst){const raw=E.seal(m,password,inst);writeNew(file,raw);const check=load(file,password,inst);if(M.summarize(check,inst).fingerprint!==M.summarize(m,inst).fingerprint)throw Error('readiness_archive_verify_failed');return M.summarize(check,inst);}
function verify(file,password,inst){return M.summarize(load(file,password,inst),inst);}
function compare(a,b,password,inst){return D.compare(load(a,password,inst),load(b,password,inst),inst);}
function plan(a,b,password,inst){return require('../../functions/institution_migration_plan/plan.cjs').plan(load(a,password,inst),load(b,password,inst),inst);}
module.exports={exportNew,verify,compare,plan};
