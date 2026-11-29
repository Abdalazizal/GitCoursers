import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_domain_operations.dart';

void main() {
  Map<String, dynamic> field(String id, {String status = 'draft'}) => {
        'id': id,
        'type': 'field',
        'title': 'مجال $id',
        'status': status,
        'scientificOwner': 'مسؤول علمي',
      };

  test('metadata validation catches malformed domain fields', () {
    final bad = {
      ...field('a'),
      'color': 'red',
      'priority': 101,
      'tags': [3]
    };
    expect(AcademyDomainOperations.metadataIssues(bad),
        containsAll(['invalid_color', 'invalid_priority', 'invalid_tags']));
    expect(AcademyDomainOperations.metadataIssues(field('b')), isEmpty);
  });

  test('workflow requires independent reviewer and admin publication', () {
    expect(
        AcademyDomainOperations.transitionIssues(
            field('a', status: 'in_review'), 'approved',
            role: 'teacher', approvedByDifferentReviewer: false),
        contains('independent_review_required'));
    expect(
        AcademyDomainOperations.transitionIssues(
            field('a', status: 'approved'), 'published',
            role: 'teacher', approvedByDifferentReviewer: true),
        contains('admin_required_for_publication'));
    expect(
        AcademyDomainOperations.transitionIssues(
            field('a', status: 'approved'), 'published',
            role: 'admin', approvedByDifferentReviewer: true),
        isEmpty);
  });

  test('batch archive preview blocks domains with active descendants', () {
    final nodes = [
      field('a'),
      field('b'),
      {'id': 'lesson1', 'type': 'lesson', 'parentId': 'a', 'archived': false}
    ];
    final preview =
        AcademyDomainOperations.archivePreview(nodes, ['b', 'a', 'missing']);
    expect(preview['accepted'], ['b']);
    expect((preview['rejected'] as List).length, 2);
    expect(nodes.first['archived'], isNull);
  });

  test('review queue prioritizes published domains with draft content', () {
    final nodes = [
      field('a', status: 'published'),
      field('b'),
      {
        'id': 'l1',
        'type': 'lesson',
        'parentId': 'a',
        'status': 'draft',
        'outcome': 'نتيجة تعلم'
      }
    ];
    final queue = AcademyDomainOperations.reviewQueue(nodes);
    expect(queue.first['id'], 'a');
    expect(queue.first['severity'], 'high');
    expect(
        AcademyDomainOperations.reviewQueueJson(nodes), contains('readOnly'));
  });
}
