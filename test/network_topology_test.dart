import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/labs/network_topology.dart';

void main() {
  test('IPv4 parsing accepts four octets 0..255 and refuses the rest', () {
    expect(Ipv4.parse(' 10.0.0.1 '), [10, 0, 0, 1]);
    expect(Ipv4.parse('1.2.3'), isNull);
    expect(Ipv4.parse('1.2.3.4.5'), isNull);
    expect(Ipv4.parse('1.2.3.256'), isNull);
  });

  test(
      'a /24 subnet keeps the network part and contains only its own addresses',
      () {
    final net = Subnet.of('192.168.1.10', 24);
    expect(net.network, Ipv4.toInt([192, 168, 1, 0]));
    expect(net.contains('192.168.1.200'), isTrue);
    expect(net.contains('192.168.2.1'), isFalse);
    expect(net.contains('not an address'), isFalse);
  });

  test('prefix 0 contains every address; invalid address or prefix is refused',
      () {
    expect(Subnet.of('8.8.8.8', 0).contains('1.2.3.4'), isTrue);
    expect(() => Subnet.of('256.1.1.1', 24), throwsArgumentError);
    expect(() => Subnet.of('10.0.0.1', 33), throwsArgumentError);
  });

  test(
      'a host on the same network with a direct link is delivered with the single-link delay',
      () {
    final r = NetworkTopology.sample()
        .evaluate(from: 'A', to: 'B', packetBytes: 1500, processingMs: 0);
    expect(r.delivered, isTrue);
    expect(r.path, ['A', 'B']);
    expect(r.totalMs, closeTo(1.205, 1e-9));
  });

  test(
      'a host on another network goes through the router and adds the two link delays',
      () {
    final r = NetworkTopology.sample()
        .evaluate(from: 'A', to: 'C', packetBytes: 1500, processingMs: 0);
    expect(r.delivered, isTrue);
    expect(r.path, ['A', 'R', 'C']);
    expect(r.totalMs, closeTo(4.4, 1e-9));
  });

  test('without a router link the packet is not delivered', () {
    final t = NetworkTopology(
      nodes: const [
        TopologyNode(
            id: 'A', name: 'a', kind: 'host', ip: '192.168.1.10', prefix: 24),
        TopologyNode(id: 'R', name: 'r', kind: 'router'),
        TopologyNode(
            id: 'C', name: 'c', kind: 'host', ip: '10.0.0.5', prefix: 8),
      ],
      links: const [
        TopologyLink(a: 'A', b: 'R', bandwidthMbps: 10, distanceKm: 200)
      ],
    );
    final r =
        t.evaluate(from: 'A', to: 'C', packetBytes: 1500, processingMs: 0);
    expect(r.delivered, isFalse);
    expect(r.reason, 'لا يوجد مسار عبر موجّه');
  });

  test('a host never forwards: a host in the middle does not carry the packet',
      () {
    final t = NetworkTopology(
      nodes: const [
        TopologyNode(
            id: 'A', name: 'a', kind: 'host', ip: '192.168.1.10', prefix: 24),
        TopologyNode(
            id: 'H', name: 'h', kind: 'host', ip: '172.16.0.1', prefix: 16),
        TopologyNode(
            id: 'C', name: 'c', kind: 'host', ip: '10.0.0.5', prefix: 8),
      ],
      links: const [
        TopologyLink(a: 'A', b: 'H', bandwidthMbps: 10, distanceKm: 200),
        TopologyLink(a: 'H', b: 'C', bandwidthMbps: 10, distanceKm: 200),
      ],
    );
    expect(
        t
            .evaluate(from: 'A', to: 'C', packetBytes: 1500, processingMs: 0)
            .delivered,
        isFalse);
  });

  test('same network without a direct link is refused with its reason', () {
    final t = NetworkTopology(
      nodes: const [
        TopologyNode(
            id: 'A', name: 'a', kind: 'host', ip: '192.168.1.10', prefix: 24),
        TopologyNode(
            id: 'B', name: 'b', kind: 'host', ip: '192.168.1.20', prefix: 24),
        TopologyNode(id: 'R', name: 'r', kind: 'router'),
      ],
      links: const [
        TopologyLink(a: 'A', b: 'R', bandwidthMbps: 10, distanceKm: 200),
        TopologyLink(a: 'R', b: 'B', bandwidthMbps: 10, distanceKm: 200),
      ],
    );
    final r =
        t.evaluate(from: 'A', to: 'B', packetBytes: 1500, processingMs: 0);
    expect(r.reason, 'لا توجد وصلة مباشرة بين المضيفين داخل الشبكة نفسها');
  });

  test('a host without an address is refused', () {
    final t = NetworkTopology(
      nodes: const [
        TopologyNode(
            id: 'A', name: 'a', kind: 'host', ip: '192.168.1.10', prefix: 24),
        TopologyNode(id: 'D', name: 'd', kind: 'host'),
      ],
      links: const [
        TopologyLink(a: 'A', b: 'D', bandwidthMbps: 10, distanceKm: 1)
      ],
    );
    expect(
        t
            .evaluate(from: 'A', to: 'D', packetBytes: 1500, processingMs: 0)
            .reason,
        'العنوان غير مضبوط');
  });

  test(
      'invalid topologies are refused: duplicate ids, unknown link ends, address without prefix',
      () {
    expect(
        () => NetworkTopology(nodes: const [
              TopologyNode(id: 'A', name: 'a', kind: 'router'),
              TopologyNode(id: 'A', name: 'b', kind: 'router'),
            ], links: const []),
        throwsArgumentError);
    expect(
        () => NetworkTopology(nodes: const [
              TopologyNode(id: 'A', name: 'a', kind: 'router'),
            ], links: const [
              TopologyLink(a: 'A', b: 'Z', bandwidthMbps: 10, distanceKm: 1)
            ]),
        throwsArgumentError);
    expect(
        () => NetworkTopology(nodes: const [
              TopologyNode(id: 'A', name: 'a', kind: 'host', ip: '10.0.0.1'),
            ], links: const []),
        throwsArgumentError);
  });

  test('a packet below 64 bytes is refused by the timing model', () {
    expect(
        () => NetworkTopology.sample()
            .evaluate(from: 'A', to: 'B', packetBytes: 10, processingMs: 0),
        throwsArgumentError);
  });
}
