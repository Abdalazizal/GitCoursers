class CycleInventory {
  const CycleInventory(
      {required this.verified,
      required this.unverified,
      required this.distinctFingerprints,
      required this.reviewCandidates,
      required this.hold,
      required this.verifiedDays,
      required this.newestNamedDay});
  final int verified,
      unverified,
      distinctFingerprints,
      reviewCandidates,
      verifiedDays;
  final bool hold;
  final String? newestNamedDay;
  factory CycleInventory.parse(Object? value) {
    if (value is! Map ||
        value.length != 7 ||
        !const [
          'verified',
          'unverified',
          'distinctFingerprints',
          'reviewCandidates',
          'hold',
          'verifiedDays',
          'newestNamedDay'
        ].every(value.containsKey)) {
      throw const FormatException('invalid inventory');
    }
    int n(String key) {
      final v = value[key];
      if (v is! int || v < 0 || v > 500) {
        throw const FormatException('invalid inventory count');
      }
      return v;
    }

    final verified = n('verified'),
        unverified = n('unverified'),
        distinct = n('distinctFingerprints'),
        candidates = n('reviewCandidates'),
        days = n('verifiedDays'),
        hold = value['hold'],
        day = value['newestNamedDay'];
    if (verified + unverified > 500 ||
        distinct > verified ||
        candidates > verified ||
        days > verified ||
        hold is! bool ||
        (hold && candidates != 0) ||
        (unverified > 0 && !hold) ||
        (days == 0) != (day == null)) {
      throw const FormatException('inconsistent inventory');
    }
    if (day != null) {
      if (day is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) {
        throw const FormatException('invalid day');
      }
      final date = DateTime.tryParse(day);
      if (date == null || date.toIso8601String().substring(0, 10) != day) {
        throw const FormatException('invalid day');
      }
    }
    return CycleInventory(
        verified: verified,
        unverified: unverified,
        distinctFingerprints: distinct,
        reviewCandidates: candidates,
        hold: hold,
        verifiedDays: days,
        newestNamedDay: day as String?);
  }
}
