/// Client-side capabilities are for display only. Real enforcement is the
/// institution Firestore rule set and verified signed custom claims.
/// Never accept a role string from the client's local settings as authority.
enum StudioInstitutionRole { student, teacher, admin }

enum StudioInstitutionAction { view, create, updateOwned, removeAny }

class StudioRolePolicy {
  static StudioInstitutionRole? fromClaims(
      Map<String, dynamic>? claims, String institutionId) {
    if (claims == null ||
        institutionId.isEmpty ||
        claims['institutionId'] != institutionId) {
      return null;
    }
    return switch (claims['role']) {
      'student' => StudioInstitutionRole.student,
      'teacher' => StudioInstitutionRole.teacher,
      'admin' => StudioInstitutionRole.admin,
      _ => null,
    };
  }

  static bool allowed(
      StudioInstitutionRole? role, StudioInstitutionAction action) {
    if (role == null) return false;
    return switch (action) {
      StudioInstitutionAction.view => true,
      StudioInstitutionAction.create ||
      StudioInstitutionAction.updateOwned =>
        role == StudioInstitutionRole.teacher ||
            role == StudioInstitutionRole.admin,
      StudioInstitutionAction.removeAny => role == StudioInstitutionRole.admin,
    };
  }
}
