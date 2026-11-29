import '../recovery_replica/replica_entry.dart';

class CycleArchive {
  const CycleArchive(this.file, this.fingerprint, this.records, this.status);
  final String file, fingerprint, status;
  final int records;
  factory CycleArchive.parse(Object? value) {
    if (value is! Map ||
        value.length != 4 ||
        value['file'] is! String ||
        value['fingerprint'] is! String ||
        value['records'] is! int ||
        !const ['created_verified', 'existing_verified']
            .contains(value['status'])) {
      throw const FormatException('invalid archive');
    }
    final file = value['file'] as String,
        fp = value['fingerprint'] as String,
        n = value['records'] as int;
    if (!ReplicaEntry.hex.hasMatch(fp) || n < 0 || n > 6000) {
      throw const FormatException('invalid archive');
    }
    // Reuse the strict archive basename and calendar-day validation.
    ReplicaEntry.parse({
      'name': file,
      'fingerprint': fp,
      'sha256': fp,
      'bytes': 1,
      'state': 'identical'
    });
    return CycleArchive(file, fp, n, value['status'] as String);
  }
}

class CycleReplica {
  const CycleReplica(this.sha256, this.bytes, this.status);
  final String sha256, status;
  final int bytes;
  factory CycleReplica.parse(Object? value) {
    if (value is! Map ||
        value.length != 3 ||
        value['sha256'] is! String ||
        !ReplicaEntry.hex.hasMatch(value['sha256'] as String) ||
        value['bytes'] is! int ||
        (value['bytes'] as int) < 1 ||
        (value['bytes'] as int) > 46 * 1024 * 1024 ||
        !const ['created', 'identical'].contains(value['status'])) {
      throw const FormatException('invalid replica');
    }
    return CycleReplica(value['sha256'] as String, value['bytes'] as int,
        value['status'] as String);
  }
}
