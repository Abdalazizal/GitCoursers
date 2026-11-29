'use strict';
// حذف القالب ومراجعاته ذريًا؛ لا نحذف الأصل إذا تجاوز الأرشيف الحد الآمن.
async function deleteTemplate(db, ref, uid) {
  return db.runTransaction(async tx => {
    const snap = await tx.get(ref);
    if (!snap.exists || snap.data().owner !== uid) throw Error('denied');
    const versions = await tx.get(ref.collection('versions').limit(401));
    if (versions.size > 400) throw Error('limit');
    for (const version of versions.docs) tx.delete(version.ref);
    tx.delete(ref);
    return {ok:true};
  });
}
module.exports={deleteTemplate};
