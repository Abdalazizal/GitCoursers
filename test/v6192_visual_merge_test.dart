import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_merge.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_profile.dart';

void main() {
  const local = InstitutionVisualProfile('snow',
      InstitutionVisualOptions(palette: 'ice', spacing: 'compact', radius: 20));
  const remote = InstitutionVisualProfile('application',
      InstitutionVisualOptions(palette: 'jade', spacing: 'relaxed'));
  test('merges independent fields and preserves original profiles', () {
    final m = InstitutionVisualMerge(local, remote);
    expect(m.differences, InstitutionVisualMerge.fields);
    final result = m.resolve({'palette', 'radius'});
    expect(result.mode, 'snow');
    expect(result.options.palette, 'jade');
    expect(result.options.spacing, 'compact');
    expect(result.options.radius, isNull);
    expect(local.options.radius, 20);
  });
  test('empty and full selection reproduce the chosen profile', () {
    final m = InstitutionVisualMerge(local, remote);
    expect(m.resolve({}).fingerprint, local.fingerprint);
    expect(m.resolve(InstitutionVisualMerge.fields.toSet()).fingerprint,
        remote.fingerprint);
  });
  test('unknown field cannot be injected', () {
    expect(() => InstitutionVisualMerge(local, remote).resolve({'uid'}),
        throwsFormatException);
  });
}
