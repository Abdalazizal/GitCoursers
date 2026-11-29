import 'bundle_report_contract.dart';

class BundleMigrationCounts {
  const BundleMigrationCounts(this.add, this.match, this.conflict, this.retain);
  final int add, match, conflict, retain;
  static const keys = {'add', 'match', 'conflict', 'retain'};
  factory BundleMigrationCounts.parse(Object? raw, {required int max}) {
    if (raw is! Map || !BundleReportContract.exact(raw, keys)) {
      throw const FormatException('Invalid migration counts');
    }
    final n = BundleMigrationCounts(
        BundleReportContract.count(raw['add'], 0, max),
        BundleReportContract.count(raw['match'], 0, max),
        BundleReportContract.count(raw['conflict'], 0, max),
        BundleReportContract.count(raw['retain'], 0, max));
    if (n.source > max || n.target > max) {
      throw const FormatException('Migration count limit');
    }
    return n;
  }
  int get source => add + match + conflict;
  int get target => retain + match + conflict;
  List<int> get values => [add, match, conflict, retain];
}
