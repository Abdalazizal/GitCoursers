import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final now = DateTime.utc(2026, 1, 2);
  Map<String, dynamic> node(String id, String type, String? parent,
          {String title = 'عنوان', String body = '', String outcome = ''}) =>
      AcademyCurriculum.create(
          id: id,
          type: type,
          title: title,
          parentId: parent,
          body: body,
          outcome: outcome,
          now: now);

  List<Map<String, dynamic>> chain() {
    final rows = <Map<String, dynamic>>[];
    String? parent;
    for (var index = 0; index < AcademyCurriculum.types.length; index++) {
      final id = 'n_$index';
      rows.add(node(id, AcademyCurriculum.types[index], parent,
          title: 'العنصر $index',
          body: index == 7 ? 'شرح فعلي' : '',
          outcome: index == 7 || index == 8 ? 'معيار الإتقان' : ''));
      parent = id;
    }
    return rows;
  }

  test('سلسلة تسعة مستويات صالحة بروابط مستقرة', () {
    final rows = chain();
    expect(AcademyCurriculum.validateNodes(rows), isEmpty);
    expect(rows.length, 9);
    expect(rows.last['parentId'], 'n_7');
  });

  test('يرفض التبعية الخاطئة والمعرّفات المكررة والمفقودة', () {
    final rows = chain();
    rows[1]['parentId'] = 'n_5';
    expect(AcademyCurriculum.validateNodes(rows), isNotEmpty);
    rows[1]['parentId'] = 'n_0';
    rows.add({...rows.first});
    expect(AcademyCurriculum.validateNodes(rows), isNotEmpty);
  });

  test('النشر يتطلب ترتيب آباء صحيحاً ومحتوى الدرس', () {
    final rows = chain();
    rows[1]['status'] = 'published';
    expect(AcademyCurriculum.validateNodes(rows), isNotEmpty);
    rows[1]['status'] = 'draft';
    for (final row in rows) {
      row['status'] = 'published';
    }
    expect(AcademyCurriculum.validateNodes(rows), isEmpty);
    rows[7]['body'] = '';
    expect(AcademyCurriculum.validateNodes(rows), isNotEmpty);
  });

  test('دورة مراجعة محلية لا تسمح بالقفز من المسودة إلى النشر', () {
    var row = node('root', 'field', null);
    expect(() => AcademyCurriculum.changeState(row, 'published'),
        throwsStateError);
    row = AcademyCurriculum.changeState(row, 'in_review', now: now);
    row = AcademyCurriculum.changeState(row, 'approved', now: now);
    row = AcademyCurriculum.changeState(row, 'published', now: now);
    expect(row['status'], 'published');
    expect(() => AcademyCurriculum.changeState(row, 'in_review'),
        throwsStateError);
  });

  test('الدرس غير المنشور لا يظهر في وضع القراءة', () {
    final rows = chain();
    for (final row in rows) {
      row['status'] = 'published';
    }
    expect(AcademyCurriculum.filter(rows, type: 'lesson').length, 1);
    rows.first['status'] = 'draft';
    expect(AcademyCurriculum.filter(rows, type: 'lesson'), isEmpty);
    expect(
        AcademyCurriculum.filter(rows, type: 'lesson', editor: true).length, 1);
  });

  test('روابط المتطلبات تمنع التكرار والدورات الدائرية', () {
    final rows = chain();
    final extraSkill = node('skill_2', 'skill', 'n_7', title: 'مهارة إضافية');
    rows.add(extraSkill);
    final a = <String, dynamic>{'id': 'a', 'beforeId': 'n_7', 'afterId': 'n_8'};
    final b = <String, dynamic>{
      'id': 'b',
      'beforeId': 'n_8',
      'afterId': 'skill_2'
    };
    expect(AcademyCurriculum.validateLinks([a, b], rows), isEmpty);
    expect(
        AcademyCurriculum.validateLinks([
          a,
          b,
          {
            'id': 'c',
            'beforeId': 'skill_2',
            'afterId': 'n_7',
          }
        ], rows)
            .any((e) => e.contains('دائرية')),
        isTrue);
    expect(
        AcademyCurriculum.validateLinks([
          a,
          {...a, 'id': 'new'}
        ], rows),
        isNotEmpty);
  });

  test('استيراد آمن لا يستبدل سجلات المعرفات القائمة', () {
    final original = chain();
    final jsonText = AcademyCurriculum.exportBundle(original, []);
    final imported = AcademyCurriculum.readBundle(jsonText);
    expect(imported.nodes.length, 9);
    final local = AcademyImport(nodes: [
      {...original[0], 'title': 'تعديل المستخدم المحلي'},
    ], links: []);
    // Existing children of the imported catalogue can reference the local root.
    final merged = AcademyCurriculum.merge(local, imported);
    expect(merged.nodes.length, 9);
    expect(merged.nodes.first['title'], 'تعديل المستخدم المحلي');
    expect(() => AcademyCurriculum.readBundle('{"schemaVersion":0}'),
        throwsFormatException);
  });

  test('نسخة احتياطية ترفض روابط بلا مجموعة عناصر أكاديمية', () {
    final payload = WorkspaceBackupCodec.encode({
      AcademyCurriculum.linksKey: <Map<String, dynamic>>[],
    }, exportedAt: now);
    expect(
        () => WorkspaceBackupCodec.decode(
            payload, [AcademyCurriculum.nodesKey, AcademyCurriculum.linksKey]),
        throwsFormatException);
    final valid = WorkspaceBackupCodec.encode({
      AcademyCurriculum.nodesKey: chain(),
      AcademyCurriculum.linksKey: <Map<String, dynamic>>[],
    }, exportedAt: now);
    expect(
        WorkspaceBackupCodec.decode(valid, [
          AcademyCurriculum.nodesKey,
          AcademyCurriculum.linksKey
        ])[AcademyCurriculum.nodesKey]!
            .length,
        9);
  });
}
