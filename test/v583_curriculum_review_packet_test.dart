import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/curriculum_review_packet.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);
  Map<String, dynamic> node(String id, String type, String? parent) =>
      AcademyCurriculum.create(
          id: id, type: type, title: id, parentId: parent, now: now);
  test('equivalent ordering creates identical review evidence', () {
    final a = node('a', 'field', null);
    final b = node('b', 'discipline', 'a');
    final first = CurriculumReviewPacket.snapshot(nodes: [a, b], links: []);
    final second = CurriculumReviewPacket.snapshot(nodes: [b, a], links: []);
    expect(first, second);
    expect(
        CurriculumReviewPacket.isStale(
            reviewedSnapshot: first, nodes: [b, a], links: []),
        isFalse);
    expect(
        CurriculumReviewPacket.isStale(reviewedSnapshot: first, nodes: [
          a,
          {...b, 'title': 'changed'}
        ], links: []),
        isTrue);
  });
  test('review evidence never grants server approval', () {
    final nodes = [node('a', 'field', null)];
    final packet =
        CurriculumReviewPacket.prepare(targetId: 'a', nodes: nodes, links: []);
    expect(packet['requiresServerApproval'], isTrue);
    expect(packet['targetId'], 'a');
    expect(
        () => CurriculumReviewPacket.prepare(
            targetId: 'missing', nodes: nodes, links: []),
        throwsArgumentError);
  });
  test('malformed prerequisite links cannot be reviewed', () {
    final nodes = [node('a', 'field', null)];
    expect(
        () => CurriculumReviewPacket.snapshot(nodes: nodes, links: [
              {'id': 'bad', 'beforeId': 'a', 'afterId': 'a'}
            ]),
        throwsFormatException);
  });
}
