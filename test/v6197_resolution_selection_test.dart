import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/share_resolution_selection.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_share_resolution_plan.dart';

void main() {
  const rows = [
    ShareResolutionConflict('title', 'title', 0, 0, 'a', 'b', 'c', null),
    ShareResolutionConflict('body_0', 'body', 1, 2, 'a', 'b', 'c', null)
  ];
  test('bulk choice preserves explicit decisions', () {
    expect(
        ShareResolutionSelection.chooseMissing(
            rows, {'title': 'local'}, 'cloud'),
        {'title': 'local', 'body_0': 'cloud'});
  });
  test('filter distinguishes resolved and unresolved', () {
    expect(
        ShareResolutionSelection.filtered(rows, {'title': 'base'}, 'unresolved')
            .single
            .id,
        'body_0');
    expect(
        ShareResolutionSelection.filtered(rows, {'title': 'base'}, 'resolved')
            .single
            .id,
        'title');
  });
  test('reject unknown choices and sides', () {
    expect(
        () => ShareResolutionSelection.chooseMissing(
            rows, {'unknown': 'base'}, 'cloud'),
        throwsFormatException);
    expect(() => ShareResolutionSelection.chooseMissing(rows, {}, 'overwrite'),
        throwsFormatException);
  });
}
