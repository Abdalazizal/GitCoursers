/// Invalidates an attempt immediately when a manual screen opens or the owner
/// changes opt-in settings. An old network failure cannot disable a new opt-in.
class SyncAttemptFence {
  int _generation = 0;
  int capture() => _generation;
  void invalidate() => _generation++;
  bool matches(int generation) => generation == _generation;
}
