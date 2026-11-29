import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/home/navigation/home_catalog_cache.dart';

void main() {
  test('catalogue is sorted and disabled entries are hidden without mutation',
      () {
    final cache = HomeCatalogCache();
    final source = <Map<String, dynamic>>[
      {'id': 'second', 'order': 2, 'enabled': true},
      {'id': 'hidden', 'order': 0, 'enabled': false},
      {'id': 'first', 'order': 1, 'enabled': true},
    ];
    final visible = cache.visible(source);
    expect(visible.map((e) => e['id']).toList(), ['first', 'second']);
    expect(source.first['id'], 'second');
    expect(source.length, 3);
  });

  test('rebuilds keep list identity; repository reload invalidates cache', () {
    final cache = HomeCatalogCache();
    final initial = <Map<String, dynamic>>[
      {'id': 'a', 'order': 0}
    ];
    final first = cache.visible(initial);
    expect(identical(cache.visible(initial), first), isTrue);
    final edited = <Map<String, dynamic>>[
      {'id': 'b', 'order': 0}
    ];
    final second = cache.visible(edited);
    expect(identical(second, first), isFalse);
    expect(second.single['id'], 'b');
  });
}
