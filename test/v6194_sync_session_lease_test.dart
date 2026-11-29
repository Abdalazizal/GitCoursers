import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/sync_session_lease.dart';

void main() {
  test('sign out then same UID cannot revive lease', () async {
    final changes = StreamController<String?>.broadcast(sync: true);
    String? current = 'a';
    final l = SyncSessionLease(
        uid: 'a', current: () => current, changes: changes.stream);
    expect(l.active, true);
    current = null;
    changes.add(null);
    current = 'a';
    changes.add('a');
    expect(l.active, false);
    await l.close();
    await changes.close();
  });
  test('current uid check catches change before stream event', () async {
    final changes = StreamController<String?>();
    String? current = 'a';
    final l = SyncSessionLease(
        uid: 'a', current: () => current, changes: changes.stream);
    current = 'b';
    expect(l.active, false);
    await l.close();
    await changes.close();
  });
}
