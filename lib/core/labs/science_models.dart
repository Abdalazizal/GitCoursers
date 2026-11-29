import 'dart:math' as math;

/// Deterministic mathematical experiments. Units and validity are explicit.
/// No external scientific claims or real-world measurements are inferred.
class ScienceModels {
  static const key = 'science_lab_experiments_v1';
  static const modes = <String>['motion', 'linear'];

  static MotionResult motion(
      {required double initialVelocity,
      required double acceleration,
      required double seconds}) {
    if (!initialVelocity.isFinite ||
        initialVelocity.abs() > 100 ||
        !acceleration.isFinite ||
        acceleration.abs() > 20 ||
        !seconds.isFinite ||
        seconds <= 0 ||
        seconds > 60) {
      throw ArgumentError('قيم الحركة خارج المجال التعليمي');
    }
    return MotionResult(
      displacementMeters:
          initialVelocity * seconds + 0.5 * acceleration * seconds * seconds,
      finalVelocityMetersPerSecond: initialVelocity + acceleration * seconds,
      points: [
        for (var i = 0; i <= 50; i++)
          SciencePoint(
              seconds * i / 50,
              initialVelocity * (seconds * i / 50) +
                  0.5 * acceleration * math.pow(seconds * i / 50, 2).toDouble())
      ],
    );
  }

  static LinearResult linear(
      {required double slope,
      required double intercept,
      required double minX,
      required double maxX}) {
    if (!slope.isFinite ||
        slope.abs() > 10 ||
        !intercept.isFinite ||
        intercept.abs() > 50 ||
        !minX.isFinite ||
        !maxX.isFinite ||
        minX < -50 ||
        maxX > 50 ||
        minX >= maxX) {
      throw ArgumentError('قيم الدالة خارج المجال التعليمي');
    }
    return LinearResult(
      rootX: slope == 0 ? null : -intercept / slope,
      points: [
        for (var i = 0; i <= 50; i++)
          SciencePoint(minX + (maxX - minX) * i / 50,
              slope * (minX + (maxX - minX) * i / 50) + intercept)
      ],
    );
  }

  /// Reproducible samples for a saved/unsaved scenario, with no sensor input.
  static List<SciencePoint> sampledPoints(
      String mode, Map<String, double> parameters) {
    switch (mode) {
      case 'motion':
        return motion(
                initialVelocity: parameters['initialVelocity'] ?? double.nan,
                acceleration: parameters['acceleration'] ?? double.nan,
                seconds: parameters['seconds'] ?? double.nan)
            .points;
      case 'linear':
        return linear(
                slope: parameters['slope'] ?? double.nan,
                intercept: parameters['intercept'] ?? double.nan,
                minX: parameters['minX'] ?? double.nan,
                maxX: parameters['maxX'] ?? double.nan)
            .points;
      default:
        throw ArgumentError('نموذج غير معروف');
    }
  }

  /// Compare like-with-like results only; reject incomparable models.
  static double compareResults(Map<String, dynamic> baseline,
      String candidateMode, Map<String, double> candidateParameters) {
    if (baseline['mode'] != candidateMode || baseline['parameters'] is! Map) {
      throw ArgumentError('لا يمكن مقارنة نموذجين مختلفين');
    }
    final original = <String, double>{};
    for (final entry in (baseline['parameters'] as Map).entries) {
      if (entry.key is! String || entry.value is! num) {
        throw const FormatException('معطيات النموذج المرجعي غير صالحة');
      }
      original[entry.key as String] = (entry.value as num).toDouble();
    }
    return resultFor(candidateMode, candidateParameters) -
        resultFor(candidateMode, original);
  }

  /// Export samples as numerical CSV only (no untrusted spreadsheet formulas).
  static String measurementsCsv(String mode, Map<String, double> parameters) {
    final points = sampledPoints(mode, parameters);
    final axis = mode == 'motion' ? 'time_seconds,displacement_meters' : 'x,y';
    return '$axis\r\n${points.map((p) => '${p.x.toStringAsFixed(6)},${p.y.toStringAsFixed(6)}').join('\r\n')}';
  }

  static Map<String, dynamic> buildExperiment({
    required String id,
    required String mode,
    required Map<String, double> parameters,
    required DateTime now,
  }) {
    if (id.isEmpty || !modes.contains(mode)) {
      throw ArgumentError('تجربة غير معروفة');
    }
    final result = resultFor(mode, parameters);
    return <String, dynamic>{
      'id': id,
      'mode': mode,
      'parameters': parameters,
      'result': result,
      'createdAt': now.toUtc().toIso8601String(),
    };
  }

  static double resultFor(String mode, Map<String, double> p) {
    switch (mode) {
      case 'motion':
        return motion(
                initialVelocity: p['initialVelocity'] ?? double.nan,
                acceleration: p['acceleration'] ?? double.nan,
                seconds: p['seconds'] ?? double.nan)
            .displacementMeters;
      case 'linear':
        final graph = linear(
            slope: p['slope'] ?? double.nan,
            intercept: p['intercept'] ?? double.nan,
            minX: p['minX'] ?? double.nan,
            maxX: p['maxX'] ?? double.nan);
        return graph.points[25].y; // value at middle of the selected range.
      default:
        throw ArgumentError('نمط تجربة غير مدعوم');
    }
  }

  static List<String> validateExperiments(List<Map<String, dynamic>> rows) {
    if (rows.length > 20000) return ['عدد التجارب أكبر من الحد'];
    final errors = <String>[];
    final ids = <String>{};
    for (final row in rows) {
      final id = row['id'];
      if (id is! String ||
          id.isEmpty ||
          !ids.add(id) ||
          !modes.contains(row['mode']) ||
          row['parameters'] is! Map ||
          row['result'] is! num ||
          !((row['result'] as num).isFinite) ||
          DateTime.tryParse(row['createdAt']?.toString() ?? '') == null) {
        errors.add('تجربة غير صالحة');
        continue;
      }
      try {
        final raw = Map<String, dynamic>.from(row['parameters'] as Map);
        final params = <String, double>{};
        for (final entry in raw.entries) {
          if (entry.value is! num) {
            throw const FormatException('متغير غير عددي');
          }
          params[entry.key] = (entry.value as num).toDouble();
        }
        final expected = resultFor(row['mode'] as String, params);
        if (!expected.isFinite ||
            (expected - (row['result'] as num)).abs() >
                1e-7 * math.max(1, expected.abs())) {
          errors.add('نتيجة غير متسقة: $id');
        }
      } catch (_) {
        errors.add('متغيرات غير صالحة: $id');
      }
    }
    return errors;
  }
}

class SciencePoint {
  const SciencePoint(this.x, this.y);
  final double x, y;
}

class MotionResult {
  const MotionResult(
      {required this.displacementMeters,
      required this.finalVelocityMetersPerSecond,
      required this.points});
  final double displacementMeters;
  final double finalVelocityMetersPerSecond;
  final List<SciencePoint> points;
}

class LinearResult {
  const LinearResult({required this.rootX, required this.points});
  final double? rootX;
  final List<SciencePoint> points;
}
