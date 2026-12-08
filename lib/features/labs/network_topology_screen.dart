import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_card.dart';
import '../../app/widgets/academy_select_field.dart';
import 'package:flutter/material.dart';
import '../../core/labs/network_topology.dart';

/// Packet evaluation on a fixed teaching topology. Addresses and links are read-only here;
/// no packet leaves the device.
class NetworkTopologyScreen extends StatefulWidget {
  const NetworkTopologyScreen({super.key});

  @override
  State<NetworkTopologyScreen> createState() => _NetworkTopologyScreenState();
}

class _NetworkTopologyScreenState extends State<NetworkTopologyScreen> {
  NetworkTopology topology = NetworkTopology.sample();
  final nodeName = TextEditingController();
  final nodeIp = TextEditingController();
  final nodePrefix = TextEditingController();
  final linkDistance = TextEditingController(text: '1');
  final linkBandwidth = TextEditingController(text: '10');
  String nodeKind = 'host';
  String linkA = 'A';
  String linkB = 'B';
  String from = 'A';
  String to = 'B';
  int packetBytes = 1500;
  PacketVerdict? verdict;

  @override
  void dispose() {
    for (final c in [
      nodeName,
      nodeIp,
      nodePrefix,
      linkDistance,
      linkBandwidth
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _showError(Object e) {
    final msg = e is ArgumentError ? '${e.message}' : '$e';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _apply(NetworkTopology next) => setState(() {
        topology = next;
        verdict = null;
      });

  void _addNode() {
    try {
      final name = nodeName.text.trim();
      if (name.isEmpty) throw ArgumentError('أدخل اسم العقدة');
      final router = nodeKind == 'router';
      final ip = nodeIp.text.trim();
      final node = TopologyNode(
        id: 'n${topology.nodes.length + 1}',
        name: name,
        kind: nodeKind,
        ip: router || ip.isEmpty ? null : ip,
        prefix: router ? null : int.tryParse(nodePrefix.text.trim()),
      );
      _apply(NetworkTopology(
          nodes: [...topology.nodes, node], links: topology.links));
      nodeName.clear();
      nodeIp.clear();
      nodePrefix.clear();
    } catch (e) {
      _showError(e);
    }
  }

  void _addLink() {
    try {
      final distance = double.tryParse(linkDistance.text.trim());
      final bandwidth = double.tryParse(linkBandwidth.text.trim());
      if (distance == null || bandwidth == null) {
        throw ArgumentError('أدخل أرقاماً للمسافة والسرعة');
      }
      _apply(NetworkTopology(nodes: topology.nodes, links: [
        ...topology.links,
        TopologyLink(
            a: linkA, b: linkB, bandwidthMbps: bandwidth, distanceKm: distance),
      ]));
    } catch (e) {
      _showError(e);
    }
  }

  void _removeLastLink() => _apply(NetworkTopology(
        nodes: topology.nodes,
        links: topology.links.sublist(0, topology.links.length - 1),
      ));

  List<TopologyNode> get hosts => [
        for (final n in topology.nodes)
          if (n.kind == 'host') n
      ];

  String _label(String id) => topology.nodes.firstWhere((n) => n.id == id).name;

  void _evaluate() {
    setState(() {
      verdict = topology.evaluate(
          from: from, to: to, packetBytes: packetBytes, processingMs: 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = verdict;
    return Scaffold(
      appBar:
          AcademyAppBar(title: const Text('تقييم حزمة على طوبولوجيا تجريبية')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'طوبولوجيا تجريبية تبدأ من العينة. يمكن إضافة عقد ووصلات محلياً، ولا يُحفظ التعديل، ولا تُرسل أي حزمة حقيقية.'),
        const SizedBox(height: 12),
        Text('العقد', style: theme.textTheme.titleMedium),
        for (final n in topology.nodes)
          ListTile(
            key: ValueKey('node_${n.id}'),
            dense: true,
            title: Text('${n.name} (${n.id})'),
            subtitle: Text(n.kind == 'router'
                ? 'موجّه'
                : (n.ip == null ? 'بدون عنوان' : '${n.ip}/${n.prefix}')),
          ),
        const SizedBox(height: 12),
        Text('تحرير الطوبولوجيا (محلي)', style: theme.textTheme.titleMedium),
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: nodeName,
            decoration: const InputDecoration(labelText: 'اسم العقدة')),
        Row(children: [
          SizedBox(
              width: 160,
              child: AcademySelectField<String>(
                  label: 'نوع العقدة',
                  icon: Icons.hub_outlined,
                  value: nodeKind,
                  options: const {'host': 'مضيف', 'router': 'موجّه'},
                  onChanged: (v) => setState(() => nodeKind = v ?? 'host'))),
          const SizedBox(width: 8),
          Expanded(
              child: TextField(
                  inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
                  controller: nodeIp,
                  decoration:
                      const InputDecoration(labelText: 'العنوان (للمضيف)'))),
          const SizedBox(width: 8),
          SizedBox(
              width: 70,
              child: TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: nodePrefix,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'البادئة'))),
        ]),
        FilledButton.tonal(
            onPressed: _addNode, child: const Text('أضف العقدة')),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: AcademySelectField<String>(
                  label: 'بداية الوصلة',
                  icon: Icons.device_hub_outlined,
                  value: linkA,
                  options: {for (final n in topology.nodes) n.id: n.name},
                  onChanged: (v) => setState(() => linkA = v ?? linkA))),
          const SizedBox(width: 8),
          Expanded(
              child: AcademySelectField<String>(
                  label: 'نهاية الوصلة',
                  icon: Icons.hub_outlined,
                  value: linkB,
                  options: {for (final n in topology.nodes) n.id: n.name},
                  onChanged: (v) => setState(() => linkB = v ?? linkB))),
        ]),
        Row(children: [
          Expanded(
              child: TextField(
                  inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
                  controller: linkDistance,
                  decoration:
                      const InputDecoration(labelText: 'المسافة (كم)'))),
          const SizedBox(width: 8),
          Expanded(
              child: TextField(
                  inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
                  controller: linkBandwidth,
                  decoration:
                      const InputDecoration(labelText: 'السرعة (Mbps)'))),
        ]),
        HorizonFlow(spacing: 8, children: [
          FilledButton.tonal(
              onPressed: _addLink, child: const Text('أضف الوصلة')),
          OutlinedButton(
            onPressed: topology.links.isEmpty ? null : _removeLastLink,
            child: const Text('احذف آخر وصلة'),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: AcademySelectField<String>(
            key: const ValueKey('from'),
            label: 'المرسل',
            icon: Icons.upload_outlined,
            value: from,
            options: {
              for (final node in topology.nodes.where((n) => n.kind == 'host'))
                node.id: node.name
            },
            onChanged: (value) => setState(() => from = value ?? from),
          )),
          const SizedBox(width: 8),
          Expanded(
              child: AcademySelectField<String>(
            key: const ValueKey('to'),
            label: 'المستقبل',
            icon: Icons.download_outlined,
            value: to,
            options: {
              for (final node in topology.nodes.where((n) => n.kind == 'host'))
                node.id: node.name
            },
            onChanged: (value) => setState(() => to = value ?? to),
          )),
        ]),
        const SizedBox(height: 12),
        Text('حجم الحزمة: $packetBytes بايت'),
        Wrap(spacing: 8, children: [
          for (final size in const [64, 512, 1500, 9000])
            ChoiceChip(
              label: Text('$size'),
              selected: packetBytes == size,
              onSelected: (_) => setState(() => packetBytes = size),
            ),
        ]),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('evaluate'),
          onPressed: from == to ? null : _evaluate,
          child: const Text('تقييم الحزمة'),
        ),
        const SizedBox(height: 12),
        if (v != null)
          AcademyCard(
            key: const ValueKey('verdict'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.reason, style: theme.textTheme.titleMedium),
                    if (v.delivered) ...[
                      Text(
                          'المسار: ${v.path.map((id) => _label(id)).join(' → ')}'),
                      Text('زمن تقديري: ${v.totalMs.toStringAsFixed(3)} ms'),
                    ],
                  ]),
            ),
          ),
      ]),
    );
  }
}
