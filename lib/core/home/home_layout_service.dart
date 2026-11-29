import 'home_hub.dart';
import 'home_layout.dart';
import '../storage/local_store.dart';

/// The boundary can be replaced in unit tests or by a future encrypted store.
/// All writes use compare-and-set; there is no silent last-writer-wins design.
abstract class HomeSettingsPersistence {
  String? readRaw();
  List<Map<String, dynamic>> readRecords();
  Future<void> compareAndSet(List<Map<String, dynamic>> records,
      {required String? expectedRaw});
}

class LocalHomeSettingsPersistence implements HomeSettingsPersistence {
  LocalHomeSettingsPersistence(this.store, {this.expectedAccount});
  final String? expectedAccount;
  final LocalStore store;
  @override
  String? readRaw() => store.read(HomeHub.settingsKey);
  @override
  List<Map<String, dynamic>> readRecords() =>
      store.readRecords(HomeHub.settingsKey);
  @override
  Future<void> compareAndSet(List<Map<String, dynamic>> records,
          {required String? expectedRaw}) =>
      store.writeRecordsBatch({
        HomeHub.settingsKey: records,
      },
          expectedRaw: {
            HomeHub.settingsKey: expectedRaw
          },
          guardAccount: expectedAccount != null,
          expectedAccount: expectedAccount);
}

/// Singleton settings, validated at the boundary, preserving the old Hive key.
/// This does not grant server permissions and never edits any learning data.
class HomeLayoutService {
  HomeLayoutService(LocalStore store, {String? expectedAccount})
      : persistence = LocalHomeSettingsPersistence(store,
            expectedAccount: expectedAccount);
  HomeLayoutService.withStorage(this.persistence);
  final HomeSettingsPersistence persistence;

  Map<String, dynamic> read() {
    final rows = persistence.readRecords();
    if (rows.length > 1 || rows.any((e) => e['id'] != 'home_preferences')) {
      throw const FormatException('Invalid home settings record');
    }
    if (rows.isNotEmpty &&
        rows.single['layoutSchemaVersion'] is int &&
        (rows.single['layoutSchemaVersion'] as int) > 2) {
      throw const FormatException('Home settings are from a newer version');
    }
    return HomeHub.normalizeSettings(rows.isEmpty ? null : rows.single);
  }

  Future<Map<String, dynamic>> save(Map<String, dynamic> preferences,
      {required String? expectedRaw}) async {
    // Revalidate the current shape and protect against unknown future schema.
    read();
    final clean = HomeHub.normalizeSettings(preferences);
    await persistence.compareAndSet([
      {'id': 'home_preferences', 'title': 'إعدادات واجهة الرئيسية', ...clean},
    ], expectedRaw: expectedRaw);
    return clean;
  }

  Future<Map<String, dynamic>> saveViewport(
      String viewport, Map<String, dynamic> profile,
      {required String? expectedRaw}) async {
    if (!HomeLayout.viewportIds.contains(viewport)) {
      throw const FormatException('Unknown viewport');
    }
    final current = read();
    final profiles = HomeLayout.normalizeProfiles(current['layoutProfiles']);
    profiles[viewport] = profile;
    return save({...current, 'layoutProfiles': profiles},
        expectedRaw: expectedRaw);
  }
}
