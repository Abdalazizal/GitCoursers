'use strict';
const {digest}=require('../institution_readiness/digest.cjs');
function classify(source,target){
  if(!target)return 'create_candidate';
  if(digest(source)===digest(target))return 'unchanged_metadata';
  if(source.revision<target.revision)return 'target_newer';
  if(source.revision===target.revision)return 'same_revision_conflict';
  return 'review_update';
}
module.exports={classify};
