'use strict';
const C=require('../../functions/institution_readiness/contract.cjs'),M=require('../institution-recovery/manifest.cjs'),F=require('./files.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
const FORMAT='shca-academic-media-bundle-v1';
const sha=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
function entry(e,n){if(!C.exact(e,['name','bytes','sha256'])||e.name!==n||!Number.isSafeInteger(e.bytes)||e.bytes<1||e.bytes>F.limit(n)||!sha(e.sha256))throw Error('recovery_bundle_invalid_entry');}
function validate(r,inst,source){
 if(!C.exact(r,['format','institutionId','sourceProject','fingerprint','records','assets','academic','media'])||r.format!==FORMAT||r.institutionId!==C.institution(inst)||r.sourceProject!==M.project(source)||!sha(r.fingerprint)||!Number.isSafeInteger(r.records)||r.records<0||r.records>6000||!Number.isSafeInteger(r.assets)||r.assets<0||r.assets>1200||!Array.isArray(r.media)||r.media.length!==r.assets+2)throw Error('recovery_bundle_invalid_receipt');
 entry(r.academic,'academic.shcaenc');const expected=['manifest.enc','salt.bin',...Array.from({length:r.assets},(_,i)=>`asset_${String(i+1).padStart(4,'0')}.enc`)].sort();
 let bytes=r.academic.bytes;
 for(let i=0;i<expected.length;i++){entry(r.media[i],expected[i]);bytes+=r.media[i].bytes;}
 if(bytes>180*1024*1024||r.media.find(e=>e.name==='salt.bin').bytes!==16)throw Error('recovery_bundle_size');
 return {scope:'academic_media_bundle_verified_v1',institutionId:inst,sourceProject:source,fingerprint:r.fingerprint,records:r.records,assets:r.assets,files:1+r.media.length,bytes,bundleDigest:digest(r),remoteWrites:0};
}
module.exports={FORMAT,validate};
