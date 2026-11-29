/// Lightweight navigation policy shared by the home shell.
/// It does not own BuildContext, storage, or page widgets.
class HomeNavigationPolicy {
  const HomeNavigationPolicy._();

  /// Let the native drawer/bottom sheet start closing before pushing a route.
  static const drawerCloseDelay = Duration(milliseconds: 180);

  static bool shouldFocus(
          {required bool enabled,
          required String selectedId,
          required String homeId}) =>
      enabled && selectedId != homeId;

  /// Re-read catalogue only when it actually changes. A page visit is not an
  /// edit; reparsing the full navigation catalogue on every pop caused jank.
  static bool needsCatalogReload(String? before, String? after) =>
      before != after;
}
