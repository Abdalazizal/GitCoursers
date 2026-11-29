import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_search.dart';
import 'package:smart_horizons_academy/core/catalog/section_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('the shipping data retains 15 named sections and 134 unique children',
      () async {
    final decoded = jsonDecode(
            await rootBundle.loadString('assets/data/sections_seed.json'))
        as Map<String, dynamic>;
    final sections = (decoded['sections'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final ids = <String>{};
    expect(sections, hasLength(15));
    expect(SectionRepository.check(sections), isEmpty);
    for (final section in sections) {
      for (final row in section['children'] as List) {
        final item = row as Map;
        expect(ids.add(item['id'] as String), isTrue);
        expect(
            CatalogSearch.find(sections, item['title'].toString()).isNotEmpty,
            isTrue);
      }
    }
    expect(ids, hasLength(134));
  });
}
