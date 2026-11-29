import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';

void main() {
  test('chart type is bars by default and accepts only bars or line', () {
    expect(DashboardSettings.fromRecords(const []).chartType, 'bars');
    expect(
        DashboardSettings.fromRecords([
          {'chartType': 'line'}
        ]).chartType,
        'line');
    expect(
        DashboardSettings.fromRecords([
          {'chartType': 'pie'}
        ]).chartType,
        'bars');
    expect(DashboardSettings.chartTypes, ['bars', 'line']);
  });
}
