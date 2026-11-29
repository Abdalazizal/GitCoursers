import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/science_models.dart';

void main() {
  test('حركة ثابتة التسارع: x=5*10 + 0.5*2*100 = 150m', () {
    final m =
        ScienceModels.motion(initialVelocity: 5, acceleration: 2, seconds: 10);
    expect(m.displacementMeters, closeTo(150, 1e-10));
    expect(m.finalVelocityMetersPerSecond, closeTo(25, 1e-10));
    expect(m.points.first.y, 0);
    expect(m.points.last.y, closeTo(150, 1e-10));
  });
  test('التسارع الصفري ينتج حركة بسرعة ثابتة', () {
    final m =
        ScienceModels.motion(initialVelocity: -3, acceleration: 0, seconds: 4);
    expect(m.displacementMeters, -12);
    expect(m.finalVelocityMetersPerSecond, -3);
  });
  test('الدالة الخطية y=2x+1 جذرها -0.5', () {
    final f = ScienceModels.linear(slope: 2, intercept: 1, minX: -10, maxX: 10);
    expect(f.rootX, closeTo(-0.5, 1e-10));
    expect(f.points[25].y, closeTo(1, 1e-10));
  });
  test('دالة ثابتة لا تحمل جذراً منفرداً', () {
    final f = ScienceModels.linear(slope: 0, intercept: 4, minX: -2, maxX: 2);
    expect(f.rootX, isNull);
    expect(f.points.every((p) => p.y == 4), isTrue);
  });
  test('المدخلات خارج المدى أو غير المحدودة تُرفض', () {
    expect(
        () => ScienceModels.motion(
            initialVelocity: double.infinity, acceleration: 0, seconds: 4),
        throwsArgumentError);
    expect(
        () => ScienceModels.motion(
            initialVelocity: 1, acceleration: 1, seconds: 0),
        throwsArgumentError);
    expect(() => ScienceModels.linear(slope: 1, intercept: 0, minX: 2, maxX: 1),
        throwsArgumentError);
  });
  test('سجل التجارب يقارن النتيجة الحسابية ولا يقبل التلاعب', () {
    final item = ScienceModels.buildExperiment(
        id: 'sample',
        mode: 'motion',
        parameters: {'initialVelocity': 5, 'acceleration': 2, 'seconds': 10},
        now: DateTime.utc(2026, 1, 2));
    expect(ScienceModels.validateExperiments([item]), isEmpty);
    expect(
        ScienceModels.validateExperiments([
          {...item, 'result': 149.0}
        ]),
        isNotEmpty);
    expect(ScienceModels.validateExperiments([item, item]), isNotEmpty);
  });
}
