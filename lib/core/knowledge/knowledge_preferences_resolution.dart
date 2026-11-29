import 'knowledge_preferences_sync.dart';

/// Verify the proposed keep-both catalog against both original catalogs.
class KnowledgePreferencesResolution {
  const KnowledgePreferencesResolution._(this.snapshot, this.token, this.copies,
      this.unchanged, this.baseRevision);
  final KnowledgePreferencesSnapshot snapshot;
  final String token;
  final Map<String, String> copies;
  final bool unchanged;
  final int baseRevision;

  factory KnowledgePreferencesResolution.parse(
    Object? raw, {
    required KnowledgePreferencesSnapshot remote,
    required List<Map<String, dynamic>> local,
    required String? localView,
    required String viewChoice,
  }) {
    if (raw is! Map ||
        raw['revision'] != remote.revision ||
        raw['token'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(raw['token'] as String) ||
        raw['unchanged'] is! bool ||
        raw['summary'] is! Map ||
        !const ['local', 'remote'].contains(viewChoice)) {
      throw const FormatException('Invalid resolution preview');
    }
    final result = KnowledgePreferencesSnapshot.parse({
      'revision': remote.revision == 0 ? 1 : remote.revision,
      'payload': raw['payload'],
    });
    final expectedView =
        viewChoice == 'local' || remote.revision == 0 ? localView : remote.view;
    if (result.view != expectedView) {
      throw const FormatException('Unexpected view');
    }
    final remoteRows = {for (final t in remote.templates) t['id'] as String: t};
    final resultRows = {for (final t in result.templates) t['id'] as String: t};
    final items = (raw['summary'] as Map)['copies'];
    if (items is! List) throw const FormatException('Invalid copy list');
    final copies = <String, String>{};
    for (final item in items) {
      if (item is! Map ||
          item['originalId'] is! String ||
          item['copyId'] is! String ||
          !RegExp(r'^conflict_[a-f0-9]{64}$')
              .hasMatch(item['copyId'] as String)) {
        throw const FormatException('Invalid copy identity');
      }
      final id = item['originalId'] as String, copy = item['copyId'] as String;
      if (copies.containsKey(id) || copies.containsValue(copy)) {
        throw const FormatException('Duplicate copy identity');
      }
      copies[id] = copy;
    }
    final expectedIds = <String>{...remoteRows.keys};
    final consumedCopies = <String>{};
    void requireRow(String id, Map<String, dynamic> row) {
      final actual = resultRows[id];
      if (actual == null ||
          !KnowledgePreferencesSnapshot.sameTemplate(actual, row)) {
        throw const FormatException('Missing or changed template');
      }
      expectedIds.add(id);
    }

    for (final entry in remoteRows.entries) {
      requireRow(entry.key, entry.value);
    }
    for (final row in local) {
      final id = row['id'] as String;
      final old = remoteRows[id];
      if (old == null || KnowledgePreferencesSnapshot.sameTemplate(old, row)) {
        requireRow(id, row);
      } else {
        final copy = copies[id];
        if (copy == null || copy == id) {
          throw const FormatException('Missing conflict copy');
        }
        requireRow(copy, {...row, 'id': copy});
        consumedCopies.add(id);
      }
    }
    if (consumedCopies.length != copies.length ||
        expectedIds.length != resultRows.length) {
      throw const FormatException('Unexpected template or copy');
    }
    final unchanged = raw['unchanged'] as bool;
    final actuallyUnchanged = remote.revision > 0 &&
        remote.view == result.view &&
        remote.templates.length == result.templates.length &&
        List.generate(
            remote.templates.length,
            (i) => KnowledgePreferencesSnapshot.sameTemplate(
                remote.templates[i], result.templates[i])).every((v) => v);
    if (unchanged != actuallyUnchanged) {
      throw const FormatException('Invalid change status');
    }
    return KnowledgePreferencesResolution._(result, raw['token'] as String,
        Map.unmodifiable(copies), unchanged, remote.revision);
  }

  KnowledgePreferencesSnapshot verifyCommit(Object? raw) {
    final committed = KnowledgePreferencesSnapshot.parse(raw);
    if (committed.revision != baseRevision + (unchanged ? 0 : 1) ||
        committed.view != snapshot.view ||
        committed.templates.length != snapshot.templates.length) {
      throw const FormatException('Commit differs from preview');
    }
    for (var i = 0; i < snapshot.templates.length; i++) {
      if (!KnowledgePreferencesSnapshot.sameTemplate(
          committed.templates[i], snapshot.templates[i])) {
        throw const FormatException('Commit differs from preview');
      }
    }
    return committed;
  }
}
