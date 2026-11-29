import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/enterprise_catalog_expansion.dart';
import 'package:smart_horizons_academy/core/catalog/section_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<List<Map<String, dynamic>>> seed(String name) async {
    final data = jsonDecode(await rootBundle.loadString(name)) as Map;
    return (data['sections'] as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  test('legacy 15/134 and proposed 17/136 make 32/270 without ID loss',
      () async {
    final original = await seed('assets/data/sections_seed.json');
    final extension =
        await seed('assets/data/enterprise_extension_catalog.json');
    expect(original, hasLength(15));
    expect(extension, hasLength(17));
    expect(SectionRepository.check(extension), isEmpty);
    final baseIds = {
      for (final section in original)
        for (final child in section['children'] as List) (child as Map)['id'],
    };
    expect(baseIds, hasLength(134));
    final merged = EnterpriseCatalogExpansion.merge(original, extension);
    expect(merged, hasLength(32));
    final ids = {
      for (final section in merged)
        for (final child in section['children'] as List) (child as Map)['id'],
    };
    expect(ids, hasLength(270));
    expect(ids.containsAll(baseIds), isTrue);
    expect(SectionRepository.check(merged), isEmpty);
  });

  test(
      'expansion preserves user color, disabled system, custom section and order',
      () async {
    final original = await seed('assets/data/sections_seed.json');
    final extension =
        await seed('assets/data/enterprise_extension_catalog.json');
    original.first['color'] = 'FF0000';
    (original.first['children'] as List).first['enabled'] = false;
    original.add({
      'id': 'custom_user',
      'title': 'مجلدي',
      'order': 99,
      'enabled': true,
      'children': [
        {'id': 'custom_user_item', 'title': 'ملفي'}
      ]
    });
    final merged = EnterpriseCatalogExpansion.merge(original, extension);
    expect(merged.first['color'], 'FF0000');
    expect((merged.first['children'] as List).first['enabled'], false);
    expect(merged[15]['id'], 'custom_user');
    expect(merged, hasLength(33));
    final twice = EnterpriseCatalogExpansion.merge(merged, extension);
    expect(twice, hasLength(33));
    expect(twice.last['id'], extension.last['id']);
    expect(SectionRepository.check(twice), isEmpty);
  });

  test('partial imported group retains custom child and adds missing proposals',
      () async {
    final extension =
        await seed('assets/data/enterprise_extension_catalog.json');
    final adopted = {
      ...extension.first,
      'title': 'عنوان معدل',
      'color': 'AABBCC',
      'children': [
        {'id': 'custom_extra', 'title': 'فرع مخصص'},
        {
          ...((extension.first['children'] as List).first as Map),
          'enabled': false
        },
      ],
    };
    final expanded = EnterpriseCatalogExpansion.merge([adopted], extension);
    expect(expanded.first['title'], 'عنوان معدل');
    expect(expanded.first['color'], 'AABBCC');
    expect((expanded.first['children'] as List), hasLength(9));
    expect((expanded.first['children'] as List)[1]['enabled'], false);
    expect(SectionRepository.check(expanded), isEmpty);
  });
}
