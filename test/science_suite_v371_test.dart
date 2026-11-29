import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/science_models.dart';

void main() {
  final motion = {'initialVelocity': 5.0, 'acceleration': 2.0, 'seconds': 10.0};

  test('a run has 51 reproducible simulation measurements', () {
    final sampled = ScienceModels.sampledPoints('motion', motion);
    expect(sampled.length, 51);
    expect(sampled.first.x, 0);
    expect(sampled.last.x, closeTo(10, 1e-10));
    expect(sampled.last.y, closeTo(150, 1e-10));
    final csv = ScienceModels.measurementsCsv('motion', motion);
    expect(csv.split('\r\n').length, 52);
    expect(csv.startsWith('time_seconds,displacement_meters'), isTrue);
  });

  test('reference comparison returns a signed difference, not percent', () {
    final reference = ScienceModels.buildExperiment(
        id: 'runA',
        mode: 'motion',
        parameters: motion,
        now: DateTime.utc(2026, 11, 15));
    expect(ScienceModels.compareResults(reference, 'motion', motion), 0);
    expect(
        ScienceModels.compareResults(
            reference, 'motion', {...motion, 'acceleration': 4.0}),
        closeTo(100, 1e-10));
    expect(
        () => ScienceModels.compareResults(reference, 'linear',
            {'slope': 1.0, 'intercept': 2.0, 'minX': -10.0, 'maxX': 10.0}),
        throwsArgumentError);
  });

  test('malformed and unbounded simulation inputs fail closed', () {
    expect(() => ScienceModels.sampledPoints('unknown', motion),
        throwsArgumentError);
    expect(
        () =>
            ScienceModels.measurementsCsv('motion', {...motion, 'seconds': -1}),
        throwsArgumentError);
    expect(
        () => ScienceModels.compareResults({
              'mode': 'motion',
              'parameters': {'acceleration': 'injection'}
            }, 'motion', motion),
        throwsFormatException);
  });
}
