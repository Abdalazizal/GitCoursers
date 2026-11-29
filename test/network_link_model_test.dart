import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/network_link_model.dart';

void main() {
  test('وصلة 10 ميجابت و1500 بايت و200 كم: 4.2 مللي ثانية', () {
    final result = NetworkLinkModel.calculate(
        bandwidthMbps: 10, distanceKm: 200, packetBytes: 1500, processingMs: 2);
    expect(result.transmissionMs, closeTo(1.2, 1e-9));
    expect(result.propagationMs, closeTo(1, 1e-9));
    expect(result.totalMs, closeTo(4.2, 1e-9));
    expect(result.theoreticalRoundTripMs, closeTo(8.4, 1e-9));
  });
  test('تقليل العرض إلى النصف يضاعف زمن الإرسال لا زمن الانتشار', () {
    final fast = NetworkLinkModel.calculate(
        bandwidthMbps: 100,
        distanceKm: 1000,
        packetBytes: 1000,
        processingMs: 0);
    final slow = NetworkLinkModel.calculate(
        bandwidthMbps: 50,
        distanceKm: 1000,
        packetBytes: 1000,
        processingMs: 0);
    expect(slow.transmissionMs, closeTo(fast.transmissionMs * 2, 1e-9));
    expect(slow.propagationMs, fast.propagationMs);
  });
  test('يرفض قيماً سالبة أو غير محدودة أو حزمة صفرية', () {
    for (final bandwidth in [0.0, -1.0, double.nan, double.infinity]) {
      expect(
          () => NetworkLinkModel.calculate(
              bandwidthMbps: bandwidth,
              distanceKm: 1,
              packetBytes: 1000,
              processingMs: 0),
          throwsArgumentError);
    }
    expect(
        () => NetworkLinkModel.calculate(
            bandwidthMbps: 10,
            distanceKm: -1,
            packetBytes: 1000,
            processingMs: 0),
        throwsArgumentError);
    expect(
        () => NetworkLinkModel.calculate(
            bandwidthMbps: 10, distanceKm: 1, packetBytes: 0, processingMs: 0),
        throwsArgumentError);
  });
}
