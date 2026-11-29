import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/security/session_request_fence.dart';

void main() {
  final at = DateTime.utc(2026, 11, 26);
  SessionRequestIdentity identity(
          {String uid = 'u',
          String role = 'student',
          String inst = 'i',
          DateTime? time}) =>
      SessionRequestIdentity(uid, time ?? at,
          {'role': role, 'institutionId': inst, 'email_verified': true});
  test('unchanged session returns actual result and detaches listener',
      () async {
    final stream = StreamController<String?>.broadcast(sync: true);
    addTearDown(stream.close);
    final result = await runSessionBound(
        uid: 'u',
        currentUid: () => 'u',
        changes: stream.stream,
        readIdentity: () async => identity(),
        invoke: () async => 42);
    expect(result, 42);
    expect(stream.hasListener, false);
  });
  test('logout and login to same UID during flight still rejects response',
      () async {
    final stream = StreamController<String?>.broadcast(sync: true);
    addTearDown(stream.close);
    String? current = 'u';
    await expectLater(
        runSessionBound(
            uid: 'u',
            currentUid: () => current,
            changes: stream.stream,
            readIdentity: () async => identity(),
            invoke: () async {
              current = null;
              stream.add(null);
              current = 'u';
              stream.add('u');
              return 42;
            }),
        throwsStateError);
    expect(stream.hasListener, false);
  });
  test('role or institution change in same account discards response',
      () async {
    final stream = StreamController<String?>.broadcast(sync: true);
    addTearDown(stream.close);
    var n = 0;
    await expectLater(
        runSessionBound(
            uid: 'u',
            currentUid: () => 'u',
            changes: stream.stream,
            readIdentity: () async =>
                identity(role: ++n == 1 ? 'admin' : 'student'),
            invoke: () async => 42),
        throwsStateError);
  });
  test('rejects session change before invoke', () async {
    final stream = StreamController<String?>.broadcast(sync: true);
    addTearDown(stream.close);
    var invoked = false;
    await expectLater(
        runSessionBound(
            uid: 'u',
            currentUid: () => 'other',
            changes: stream.stream,
            readIdentity: () async => identity(),
            invoke: () async {
              invoked = true;
              return 42;
            }),
        throwsStateError);
    expect(invoked, false);
  });
}
