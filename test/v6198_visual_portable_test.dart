import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_profile.dart';
import 'package:smart_horizons_academy/app/institution_visual_portable.dart';
import 'package:smart_horizons_academy/app/institution_visual_prune_plan.dart';

const profile = InstitutionVisualProfile('snow',
    InstitutionVisualOptions(palette: 'jade', spacing: 'compact', radius: 23));
void main() {
  test('portable profile roundtrip preserves visual settings', () {
    expect(
        InstitutionVisualPortable.decode(
                InstitutionVisualPortable.encode(profile))
            .fingerprint,
        profile.fingerprint);
  });
  test('modified settings rejected by digest', () {
    final m = jsonDecode(utf8.decode(InstitutionVisualPortable.encode(profile)))
        as Map;
    m['profile']['palette'] = 'ice';
    expect(() => InstitutionVisualPortable.decode(utf8.encode(jsonEncode(m))),
        throwsFormatException);
  });
  test('extra account data rejected', () {
    final m = jsonDecode(utf8.decode(InstitutionVisualPortable.encode(profile)))
        as Map;
    m['uid'] = 'not-allowed';
    expect(() => InstitutionVisualPortable.decode(utf8.encode(jsonEncode(m))),
        throwsFormatException);
  });
  test('file byte limit', () {
    expect(() => InstitutionVisualPortable.decode(List.filled(4097, 32)),
        throwsFormatException);
  });
  test('prune preview only exact prior revisions', () {
    final m = {
      'currentRevision': 5,
      'revisions': [1, 3],
      'approval': List.filled(64, 'a').join(),
      'deleted': 0
    };
    expect(
        InstitutionVisualPrunePlan.parse(m,
                current: 5, selected: {1, 3}, committed: false)
            .deleted,
        0);
    expect(
        () => InstitutionVisualPrunePlan.parse(m,
            current: 5, selected: {1, 2}, committed: false),
        throwsFormatException);
  });
  test('rejects current revision pruning and incorrect commit count', () {
    final m = {
      'currentRevision': 5,
      'revisions': [5],
      'approval': List.filled(64, 'a').join(),
      'deleted': 1
    };
    expect(
        () => InstitutionVisualPrunePlan.parse(m,
            current: 5, selected: {5}, committed: true),
        throwsFormatException);
    expect(
        () => InstitutionVisualPrunePlan.parse(
            {
              ...m,
              'revisions': [1],
              'deleted': 0
            },
            current: 5,
            selected: {1},
            committed: true),
        throwsFormatException);
  });
}
