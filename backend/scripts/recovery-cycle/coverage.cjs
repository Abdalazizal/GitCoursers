'use strict';
// Compare independently authenticated inventory entries. Matching names and
// content fingerprints are not proof of equal ciphertext for historical files.
function compare(primary,replica){
 const verified=r=>r.entries.filter(e=>e.status==='verified');
 const a=verified(primary),b=verified(replica),an=new Set(a.map(e=>e.name)),bn=new Set(b.map(e=>e.name)),af=new Set(a.map(e=>e.fingerprint)),bf=new Set(b.map(e=>e.fingerprint));
 const diff=(set,other)=>[...set].filter(v=>!other.has(v)).length;
 return {primaryOnlyFiles:diff(an,bn),replicaOnlyFiles:diff(bn,an),primaryOnlyFingerprints:diff(af,bf),replicaOnlyFingerprints:diff(bf,af),matchingFiles:a.filter(e=>bn.has(e.name)).length};
}
function requiresReview(c){return c.primaryOnlyFiles>0||c.replicaOnlyFiles>0;}
module.exports={compare,requiresReview};
