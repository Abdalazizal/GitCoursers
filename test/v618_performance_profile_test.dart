import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/performance_profile.dart';
import 'package:smart_horizons_academy/app/widgets/performance_diagnostics_screen.dart';

void main() {
  test('performance tiers preserve conservative defaults', () {
    expect(
        PerformanceProfileDetails.fromStored(null), PerformanceProfile.smooth);
    expect(PerformanceProfileDetails.fromStored('invalid'),
        PerformanceProfile.smooth);
    expect(PerformanceProfileDetails.fromStored('showcase'),
        PerformanceProfile.showcase);
    expect(PerformanceProfile.smooth.animateEntrance, isFalse);
    expect(PerformanceProfile.smooth.usePanelGradient, isFalse);
    expect(PerformanceProfile.showcase.useLargeShadows, isTrue);
  });

  test('frame metrics use 90th percentile and 60 Hz budget', () {
    final samples = <({int buildUs, int rasterUs, int totalUs})>[
      (buildUs: 8000, rasterUs: 9000, totalUs: 17000),
      (buildUs: 14000, rasterUs: 20000, totalUs: 34000),
      (buildUs: 5000, rasterUs: 4000, totalUs: 9000),
    ];
    final data = FramePerformanceStats.fromSamples(samples);
    expect(data.frameCount, 3);
    expect(data.overBudgetCount, 1);
    expect(data.p90BuildUs, 14000);
    expect(data.p90RasterUs, 20000);
    expect(data.p90FrameUs, 34000);
    expect(data.overBudgetPercent, closeTo(33.3333, .01));
    expect(FramePerformanceStats.fromSamples([]).overBudgetPercent, 0);
  });
}
