import 'knowledge_studio.dart';

/// Client-side validation of the server's keep-both preview and returned payload.
/// The cloud copy of a conflicting identity remains unchanged, and the local
/// version is represented by the listed deterministic copy. Never apply a
/// preview that omits a local or remote record.
class KnowledgeDocumentResolution {
  const KnowledgeDocumentResolution(
      this.revision, this.payload, this.token, this.copies, this.documents);
  final int revision;
  final String payload, token;
  final Map<String, String> copies;
  final List<Map<String, dynamic>> documents;
  static bool _equal(dynamic a, dynamic b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys.every((k) => b.containsKey(k) && _equal(a[k], b[k]));
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_equal(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  factory KnowledgeDocumentResolution.parse(Map<String, dynamic> data,
      {required int expected,
      required List<Map<String, dynamic>> local,
      required List<Map<String, dynamic>> remote}) {
    final token = data['token'],
        payload = data['payload'],
        summary = data['summary'];
    if (data['revision'] != expected ||
        token is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(token) ||
        payload is! String ||
        summary is! Map ||
        summary['copies'] is! List) {
      throw const FormatException('معاينة غير صالحة');
    }
    final docs = KnowledgeStudio.readJson(payload),
        byId = {for (final d in docs) d['id'] as String: d};
    final localIds = {for (final d in local) d['id'] as String: d},
        remoteIds = {for (final d in remote) d['id'] as String: d};
    final copies = <String, String>{};
    for (final item in summary['copies'] as List) {
      if (item is! Map) throw const FormatException('نسخة تعارض غير صالحة');
      final original = item['originalId'], copy = item['copyId'];
      if (original is! String ||
          copy is! String ||
          !RegExp(r'^conflict_[a-f0-9]{64}$').hasMatch(copy) ||
          copies.containsKey(original) ||
          copies.containsValue(copy) ||
          !localIds.containsKey(original) ||
          !remoteIds.containsKey(original) ||
          _equal(localIds[original], remoteIds[original])) {
        throw const FormatException('معرف نسخة غير صالح');
      }
      copies[original] = copy;
    }
    for (final d in remote) {
      if (!_equal(byId[d['id']], d)) {
        throw const FormatException('المعاينة تغير مستندًا سحابيًا');
      }
    }
    for (final d in local) {
      final id = d['id'] as String, copy = copies[id];
      if (copy == null) {
        if (!_equal(byId[id], d)) {
          throw const FormatException('المعاينة تفقد مستندًا محليًا');
        }
      } else if (!_equal(byId[copy], {...d, 'id': copy})) {
        throw const FormatException('نسخة محلية غير مطابقة');
      }
    }
    if (byId.keys.toSet().difference({
          ...localIds.keys,
          ...remoteIds.keys,
          ...copies.values
        }).isNotEmpty ||
        summary['count'] != docs.length) {
      throw const FormatException('المعاينة تحتوي سجلات غير متوقعة');
    }
    return KnowledgeDocumentResolution(expected, payload, token, copies, docs);
  }
  bool matchesCommit(Map<String, dynamic> result) =>
      result['payload'] == payload &&
      (result['revision'] == revision || result['revision'] == revision + 1);
}
