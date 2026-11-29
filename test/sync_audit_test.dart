import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/cloud/sync_audit.dart';
import 'package:smart_horizons_academy/core/cloud/sync_merge.dart';

void main() {
  test('counts local, remote, identical and conflicting records', () {
    final local = {
      'notes': [
        {'id': 'a', 'title': 'same'},
        {'id': 'b', 'title': 'local'},
        {
          'id': 'c',
          'title': 'old',
          'meta': {
            'x': [1, 2]
          }
        },
      ]
    };
    final remote = {
      'notes': [
        {'id': 'a', 'title': 'same'},
        {'id': 'd', 'title': 'remote'},
        {
          'id': 'c',
          'title': 'new',
          'meta': {
            'x': [1, 2]
          }
        },
      ]
    };
    final audit = SyncAudit.inspect(local, remote)['notes']!;
    expect(audit.localOnly, 1);
    expect(audit.remoteOnly, 1);
    expect(audit.identical, 1);
    expect(audit.conflicts, ['c']);
    expect(
        SyncMerge.mergeAll(local, remote)['notes']!
            .firstWhere((x) => x['id'] == 'c')['title'],
        'old');
    expect(
        SyncMerge.mergeAll(local, remote, cloudWins: true)['notes']!
            .firstWhere((x) => x['id'] == 'c')['title'],
        'new');
  });

  test('rejects duplicate record IDs instead of silently overwriting', () {
    expect(
        () => SyncAudit.inspect({
              'notes': [
                {'id': 'a', 'title': 'one'},
                {'id': 'a', 'title': 'two'},
              ]
            }, {}),
        throwsFormatException);
  });
}
