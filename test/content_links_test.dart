import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/content_links.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'node1', 'title': 'العلوم', 'level': 0}
  ];
  final records = <String, List<Map<String, dynamic>>>{
    'stage3_books': [
      {'id': 'book1', 'title': 'كتاب العلوم'}
    ]
  };
  Map<String, dynamic> link(String node, String record) => {
        'id': '$node-$record',
        'title': 'ارتباط',
        'nodeId': node,
        'collectionKey': 'stage3_books',
        'recordId': record,
      };
  test('valid links and node lookup', () {
    final links = [link('node1', 'book1')];
    expect(ContentLinks.validate(links, nodes, records), isEmpty);
    expect(ContentLinks.forNode(links, 'node1'), hasLength(1));
  });
  test('detects missing target and duplicate link', () {
    expect(ContentLinks.validate([link('node1', 'missing')], nodes, records),
        isNotEmpty);
    expect(
        ContentLinks.validate(
            [link('node1', 'book1'), link('node1', 'book1')], nodes, records),
        isNotEmpty);
    expect(ContentLinks.validate([link('missing', 'book1')], nodes, records),
        isNotEmpty);
  });
}
