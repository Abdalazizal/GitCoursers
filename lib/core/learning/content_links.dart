/// Stable references between curriculum nodes and existing local workspace records.
/// The underlying records are never copied or rewritten by this service.
class ContentLinks {
  static const key = 'stage3_content_links';

  static String identity(Map<String, dynamic> link) =>
      '${link['nodeId']}|${link['collectionKey']}|${link['recordId']}';

  static List<String> validate(
    List<Map<String, dynamic>> links,
    List<Map<String, dynamic>> nodes,
    Map<String, List<Map<String, dynamic>>> collections,
  ) {
    final errors = <String>[];
    final nodeIds = nodes.map((e) => e['id']?.toString()).toSet();
    final seen = <String>{};
    for (final link in links) {
      final nodeId = link['nodeId']?.toString() ?? '';
      final collection = link['collectionKey']?.toString() ?? '';
      final recordId = link['recordId']?.toString() ?? '';
      if (nodeId.isEmpty || collection.isEmpty || recordId.isEmpty) {
        errors.add('رابط غير مكتمل');
        continue;
      }
      if (!seen.add(identity(link))) errors.add('رابط مكرر: ${identity(link)}');
      if (!nodeIds.contains(nodeId)) errors.add('عنصر معرفي مفقود: $nodeId');
      if (!collections.containsKey(collection)) {
        errors.add('قسم غير معروف: $collection');
      } else if (!collections[collection]!
          .any((r) => r['id']?.toString() == recordId)) {
        errors.add('سجل مفقود: $collection/$recordId');
      }
    }
    return errors;
  }

  static List<Map<String, dynamic>> forNode(
          List<Map<String, dynamic>> links, String nodeId) =>
      links.where((link) => link['nodeId'] == nodeId).toList();
}
