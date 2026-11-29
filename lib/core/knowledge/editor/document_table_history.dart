import 'document_table.dart';

class DocumentTableHistory {
  DocumentTableHistory(this.current);
  static const capacity = 20;
  DocumentTable current;
  final _undo = <DocumentTable>[], _redo = <DocumentTable>[];
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  void apply(DocumentTable next) {
    if (next.markdown() == current.markdown()) return;
    _undo.add(current);
    if (_undo.length > capacity) _undo.removeAt(0);
    current = next;
    _redo.clear();
  }

  void undo() {
    if (!canUndo) return;
    _redo.add(current);
    current = _undo.removeLast();
  }

  void redo() {
    if (!canRedo) return;
    _undo.add(current);
    current = _redo.removeLast();
  }
}
