/// Presentation-level capability policy.
/// Server-side authorization MUST remain enforced separately by Firebase rules.
/// Offline access is not an authenticated administrator session.
class AccessPolicy {
  const AccessPolicy._(
      {required this.canManageSections, required this.isOffline});
  final bool canManageSections;
  final bool isOffline;

  /// Only alters the local catalogue UI after informed confirmation.
  /// Never use this decision to authorize a server operation.
  static bool canEditCatalog(
          {required bool connectedAdmin,
          required bool offlineMode,
          required bool localOwnerConfirmed}) =>
      connectedAdmin || (offlineMode && localOwnerConfirmed);

  static const offline =
      AccessPolicy._(canManageSections: false, isOffline: true);

  static AccessPolicy authenticated({
    required Object? role,
    required bool emailVerified,
  }) =>
      AccessPolicy._(
        canManageSections: emailVerified && role == 'admin',
        isOffline: false,
      );
}
