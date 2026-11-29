import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/cloud/sync_merge.dart';

void main() {
  test('local records win on conflicting IDs by default', () {
    final result = SyncMerge.combine([
      {'id': '1', 'title': 'محلي'}
    ], [
      {'id': '1', 'title': 'سحابي'},
      {'id': '2', 'title': 'جديد'}
    ]);
    expect(result.length, 2);
    expect(result.firstWhere((e) => e['id'] == '1')['title'], 'محلي');
  });
  test('cloud precedence is opt-in', () {
    final result = SyncMerge.combine([
      {'id': '1', 'title': 'محلي'}
    ], [
      {'id': '1', 'title': 'سحابي'}
    ], cloudWins: true);
    expect(result.single['title'], 'سحابي');
  });
  test('merging does not drop local-only collections', () {
    final result = SyncMerge.mergeAll({
      'notes': [
        {'id': 'n', 'title': 'ملاحظة'}
      ]
    }, {});
    expect(result['notes']!.length, 1);
  });
}
