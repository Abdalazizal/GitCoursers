import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_domains.dart';

Map<String, dynamic> row(String id, String type, String title,
    {String? parentId,
    String status = 'draft',
    bool archived = false,
    String? outcome,
    String? owner}) {
  final item = <String, dynamic>{
    'id': id,
    'type': type,
    'title': title,
    'parentId': parentId,
    'status': status,
    'archived': archived
  };
  if (outcome != null) item['outcome'] = outcome;
  if (owner != null) item['scientificOwner'] = owner;
  return item;
}

void main() {
  test(
      'the scientific owner is optional, but must be at most 80 characters when present',
      () {
    expect(AcademyDomains.fieldIssues(row('f1', 'field', 'شبكات')), isEmpty);
    expect(
        AcademyDomains.fieldIssues(
            row('f1', 'field', 'شبكات', owner: 'د. أحمد')),
        isEmpty);
    expect(
        AcademyDomains.fieldIssues(
            row('f1', 'field', 'شبكات', owner: 'x' * 81)),
        ['المالك العلمي غير صالح: f1']);
    expect(
        AcademyDomains.fieldIssues(row('l1', 'lesson', 'درس', owner: 'x' * 81)),
        isEmpty);
  });

  test(
      'publishing a field requires a named owner; other types are not affected',
      () {
    expect(
        AcademyDomains.publishIssues(row('f1', 'field', 'شبكات', owner: '   ')),
        ['المالك العلمي مطلوب قبل نشر المجال']);
    expect(
        AcademyDomains.publishIssues(
            row('f1', 'field', 'شبكات', owner: 'د. أحمد')),
        isEmpty);
    expect(AcademyDomains.publishIssues(row('t1', 'track', 'مسار')), isEmpty);
  });

  test(
      'a new field with the same normalised title under the same parent is refused',
      () {
    final nodes = [
      row('f1', 'field', 'شبكات'),
      row('f2', 'field', 'أمن', parentId: 'p')
    ];
    expect(
        AcademyDomains.createConflict(nodes,
            title: 'شبكات', parentId: null)?['id'],
        'f1');
    expect(AcademyDomains.createConflict(nodes, title: 'أمن', parentId: null),
        isNull);
    expect(
        AcademyDomains.createConflict(nodes,
            title: 'أمن', parentId: 'p')?['id'],
        'f2');
  });

  test('renaming a field onto itself or into an archived name is allowed', () {
    final nodes = [
      row('f1', 'field', 'شبكات'),
      row('f3', 'field', 'بيانات', archived: true)
    ];
    expect(AcademyDomains.createConflict(nodes, title: 'شبكات', exceptId: 'f1'),
        isNull);
    expect(
        AcademyDomains.createConflict(nodes, title: 'بيانات', parentId: null),
        isNull);
    expect(AcademyDomains.createConflict(nodes, title: '  ', parentId: null),
        isNull);
  });

  test(
      'the draft and review drill-down lists exactly the unreviewed live items',
      () {
    final nodes = [
      row('a', 'field', 'أ', status: 'draft'),
      row('b', 'field', 'ب', status: 'in_review'),
      row('c', 'field', 'ج', status: 'approved'),
      row('d', 'field', 'د', status: 'draft', archived: true),
    ];
    expect(AcademyDomains.sources('unreviewed', nodes, const []), [
      {'id': 'a', 'title': 'أ'},
      {'id': 'b', 'title': 'ب'}
    ]);
  });

  test(
      'the no-outcome drill-down counts only lessons and skills with empty outcomes',
      () {
    final nodes = [
      row('l1', 'lesson', 'درس ١', outcome: '  '),
      row('l2', 'lesson', 'درس ٢', outcome: 'يحسب الشبكة'),
      row('s1', 'skill', 'مهارة'),
      row('f1', 'field', 'مجال'),
    ];
    expect(AcademyDomains.sources('noOutcome', nodes, const []), [
      {'id': 'l1', 'title': 'درس ١'},
      {'id': 's1', 'title': 'مهارة'}
    ]);
  });

  test(
      'the circular drill-down lists each link that closes a cycle, and no others',
      () {
    final nodes = [
      row('a', 'lesson', 'أ'),
      row('b', 'lesson', 'ب'),
      row('c', 'lesson', 'ج')
    ];
    final links = [
      {'id': 'k1', 'beforeId': 'a', 'afterId': 'b'},
      {'id': 'k2', 'beforeId': 'b', 'afterId': 'a'},
      {'id': 'k3', 'beforeId': 'c', 'afterId': 'a'},
    ];
    expect(AcademyDomains.sources('circularLinks', nodes, links), [
      {'id': 'a>b', 'title': 'أ ← ب'},
      {'id': 'b>a', 'title': 'ب ← أ'},
    ]);
    expect(AcademyDomains.indicators(nodes, links)['circularLinks'], 2);
  });

  test(
      'the orphan and published-track drill-downs agree with the indicator counts',
      () {
    final nodes = [
      row('t1', 'track', 'مسار', status: 'published'),
      row('t2', 'track', 'مسار ٢'),
      row('x', 'field', 'حقل', parentId: 'missing'),
    ];
    expect(AcademyDomains.sources('publishedTracks', nodes, const []), [
      {'id': 't1', 'title': 'مسار'}
    ]);
    expect(AcademyDomains.sources('orphans', nodes, const []), [
      {'id': 'x', 'title': 'حقل'}
    ]);
    final ind = AcademyDomains.indicators(nodes, const []);
    expect(ind['publishedTracks'], 1);
    expect(ind['orphans'], 1);
  });

  test('unknown drill-down keys return nothing', () {
    expect(AcademyDomains.sources('nope', [row('a', 'field', 'أ')], const []),
        isEmpty);
  });
}
