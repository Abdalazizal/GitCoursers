import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/cloud/conflict_resolution.dart';

void main() {
  test('selects cloud for one conflict and local for another', () {
    final local = {
      'notes': <Map<String, dynamic>>[
        {'id': 'a', 'text': 'local A'},
        {'id': 'b', 'text': 'local B'},
        {'id': 'c', 'text': 'local only'},
      ]
    };
    final cloud = {
      'notes': <Map<String, dynamic>>[
        {'id': 'a', 'text': 'cloud A'},
        {'id': 'b', 'text': 'cloud B'},
        {'id': 'd', 'text': 'cloud only'},
      ]
    };
    final merged =
        ConflictResolution.apply(local, cloud, {'notes::a': 'cloud'});
    final rows = {for (final row in merged['notes']!) row['id']: row['text']};
    expect(rows,
        {'a': 'cloud A', 'b': 'local B', 'c': 'local only', 'd': 'cloud only'});
  });
}
