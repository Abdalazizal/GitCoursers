class ReplicaEntry {
  const ReplicaEntry(
      this.name, this.fingerprint, this.sha256, this.bytes, this.state);
  final String name, fingerprint, sha256, state;
  final int bytes;
  static final hex = RegExp(r'^[a-f0-9]{64}$');
  factory ReplicaEntry.parse(Object? data) {
    if (data is! Map ||
        data.length != 5 ||
        data['name'] is! String ||
        data['fingerprint'] is! String ||
        data['sha256'] is! String ||
        data['bytes'] is! int ||
        !const ['missing', 'identical'].contains(data['state'])) {
      throw const FormatException('invalid replica entry');
    }
    final name = data['name'] as String,
        fp = data['fingerprint'] as String,
        sha = data['sha256'] as String,
        bytes = data['bytes'] as int;
    final m = RegExp(r'^academic-(\d{4}-\d{2}-\d{2})-([a-f0-9]{64})\.shcaenc$')
        .firstMatch(name);
    if (m == null ||
        m.group(2) != fp ||
        !hex.hasMatch(sha) ||
        bytes < 1 ||
        bytes > 46 * 1024 * 1024) {
      throw const FormatException('invalid replica entry');
    }
    final day = m.group(1)!, date = DateTime.tryParse(day);
    if (date == null || date.toIso8601String().substring(0, 10) != day) {
      throw const FormatException('invalid replica date');
    }
    return ReplicaEntry(name, fp, sha, bytes, data['state'] as String);
  }
}
