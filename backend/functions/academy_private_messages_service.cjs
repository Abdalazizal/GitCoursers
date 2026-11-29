'use strict';
const {txAll}=require('./tx_all.cjs');
const {createHash}=require('node:crypto');
const {member}=require('./academy_training_assignments_logic.cjs');
const L=require('./academy_private_messages_logic.cjs');

const HIDDEN='أُخفيت هذه الرسالة بعد بلاغ.';
const profile=user=>user?{uid:user.uid,email:user.email||'',emailVerified:!!user.emailVerified,
  disabled:!!user.disabled,institutionId:user.customClaims?.institutionId,role:user.customClaims?.role}:null;

/** All reads and writes for one request. `lookup` resolves the recipient. */
async function runPrivateMessages({db,auth,input,sender,lookup,nowMs=Date.now()}){
  const r=L.request(input);
  const inst=r.institutionId;
  const role=member(auth,inst);
  const root=db.collection('institutions').doc(inst);
  const conversations=root.collection('academy_private_conversations');
  const inbox=uid=>root.collection('academy_private_inbox').doc(uid).collection('threads');
  const reports=root.collection('academy_private_message_reports');
  const participant=(conv,uid)=>{
    if(!conv||conv.institutionId!==inst||!Array.isArray(conv.participants)||!conv.participants.includes(uid))
      throw Error('message_conversation_not_found');
  };

  if(r.action==='send'){
    const recipient=profile(await lookup(r.toUid?{uid:r.toUid}:{email:r.toEmail.trim().toLowerCase()}));
    L.assertPair({inst,sender:profile(sender),recipient});
    const text=L.text(r.text);
    const id=L.conversationId(inst,auth.uid,recipient.uid);
    const convRef=conversations.doc(id),rateRef=root.collection('academy_private_message_rates').doc(auth.uid);
    const mineRef=inbox(auth.uid).doc(id),theirsRef=inbox(recipient.uid).doc(id);
    return db.runTransaction(async tx=>{
      const [conv,rate,mine,theirs]=await txAll([tx.get(convRef),tx.get(rateRef),tx.get(mineRef),tx.get(theirsRef)]);
      if(conv.exists)participant(conv.data(),auth.uid);
      const seq=(conv.exists?conv.data().seq:0)+1;
      if(!Number.isSafeInteger(seq)||seq>1_000_000)throw Error('message_conversation_full');
      tx.set(rateRef,L.nextCount(rate.data(),L.hourKey(nowMs)));
      tx.create(convRef.collection('messages').doc(String(seq).padStart(7,'0')),
        {seq,fromUid:auth.uid,text,createdAtMs:nowMs,hidden:false});
      tx.set(convRef,{institutionId:inst,participants:[auth.uid,recipient.uid].sort(),seq,
        createdAtMs:conv.exists?conv.data().createdAtMs:nowMs,lastAtMs:nowMs});
      tx.set(mineRef,L.inboxRow({conversationId:id,other:recipient.uid,otherLabel:recipient.email,
        text,fromSelf:true,nowMs,previous:mine.data()}));
      tx.set(theirsRef,L.inboxRow({conversationId:id,other:auth.uid,otherLabel:sender.email,
        text,fromSelf:false,nowMs,previous:theirs.data()}));
      return {conversationId:id,seq};
    });
  }
  if(r.action==='inbox'){
    const snap=await inbox(auth.uid).orderBy('lastAtMs','desc').limit(L.PAGE).get();
    return {items:snap.docs.map(d=>d.data())};
  }
  if(r.action==='read'){
    const convRef=conversations.doc(r.conversationId);
    const conv=await convRef.get();
    participant(conv.data(),auth.uid);
    let q=convRef.collection('messages').orderBy('seq','desc');
    if(r.beforeSeq)q=q.where('seq','<',r.beforeSeq);
    const snap=await q.limit(L.PAGE).get();
    const mineRef=inbox(auth.uid).doc(r.conversationId);
    await db.runTransaction(async tx=>{const row=await tx.get(mineRef);if(row.exists&&row.data().unread)tx.update(mineRef,{unread:0});});
    const items=snap.docs.map(d=>d.data()).reverse().map(m=>m.hidden?{...m,text:HIDDEN}:m);
    return {conversationId:r.conversationId,items,hasMore:snap.size===L.PAGE};
  }
  if(r.action==='report'){
    const convRef=conversations.doc(r.conversationId);
    const msgRef=convRef.collection('messages').doc(String(r.seq).padStart(7,'0'));
    const reportId='pmr_'+createHash('sha256').update([r.conversationId,r.seq,auth.uid].join('\u0000')).digest('hex').slice(0,40);
    return db.runTransaction(async tx=>{
      const [conv,msg,prior]=await txAll([tx.get(convRef),tx.get(msgRef),tx.get(reports.doc(reportId))]);
      participant(conv.data(),auth.uid);
      if(!msg.exists)throw Error('message_not_found');
      if(msg.data().fromUid===auth.uid)throw Error('message_own_report');
      if(prior.exists)throw Error('message_already_reported');
      tx.create(reports.doc(reportId),{conversationId:r.conversationId,seq:r.seq,reporterUid:auth.uid,
        fromUid:msg.data().fromUid,text:msg.data().text,reason:L.reason(r.reason),status:'open',
        createdAtMs:nowMs,revision:1});
      return {reported:true,reportId};
    });
  }
  // Report review is for the institution's admins only.
  if(role!=='admin')throw Error('permission_denied');
  if(r.action==='reports'){
    const snap=await reports.where('status','==','open').limit(100).get();
    return {items:snap.docs.map(d=>({reportId:d.id,...d.data()})).sort((a,b)=>a.createdAtMs-b.createdAtMs)};
  }
  // resolveReport
  return db.runTransaction(async tx=>{
    const ref=reports.doc(r.reportId);
    const snap=await tx.get(ref);
    if(!snap.exists)throw Error('message_report_not_found');
    const row=snap.data();
    if(row.status!=='open')throw Error('message_report_closed');
    const msgRef=conversations.doc(row.conversationId).collection('messages').doc(String(row.seq).padStart(7,'0'));
    const msg=await tx.get(msgRef);
    tx.update(ref,{status:r.decision==='confirm'?'confirmed':'dismissed',decidedBy:auth.uid,
      decisionReason:L.reason(r.reason),decidedAtMs:nowMs,revision:row.revision+1});
    if(r.decision==='confirm'&&msg.exists)tx.update(msgRef,{hidden:true,hiddenByReport:r.reportId});
    return {resolved:true,status:r.decision==='confirm'?'confirmed':'dismissed'};
  });
}
module.exports={runPrivateMessages,profile};
