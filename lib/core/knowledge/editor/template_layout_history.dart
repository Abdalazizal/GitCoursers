import 'template_layout.dart';

class TemplateLayoutSnapshot {
  TemplateLayoutSnapshot(this.original, Iterable<TemplateLayoutBlock> blocks)
      : blocks = List.unmodifiable(blocks);
  final String original;
  final List<TemplateLayoutBlock> blocks;
}

/// Undo/redo of draft operations, not persisted template versions.
class TemplateLayoutHistory {
  static const limit = 20;
  final _past = <TemplateLayoutSnapshot>[],
      _future = <TemplateLayoutSnapshot>[];
  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;
  void record(TemplateLayoutSnapshot previous) {
    _past.add(previous);
    if (_past.length > limit) _past.removeAt(0);
    _future.clear();
  }

  TemplateLayoutSnapshot? undo(TemplateLayoutSnapshot current) {
    if (!canUndo) return null;
    _future.add(current);
    return _past.removeLast();
  }

  TemplateLayoutSnapshot? redo(TemplateLayoutSnapshot current) {
    if (!canRedo) return null;
    _past.add(current);
    return _future.removeLast();
  }
}
