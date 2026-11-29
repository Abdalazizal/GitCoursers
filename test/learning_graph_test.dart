import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/learning_graph.dart';

void main() {
  Map<String, dynamic> node(String id, int level, [String parent = '']) =>
      {'id': id, 'title': id, 'level': level, 'parentId': parent};

  test('valid curriculum hierarchy and descendants', () {
    final nodes = [
      node('science', 0),
      node('medicine', 1, 'science'),
      node('course', 3, 'medicine')
    ];
    expect(LearningGraph.validate(nodes), isEmpty);
    expect(LearningGraph.descendants(nodes, 'science').length, 2);
  });
  test('rejects missing parents', () {
    expect(LearningGraph.validate([node('course', 3, 'missing')]), isNotEmpty);
  });
  test('rejects cycles', () {
    expect(LearningGraph.validate([node('a', 1, 'b'), node('b', 0, 'a')]),
        isNotEmpty);
  });
  test('rejects duplicate identifiers and wrong hierarchy', () {
    expect(LearningGraph.validate([node('x', 0), node('x', 1)]), isNotEmpty);
    expect(
        LearningGraph.validate([node('a', 4), node('b', 1, 'a')]), isNotEmpty);
  });
}
