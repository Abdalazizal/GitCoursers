class RecoveryInventoryBudget {
  const RecoveryInventoryBudget(this.attempted, this.chargedBytes, this.skipped,
      this.maxAttempts, this.maxBytes);
  final int attempted, chargedBytes, skipped, maxAttempts, maxBytes;
  factory RecoveryInventoryBudget.parse(Object? raw) {
    if (raw is! Map || raw.length != 5) {
      throw const FormatException('invalid inventory budget');
    }
    int n(String key, int max) {
      final v = raw[key];
      if (v is! int || v < 0 || v > max) {
        throw const FormatException('invalid inventory budget');
      }
      return v;
    }

    final maxAttempts = n('maxAttempts', 128),
        maxBytes = n('maxBytes', 1073741824),
        attempted = n('attempted', maxAttempts),
        bytes = n('chargedBytes', maxBytes),
        skipped = n('skipped', 500);
    if (maxAttempts < 1 ||
        maxBytes < 1 ||
        (attempted == 0) != (bytes == 0) ||
        bytes < attempted) {
      throw const FormatException('invalid inventory budget');
    }
    return RecoveryInventoryBudget(
        attempted, bytes, skipped, maxAttempts, maxBytes);
  }
}
