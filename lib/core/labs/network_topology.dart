import 'network_link_model.dart';

/// Educational offline topology: hosts and routers, IPv4 addresses and links.
/// A packet verdict reuses the single-link timing model. No packet is sent.
class Ipv4 {
  const Ipv4._();

  /// Four octets, or null when [text] is not a dotted IPv4 address.
  static List<int>? parse(String text) {
    final parts = text.trim().split('.');
    if (parts.length != 4) return null;
    final octets = <int>[];
    for (final p in parts) {
      if (!RegExp(r'^\d{1,3}$').hasMatch(p)) return null;
      final v = int.parse(p);
      if (v > 255) return null;
      octets.add(v);
    }
    return octets;
  }

  static int toInt(List<int> o) =>
      (o[0] << 24) | (o[1] << 16) | (o[2] << 8) | o[3];
}

class Subnet {
  Subnet._(this.network, this.prefix);

  /// Subnet of [ip]/[prefix]. Throws ArgumentError for an invalid address or prefix.
  factory Subnet.of(String ip, int prefix) {
    final octets = Ipv4.parse(ip);
    if (octets == null) throw ArgumentError('عنوان IPv4 غير صالح: $ip');
    if (prefix < 0 || prefix > 32) {
      throw ArgumentError('طول البادئة يجب أن يكون بين 0 و32');
    }
    return Subnet._(Ipv4.toInt(octets) & _mask(prefix), prefix);
  }

  final int network;
  final int prefix;

  static int _mask(int prefix) =>
      prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;

  bool contains(String ip) {
    final octets = Ipv4.parse(ip);
    if (octets == null) return false;
    return (Ipv4.toInt(octets) & _mask(prefix)) == network;
  }
}

class TopologyNode {
  const TopologyNode(
      {required this.id,
      required this.name,
      required this.kind,
      this.ip,
      this.prefix});

  final String id;
  final String name;

  /// 'host' or 'router'.
  final String kind;
  final String? ip;
  final int? prefix;
}

class TopologyLink {
  const TopologyLink(
      {required this.a,
      required this.b,
      required this.bandwidthMbps,
      required this.distanceKm});

  final String a;
  final String b;
  final double bandwidthMbps;
  final double distanceKm;
}

class PacketVerdict {
  const PacketVerdict(
      {required this.delivered,
      required this.reason,
      this.path = const [],
      this.totalMs = 0});

  final bool delivered;
  final String reason;
  final List<String> path;
  final double totalMs;
}

class NetworkTopology {
  static const int maxNodes = 20;
  static const int maxLinks = 60;

  NetworkTopology({required this.nodes, required this.links}) {
    if (nodes.length > maxNodes) {
      throw ArgumentError('عدد العقد يتجاوز $maxNodes');
    }
    if (links.length > maxLinks) {
      throw ArgumentError('عدد الوصلات يتجاوز $maxLinks');
    }
    final ids = <String>{};
    for (final n in nodes) {
      if (n.id.trim().isEmpty) throw ArgumentError('معرّف العقدة مطلوب');
      if (!ids.add(n.id)) throw ArgumentError('معرّف مكرر: ${n.id}');
      if (n.kind != 'host' && n.kind != 'router') {
        throw ArgumentError('نوع العقدة غير معروف: ${n.kind}');
      }
      if (n.ip != null) {
        if (n.prefix == null) {
          throw ArgumentError('البادئة مطلوبة مع العنوان: ${n.id}');
        }
        Subnet.of(n.ip!, n.prefix!);
      }
    }
    for (final l in links) {
      if (!ids.contains(l.a) || !ids.contains(l.b)) {
        throw ArgumentError('وصلة إلى عقدة غير موجودة');
      }
      if (l.a == l.b) throw ArgumentError('وصلة عقدة بنفسها: ${l.a}');
      if (!(l.bandwidthMbps >= NetworkLinkModel.minBandwidthMbps &&
          l.bandwidthMbps <= NetworkLinkModel.maxBandwidthMbps)) {
        throw ArgumentError('سرعة الوصلة خارج المدى التعليمي');
      }
      if (!(l.distanceKm >= 0 && l.distanceKm <= 40000)) {
        throw ArgumentError('مسافة الوصلة خارج المدى التعليمي');
      }
    }
  }

  /// Fixed teaching topology: two hosts on one network, a router, and a host on another network.
  static NetworkTopology sample() => NetworkTopology(
        nodes: const [
          TopologyNode(
              id: 'A',
              name: 'جهاز أ',
              kind: 'host',
              ip: '192.168.1.10',
              prefix: 24),
          TopologyNode(
              id: 'B',
              name: 'جهاز ب',
              kind: 'host',
              ip: '192.168.1.20',
              prefix: 24),
          TopologyNode(id: 'R', name: 'موجّه', kind: 'router'),
          TopologyNode(
              id: 'C', name: 'جهاز ج', kind: 'host', ip: '10.0.0.5', prefix: 8),
        ],
        links: const [
          TopologyLink(a: 'A', b: 'B', bandwidthMbps: 10, distanceKm: 1),
          TopologyLink(a: 'A', b: 'R', bandwidthMbps: 10, distanceKm: 200),
          TopologyLink(a: 'R', b: 'C', bandwidthMbps: 10, distanceKm: 200),
        ],
      );

  final List<TopologyNode> nodes;
  final List<TopologyLink> links;

  TopologyNode? _node(String id) {
    for (final n in nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  TopologyLink? _linkBetween(String x, String y) {
    for (final l in links) {
      if ((l.a == x && l.b == y) || (l.a == y && l.b == x)) return l;
    }
    return null;
  }

  double _costMs(TopologyLink l, int packetBytes, double processingMs) =>
      NetworkLinkModel.calculate(
              bandwidthMbps: l.bandwidthMbps,
              distanceKm: l.distanceKm,
              packetBytes: packetBytes,
              processingMs: processingMs)
          .totalMs;

  /// Shortest route by hops. Only routers forward; the sending host is the only host allowed.
  List<String>? _route(String from, String to) {
    final prev = <String, String>{};
    final seen = {from};
    final queue = <String>[from];
    var head = 0;
    while (head < queue.length) {
      final u = queue[head++];
      if (u == to) {
        final path = <String>[to];
        var cur = to;
        while (cur != from) {
          cur = prev[cur]!;
          path.add(cur);
        }
        return path.reversed.toList();
      }
      if (u != from && _node(u)!.kind != 'router') continue;
      for (final l in links) {
        final String? v = l.a == u ? l.b : (l.b == u ? l.a : null);
        if (v == null || !seen.add(v)) continue;
        prev[v] = u;
        queue.add(v);
      }
    }
    return null;
  }

  PacketVerdict evaluate(
      {required String from,
      required String to,
      required int packetBytes,
      required double processingMs}) {
    final src = _node(from);
    final dst = _node(to);
    if (src == null || dst == null) {
      return const PacketVerdict(delivered: false, reason: 'عقدة غير موجودة');
    }
    if (src.kind != 'host' || dst.kind != 'host') {
      return const PacketVerdict(
          delivered: false, reason: 'الإرسال يكون بين مضيفين');
    }
    if (src.id == dst.id) {
      return const PacketVerdict(
          delivered: false, reason: 'المرسل والمستقبل نفس المضيف');
    }
    if (src.ip == null || dst.ip == null) {
      return const PacketVerdict(delivered: false, reason: 'العنوان غير مضبوط');
    }
    final srcNet = Subnet.of(src.ip!, src.prefix!);
    final sameNetwork = dst.prefix == src.prefix && srcNet.contains(dst.ip!);
    if (sameNetwork) {
      final link = _linkBetween(from, to);
      if (link == null) {
        return const PacketVerdict(
            delivered: false,
            reason: 'لا توجد وصلة مباشرة بين المضيفين داخل الشبكة نفسها');
      }
      return PacketVerdict(
          delivered: true,
          reason: 'وصلت الحزمة مباشرة',
          path: [from, to],
          totalMs: _costMs(link, packetBytes, processingMs));
    }
    final path = _route(from, to);
    if (path == null) {
      return const PacketVerdict(
          delivered: false, reason: 'لا يوجد مسار عبر موجّه');
    }
    var total = 0.0;
    for (var i = 0; i < path.length - 1; i++) {
      total += _costMs(
          _linkBetween(path[i], path[i + 1])!, packetBytes, processingMs);
    }
    return PacketVerdict(
        delivered: true,
        reason: 'وصلت الحزمة عبر موجّه',
        path: path,
        totalMs: total);
  }
}
