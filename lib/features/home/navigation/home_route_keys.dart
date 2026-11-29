/// Stable entry points for the home navigation shell.
///
/// Routes are keyed by stored catalogue IDs, not mutable Arabic titles.
/// Only the learner dashboard special case is claimed by this mapping.
class HomeRouteKeys {
  const HomeRouteKeys._();

  static const learnerSection = 'section_01';
  static const learnerBoard = 'section_01_item_01';

  static bool isLearnerBoard(Object? sectionId, Object? childId) =>
      sectionId == learnerSection && childId == learnerBoard;
}
