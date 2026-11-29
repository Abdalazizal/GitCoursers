/// Local encryption may finish after suspension, but never after account loss,
/// permission loss or closing. Does not authorize a remote operation.
abstract final class LocalDraftFlushPolicy {
  static bool canStart(
          {required bool active,
          required bool foreground,
          required bool transitionFlush,
          required bool editable,
          required bool dirty,
          required bool writing,
          required bool unlocked}) =>
      active &&
      (foreground || transitionFlush) &&
      editable &&
      dirty &&
      !writing &&
      unlocked;
  static bool canFinish(
          {required bool active,
          required bool editable,
          required bool sameVault}) =>
      active && editable && sameVault;
}
