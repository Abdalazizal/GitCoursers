'use strict';
const C=require('../recovery-bundle-cycle/config.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
function preview(raw){const academic=C.preview(raw),body={scope:'institution_enterprise_cycle_config_v1',config:academic.config,academicApproval:academic.approval,includes:['academic','published_media','policy_history'],deletes:0};return {...body,approval:digest(body)};}
function approved(raw,approval){const p=preview(raw);if(p.approval!==approval)throw Error('recovery_enterprise_stale_approval');return p;}
module.exports={preview,approved,load:C.load};
