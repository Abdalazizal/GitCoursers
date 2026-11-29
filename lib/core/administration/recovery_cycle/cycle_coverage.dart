import 'cycle_inventory.dart';

class CycleCoverage {
  const CycleCoverage(
      this.primaryOnlyFiles,
      this.replicaOnlyFiles,
      this.primaryOnlyFingerprints,
      this.replicaOnlyFingerprints,
      this.matchingFiles);
  final int primaryOnlyFiles,
      replicaOnlyFiles,
      primaryOnlyFingerprints,
      replicaOnlyFingerprints,
      matchingFiles;
  bool get requiresReview => primaryOnlyFiles > 0 || replicaOnlyFiles > 0;
  factory CycleCoverage.parse(
      Object? data, CycleInventory primary, CycleInventory replica) {
    if (data is! Map || data.length != 5) {
      throw const FormatException('invalid coverage');
    }
    int n(String key, int max) {
      final v = data[key];
      if (v is! int || v < 0 || v > max) {
        throw const FormatException('invalid coverage count');
      }
      return v;
    }

    final a = n('primaryOnlyFiles', primary.verified),
        b = n('replicaOnlyFiles', replica.verified),
        af = n('primaryOnlyFingerprints', primary.distinctFingerprints),
        bf = n('replicaOnlyFingerprints', replica.distinctFingerprints),
        m = n('matchingFiles', primary.verified);
    if (a + m != primary.verified ||
        b + m != replica.verified ||
        af > a ||
        bf > b) {
      throw const FormatException('inconsistent coverage');
    }
    return CycleCoverage(a, b, af, bf, m);
  }
}
