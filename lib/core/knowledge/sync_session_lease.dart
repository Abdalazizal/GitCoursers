import 'dart:async';

/// A lease is invalidated even if the original UID returns after sign-out.
/// It does not cancel a committed cloud write; it fences subsequent local work.
class SyncSessionLease {
  SyncSessionLease(
      {required this.uid,
      required String? Function() current,
      required Stream<String?> changes})
      : _current = current {
    _subscription = changes.listen((value) {
      if (value != uid) _valid = false;
    }, onError: (Object _) {
      _valid = false;
    });
  }
  final String uid;
  final String? Function() _current;
  late final StreamSubscription<String?> _subscription;
  bool _valid = true;
  bool get active => _valid && _current() == uid;
  Future<void> close() async {
    _valid = false;
    await _subscription.cancel();
  }
}
