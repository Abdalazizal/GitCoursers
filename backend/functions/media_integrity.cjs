'use strict';
/** Read-only reconciliation; never mutate or delete production assets. */
const ASSET = /^m_[A-Za-z0-9_-]{22}$/;
const HASH = /^[a-f0-9]{64}$/;
const ALLOWED_MIME = new Set(['image/jpeg','image/png','audio/mpeg','audio/wav','video/mp4','application/pdf']);
function validAsset(item, uid) {
  return item && item.ownerUid === uid &&
    typeof item.sha256 === 'string' && HASH.test(item.sha256) &&
    ALLOWED_MIME.has(item.mimeType) &&
    Number.isSafeInteger(item.size) && item.size > 0 && item.size <= 1073741824;
}

function planMediaReconciliation(uid, records, objects) {
  if (typeof uid !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(uid) ||
      !Array.isArray(records) || !Array.isArray(objects)) {
    throw new TypeError('Invalid user/media inventory');
  }
  if (records.length > 500 || objects.length > 500) throw new RangeError('Inventory exceeds page limit');
  const validPath = id => typeof id === 'string' && ASSET.test(id);
  const warnings = [];
  const byId = new Map();
  for (const item of records) {
    if (!item || !validPath(item.id) || byId.has(item.id)) {
      warnings.push({type:'invalid_metadata_id'});
      continue;
    }
    if (!validAsset(item, uid)) {
      warnings.push({type:'invalid_metadata_fields', id:item.id});
      continue;
    }
    byId.set(item.id, item);
  }
  const seen = new Set();
  for (const obj of objects) {
    if (!obj || !validPath(obj.id) || seen.has(obj.id)) {
      warnings.push({type:'invalid_object_id'});
      continue;
    }
    seen.add(obj.id);
    if (!validAsset(obj, uid)) {
      warnings.push({type:'invalid_object_fields', id:obj.id});
      continue;
    }
    const record = byId.get(obj.id);
    if (!record) {warnings.push({type:'orphan_storage_object', id:obj.id}); continue;}
    if (obj.ownerUid !== uid || record.ownerUid !== uid ||
      obj.sha256 !== record.sha256 || obj.mimeType !== record.mimeType ||
      obj.size !== record.size) {
      warnings.push({type:'integrity_mismatch', id:obj.id});
    }
  }
  for (const id of byId.keys()) {
    if (!seen.has(id)) warnings.push({type:'missing_storage_object', id});
  }
  return {checkedMetadata: records.length, checkedObjects: objects.length,
    warnings, mutations: 0};
}
module.exports = {planMediaReconciliation};
