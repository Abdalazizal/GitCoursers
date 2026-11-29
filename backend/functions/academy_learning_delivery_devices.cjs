'use strict';
const L=require('./academy_training_assignments_logic.cjs');
const Device=require('./academy_calendar_device_binding.cjs');
const Policy=require('./academy_learning_delivery_policy.cjs');
const Pref=require('./academy_learning_delivery_preferences.cjs');
async function run({db,auth,user,input}){const inst=L.identifier(input?.institutionId,L.INST);L.assertTrustedIdentity(user,auth,inst);const action=input.action;const expected={register:['institutionId','action','deviceId','token','consent','platform'],unregister:['institutionId','action','deviceId'],list:['institutionId','action'],remove:['institutionId','action','recordId']}[action];if(!expected||!Policy.exact(input,expected))throw Error('invalid_learning_delivery_device');const args={db,auth,input};if(action==='register')return Device.register({...args,registrationAllowed:async(tx,root,actor)=>{const p=await Policy.read(tx,root),pref=await Pref.read(tx,root,actor.uid);return Policy.allowed(p,actor.token.role,'push')&&pref.pushSinceMs>0;}});if(action==='unregister')return Device.unregister(args);if(action==='remove')return Device.removeRecord(args);return Device.list(args);}
module.exports={run};
