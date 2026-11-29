import 'package:flutter/material.dart';
import '../../../core/cloud/studio_cloud_metrics.dart';

class StudioCloudMetricTile extends StatefulWidget {
  const StudioCloudMetricTile({super.key, required this.source});
  final String source;
  @override
  State<StudioCloudMetricTile> createState() => _StudioCloudMetricTileState();
}

class _StudioCloudMetricTileState extends State<StudioCloudMetricTile> {
  Stream<StudioCloudMetricValue?>? _stream;
  String? _error;
  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void didUpdateWidget(covariant StudioCloudMetricTile old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _connect();
  }

  void _connect() {
    try {
      _stream = StudioCloudMetrics().watch(widget.source);
      _error = null;
    } catch (_) {
      _stream = null;
      _error = 'يلزم حساب موثق ومصدر مرخص';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Text(_error!, textDirection: TextDirection.rtl);
    return StreamBuilder<StudioCloudMetricValue?>(
        stream: _stream,
        builder: (ctx, snapshot) {
          if (snapshot.hasError) {
            return const Text('تعذر قراءة المؤشر: تحقق من الصلاحيات والاتصال');
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          final result = snapshot.data;
          if (result == null) {
            return const Text('المؤشر غير متاح أو يحتاج تحديثًا من الخادم');
          }
          return Semantics(
              label: 'مؤشر مؤسسي مُحدّث',
              child: Text('${result.value}',
                  style: Theme.of(context).textTheme.headlineMedium));
        });
  }
}
