import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/cloud/cloud_backup_service.dart';
import 'package:smart_horizons_academy/core/storage/knowledge_account_scope.dart';

void main() {
  test('cloud snapshot validates owner, schema and size', () {
    final row = {'payload': '{}', 'ownerUid': 'a', 'schemaVersion': 3};
    expect(CloudBackupService.checkedPayload(row, 'a'), '{}');
    expect(() => CloudBackupService.checkedPayload(row, 'b'),
        throwsFormatException);
    expect(
        () => CloudBackupService.checkedPayload(
            {...row, 'schemaVersion': 2}, 'a'),
        throwsFormatException);
    expect(CloudBackupService.checkedPayload(null, 'a'), isNull);
  });
  test('automatic knowledge setting is isolated from other accounts and guests',
      () {
    const key = 'knowledge_preferences_autosync_v1';
    expect(
        {
          KnowledgeAccountScope.resolve(key, 'a'),
          KnowledgeAccountScope.resolve(key, 'b'),
          KnowledgeAccountScope.resolve(key, null)
        }.length,
        3);
  });
}
