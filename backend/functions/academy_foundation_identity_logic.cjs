'use strict';
const {assertSignedIn}=require('./academy_foundation_security_logic.cjs');
function recentAuth(auth,now=Date.now()){
 const uid=assertSignedIn(auth), t=auth.token?.auth_time;
 if(!Number.isInteger(t)||t*1000>now+30000||now-t*1000>300000)throw Error('foundation_recent_auth_required');
 if(auth.token.email_verified!==true)throw Error('foundation_verified_email_required');
 return uid;
}
function deviceInput(data,mode){
 if(!data||typeof data!=='object'||Array.isArray(data))throw Error('invalid_device');
 const keys=mode==='register'?['id','label','platform']:['id'];
 if(Object.keys(data).length!==keys.length||Object.keys(data).some(k=>!keys.includes(k))||typeof data.id!=='string'||!/^[a-f0-9]{32}$/.test(data.id))throw Error('invalid_device');
 if(mode==='register'&&(typeof data.label!=='string'||!data.label.trim()||data.label.length>80||/[\x00-\x1f\x7f]/.test(data.label)||!['android','ios','web','windows','linux','macos','other'].includes(data.platform)))throw Error('invalid_device_metadata');
 return mode==='register'?{id:data.id,label:data.label.trim(),platform:data.platform}:{id:data.id};
}
function updateDevices(items,input,mode,now){
 const list=Array.isArray(items)?items:[];
 if(mode==='remove')return list.filter(x=>x.id!==input.id);
 const old=list.find(x=>x.id===input.id);
 if(!old&&list.length>=20)throw Error('foundation_device_limit');
 return [...list.filter(x=>x.id!==input.id),{...input,registeredAt:old?.registeredAt??now,lastSeenAt:now}];
}
module.exports={recentAuth,deviceInput,updateDevices};
