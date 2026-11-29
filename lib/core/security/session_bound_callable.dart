import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'session_request_fence.dart';

/// Discards callable responses if the authenticated account or authorization
/// context changes in flight. Server authorization remains mandatory.
extension SessionBoundFunctions on FirebaseFunctions {
  SessionBoundCallable sessionCallable(String name,
          {HttpsCallableOptions? options}) =>
      SessionBoundCallable(
          httpsCallable(name, options: options), FirebaseAuth.instance);
}

class SessionBoundCallable {
  SessionBoundCallable(this._callable, this._auth);
  final HttpsCallable _callable;
  final FirebaseAuth _auth;
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('academy_session_required');
    return runSessionBound<HttpsCallableResult<T>>(
        uid: user.uid,
        currentUid: () => _auth.currentUser?.uid,
        changes: _auth.authStateChanges().map((u) => u?.uid),
        readIdentity: () async {
          final current = _auth.currentUser;
          if (current == null || current.uid != user.uid) {
            throw StateError('academy_session_changed');
          }
          final token = await current.getIdTokenResult();
          return SessionRequestIdentity(
              current.uid,
              token.authTime,
              token.claims == null
                  ? null
                  : Map<String, dynamic>.from(token.claims!));
        },
        invoke: () => _callable.call<T>(parameters));
  }
}
