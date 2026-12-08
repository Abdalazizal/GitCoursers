import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:convert';
import 'package:flutter/material.dart';

class OfficialSystemOrderScreen extends StatefulWidget {
  const OfficialSystemOrderScreen({super.key});

  @override
  State<OfficialSystemOrderScreen> createState() =>
      _OfficialSystemOrderScreenState();
}

class _OfficialSystemOrderScreenState extends State<OfficialSystemOrderScreen> {
  AssetBundle? _bundle;
  late Future<List<Map<String, dynamic>>> _systems;
  String _query = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (identical(bundle, _bundle)) return;
    _bundle = bundle;
    _systems = _load(bundle);
  }

  Future<List<Map<String, dynamic>>> _load(AssetBundle bundle) async {
    final text =
        await bundle.loadString('assets/data/official_system_order.json');
    return (jsonDecode(text) as List).cast<Map<String, dynamic>>();
  }

  String _searchText(String text) => text
      .trim()
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll(RegExp('[\u064B-\u065F\u0670]'), '');

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(title: const Text('ترتيب أنظمة الأكاديمية')),
        body: SafeArea(
            child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _systems,
          builder: (context, state) {
            if (state.hasError) {
              return const Center(
                  child: Text('تعذرت قراءة دليل أنظمة الأكاديمية.'));
            }
            final systems = state.data;
            if (systems == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final phases = systems.map((row) => row['phase']).toSet().length;
            final total = systems.fold<int>(
                0, (sum, row) => sum + (row['items'] as List).length);
            final matches = <Widget>[];
            for (final system in systems) {
              final name = system['title'] as String;
              final phase = system['phaseTitle'] as String;
              final all = (system['items'] as List).cast<String>();
              final matchGroup = _searchText('$name $phase').contains(_query);
              final items = all
                  .where((item) =>
                      matchGroup || _searchText(item).contains(_query))
                  .toList();
              if (items.isEmpty) continue;
              matches.add(ExpansionTile(
                key: ValueKey((system['id'], _query)),
                initiallyExpanded: _query.isNotEmpty,
                title: Text("${system['id']}. $name"),
                subtitle: Text(
                    "المرحلة ${system['phase']} · $phase · ${all.length} وظيفة"),
                children: [
                  for (final item in items)
                    ListTile(dense: true, title: Text(item))
                ],
              ));
            }
            return Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        '$phases مراحل · ${systems.length} نظامًا · $total وظيفة'),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        decoration: const InputDecoration(
                                            labelText:
                                                'ابحث باسم نظام أو وظيفة',
                                            prefixIcon: Icon(Icons.search)),
                                        onChanged: (text) => setState(
                                            () => _query = _searchText(text))),
                                  ])),
                          Expanded(
                              child: matches.isEmpty
                                  ? const Center(
                                      child: HorizonInlineEmpty(
                                          'لا توجد وظائف مطابقة.'))
                                  : ListView(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16),
                                      children: matches)),
                        ])));
          },
        )),
      );
}
