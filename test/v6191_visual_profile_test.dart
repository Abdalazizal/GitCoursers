import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_profile.dart';

void main() {
  test('profile round trips mode, spacing, palette, and inherited radius', () {
    const p = InstitutionVisualProfile(
        'snow', InstitutionVisualOptions(palette: 'jade', spacing: 'relaxed'));
    expect(
        InstitutionVisualProfile.parse(p.toJson()).fingerprint, p.fingerprint);
    expect(p.toJson()['radius'], isNull);
  });
  test('profile refuses unknown field and out of range values', () {
    const p = InstitutionVisualProfile('snow', InstitutionVisualOptions());
    expect(
        () => InstitutionVisualProfile.parse({...p.toJson(), 'uid': 'other'}),
        throwsFormatException);
    expect(() => InstitutionVisualProfile.parse({...p.toJson(), 'radius': 31}),
        throwsFormatException);
  });
  test('revision parsing refuses invalid digests and inconsistent empty values',
      () {
    expect(
        InstitutionVisualRevision.parse(
            {'revision': 0, 'profile': null, 'digest': null}).profile,
        isNull);
    expect(
        () => InstitutionVisualRevision.parse(
            {'revision': 0, 'profile': {}, 'digest': null}),
        throwsFormatException);
    expect(
        () => InstitutionVisualRevision.parse(
            {'revision': 1, 'digest': 'bad', 'profile': {}}),
        throwsFormatException);
  });
}
