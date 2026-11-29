/// Responsive, deterministic composition for user-authored card components.
/// The layout is inert data, independent of the screen and the storage backend.
class StudioComponentLayout {
  static const modes = <String>['vertical', 'twoColumns', 'threeColumns'];
  static String normalizeMode(Object? mode) =>
      modes.contains(mode) ? mode as String : 'vertical';

  static int normalizeSpan(Object? raw) =>
      raw is int && raw >= 1 && raw <= 3 ? raw : 1;

  /// Cells must remain legible; a small card collapses to one column.
  static int columns(String mode, double availableWidth) {
    if (!availableWidth.isFinite || availableWidth < 440) return 1;
    if (normalizeMode(mode) == 'vertical') return 1;
    if (normalizeMode(mode) == 'twoColumns' || availableWidth < 750) return 2;
    return 3;
  }

  static List<List<StudioComponentCell>> rows(
      List<Map<String, dynamic>> components, int requestedColumns) {
    final cols = requestedColumns.clamp(1, 3).toInt();
    final result = <List<StudioComponentCell>>[];
    var row = <StudioComponentCell>[];
    var occupied = 0;
    for (var i = 0; i < components.length; i++) {
      final component = components[i];
      if (component['visible'] == false) continue;
      final span = normalizeSpan(component['gridSpan']).clamp(1, cols).toInt();
      if (occupied + span > cols) {
        result.add(row);
        row = <StudioComponentCell>[];
        occupied = 0;
      }
      row.add(StudioComponentCell(i, span));
      occupied += span;
      if (occupied == cols) {
        result.add(row);
        row = <StudioComponentCell>[];
        occupied = 0;
      }
    }
    if (row.isNotEmpty) result.add(row);
    return result;
  }
}

class StudioComponentCell {
  const StudioComponentCell(this.index, this.span);
  final int index;
  final int span;
}
