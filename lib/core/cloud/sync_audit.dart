/// Read-only comparison of local and cloud workspace collections.
/// A conflict is a shared record ID whose fields differ.
class SyncAudit {
  static Map<String, SyncSectionAudit> inspect(
    Map<String, List<Map<String, dynamic>>> local,
    Map<String, List<Map<String, dynamic>>> remote,
  ) {
    final result = <String, SyncSectionAudit>{};
    for (final key in {...local.keys, ...remote.keys}) {
      final a = _index(local[key] ?? [], key);
      final b = _index(remote[key] ?? [], key);
      var localOnly = 0;
      var remoteOnly = 0;
      final conflicts = <String>[];
      var identical = 0;
      for (final id in {...a.keys, ...b.keys}) {
        if (!b.containsKey(id)) {
          localOnly++;
        } else if (!a.containsKey(id)) {
          remoteOnly++;
        } else if (_deepEquals(a[id], b[id])) {
          identical++;
        } else {
          conflicts.add(id);
        }
      }
      result[key] =
          SyncSectionAudit(localOnly, remoteOnly, identical, conflicts);
    }
    return result;
  }

  static Map<String, Map<String, dynamic>> _index(
      List<Map<String, dynamic>> rows, String section) {
    final result = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final id = row['id'];
      if (id is! String || id.trim().isEmpty || result.containsKey(id)) {
        throw FormatException('معرّف مكرر أو غير صالح في القسم $section');
      }
      result[id] = row;
    }
    return result;
  }

  static bool _deepEquals(dynamic a, dynamic b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}

class SyncSectionAudit {
  const SyncSectionAudit(
      this.localOnly, this.remoteOnly, this.identical, this.conflicts);
  final int localOnly;
  final int remoteOnly;
  final int identical;
  final List<String> conflicts;
  int get conflictCount => conflicts.length;
}
