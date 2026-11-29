import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_theme_backup.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  test('theme snapshot is portable and validated', () {
    final records = [
      {
        'id': 'appearance',
        'title': 'المظهر',
        'seed': 0xFF112233,
        'mode': 'dark',
        'radius': 18.0,
        'fontScale': 1.0
      }
    ];
    expect(HomeThemeBackup.validate(records), isEmpty);
    final encoded = WorkspaceBackupCodec.encode({HomeThemeBackup.key: records});
    final decoded = WorkspaceBackupCodec.decode(encoded, [HomeThemeBackup.key]);
    expect(decoded[HomeThemeBackup.key]!.single['seed'], 0xFF112233);
    expect(
        HomeThemeBackup.validate([
          {...records.single, 'mode': 'bad'}
        ]),
        isNotEmpty);
    expect(
        HomeThemeBackup.validate([
          {...records.single, 'radius': 100}
        ]),
        isNotEmpty);
  });
}
