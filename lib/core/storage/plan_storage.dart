/// Narrow persistence contract used by multi-record plan writes. LocalStore is
/// the production implementation; tests can supply an in-memory fake without
/// opening Hive.
abstract interface class PlanStorage {
  String? read(String key);
  List<Map<String, dynamic>> readRecords(String key);
  Future<void> writeRecordsBatch(
    Map<String, List<Map<String, dynamic>>> updates, {
    Map<String, String?>? expectedRaw,
  });
}
