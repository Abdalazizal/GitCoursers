'use strict';
const B=require('./budget.cjs');
const M=require('../institution-recovery/manifest.cjs'),C=require('../../functions/institution_readiness/contract.cjs'),P=require('./contract.cjs'),D=require('./directory.cjs'),V=require('./verify.cjs'),R=require('./retention.cjs');
function inventory({directory,inst,source,types,password,keep,days,clock=()=>Date.now(),limits}){M.project(source);C.institution(inst);P.policy(keep,days);const scan=D.scan(directory);const {entries,budget}=B.verifyAll(scan.items,{inst,types,password,source},V.verify,limits),now=clock();return {scope:'academic_archive_inventory_read_only',institutionId:inst,sourceProject:source,policy:{keep,days},ignoredCount:scan.ignoredCount,budget,...R.retention(entries,{keep,days,now}),coverage:require('./coverage.cjs').coverage(entries,now)};}
module.exports={inventory};
