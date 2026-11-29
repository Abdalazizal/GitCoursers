/// Single-hop educational network link model, not live packet measurement.
/// Propagation assumes a uniform physical medium and no congestion, queuing,
/// routing or retransmissions. All units are explicitly documented.
class NetworkLinkModel {
  static const double propagationSpeedKmPerSecond = 200000;
  static const double minBandwidthMbps = 0.1;
  static const double maxBandwidthMbps = 10000;

  static NetworkLinkMetrics calculate({
    required double bandwidthMbps,
    required double distanceKm,
    required int packetBytes,
    required double processingMs,
  }) {
    if (!bandwidthMbps.isFinite ||
        bandwidthMbps < minBandwidthMbps ||
        bandwidthMbps > maxBandwidthMbps ||
        !distanceKm.isFinite ||
        distanceKm < 0 ||
        distanceKm > 40000 ||
        packetBytes < 64 ||
        packetBytes > 65535 ||
        !processingMs.isFinite ||
        processingMs < 0 ||
        processingMs > 1000) {
      throw ArgumentError('قيم الوصلة خارج المدى التعليمي المسموح');
    }
    final transmissionMs = 8 * packetBytes / (bandwidthMbps * 1000);
    final propagationMs = distanceKm / propagationSpeedKmPerSecond * 1000;
    return NetworkLinkMetrics(
      transmissionMs: transmissionMs,
      propagationMs: propagationMs,
      processingMs: processingMs,
    );
  }
}

class NetworkLinkMetrics {
  const NetworkLinkMetrics(
      {required this.transmissionMs,
      required this.propagationMs,
      required this.processingMs});
  final double transmissionMs;
  final double propagationMs;
  final double processingMs;
  double get totalMs => transmissionMs + propagationMs + processingMs;
  double get theoreticalRoundTripMs => totalMs * 2;
}
