/// Foreground-only optional faster polling, with capped backoff on errors.
abstract final class RevisionPollPolicy {
  static Duration delay(int failures) {
    final seconds = 5 * (1 << failures.clamp(0, 4).toInt());
    return Duration(seconds: seconds.clamp(5, 60).toInt());
  }
}
