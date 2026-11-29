import 'dart:math';

/// Metadata for a current or retained historical receipt.
class KnowledgeShareEditReceipt {
  const KnowledgeShareEditReceipt(this.sequence, this.operationId,
      this.resultRevision, this.currentRevision);
  final int sequence, currentRevision;
  final String? operationId;
  final int? resultRevision;
  bool get matchesCurrent => resultRevision == currentRevision;
  factory KnowledgeShareEditReceipt.parse(Object? raw) {
    if (raw is! Map ||
        raw['sequence'] is! int ||
        raw['sequence'] < 0 ||
        raw['sequence'] > 9007199254740990 ||
        raw['currentRevision'] is! int ||
        raw['currentRevision'] < 1) {
      throw const FormatException('Invalid receipt');
    }
    final n = raw['sequence'] as int,
        id = raw['operationId'],
        r = raw['resultRevision'],
        current = raw['currentRevision'] as int;
    if (n == 0
        ? (id != null || r != null)
        : (id is! String ||
            !RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ||
            r is! int ||
            r < 1 ||
            r > current)) {
      throw const FormatException('Invalid receipt content');
    }
    return KnowledgeShareEditReceipt(n, id as String?, r as int?, current);
  }
  static String newOperationId() {
    final random = Random.secure();
    return List.generate(
            16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
  }
}
