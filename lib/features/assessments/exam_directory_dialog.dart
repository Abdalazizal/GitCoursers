import 'package:flutter/material.dart';

typedef ExamDirectoryRow = Map<String, dynamic>;

/// Browse one server query at a time, keeping its cursor separate from other queries.
class ExamDirectoryDialog extends StatefulWidget {
  const ExamDirectoryDialog(
      {super.key,
      required this.action,
      required this.title,
      required this.statusLabel,
      required this.errorLabel,
      required this.load});
  final String action, title;
  final String Function(dynamic) statusLabel;
  final String Function(Object) errorLabel;
  final Future<ExamDirectoryRow> Function(String? cursor) load;

  @override
  State<ExamDirectoryDialog> createState() => _ExamDirectoryDialogState();
}

class _ExamDirectoryDialogState extends State<ExamDirectoryDialog> {
  final _items = <String, ExamDirectoryRow>{};
  final _cursors = <String>{};
  String? _next, _error;
  bool _busy = false, _retryReset = false;

  @override
  void initState() {
    super.initState();
    _page(reset: true);
  }

  Future<void> _page({bool reset = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _retryReset = reset;
    });
    try {
      final result = await widget.load(reset ? null : _next);
      if (!mounted) return;
      final raw = result['items'];
      final next = result['nextCursor'];
      if (raw is! List ||
          (next != null && (next is! String || next.isEmpty)) ||
          (!reset && next != null && _cursors.contains(next))) {
        throw const FormatException('تعذرت قراءة صفحة الدليل.');
      }
      final page = <String, ExamDirectoryRow>{};
      for (final item in raw) {
        if (item is! Map ||
            item['id'] is! String ||
            (item['id'] as String).isEmpty) {
          throw const FormatException('السجل المستلم غير صالح.');
        }
        page[item['id'] as String] = Map<String, dynamic>.from(item);
      }
      setState(() {
        if (reset) {
          _items.clear();
          _cursors.clear();
        }
        _items.addAll(page);
        _next = next as String?;
        if (next != null) _cursors.add(next);
      });
    } catch (e) {
      if (mounted) setState(() => _error = widget.errorLabel(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _subtitle(ExamDirectoryRow row) {
    if (widget.action == 'attempts') {
      final appeal = row['appealStatus'];
      return [
        widget.statusLabel(row['status']),
        if (appeal != null)
          'اعتراض: ${appeal == 'submitted' ? 'بانتظار القرار' : widget.statusLabel(appeal)}',
      ].join(' • ');
    }
    final start = DateTime.tryParse('${row['startAt']}')?.toLocal();
    if (start == null) return row['title'] == null ? null : row['id'] as String;
    final strings = MaterialLocalizations.of(context);
    return '${strings.formatMediumDate(start)}، ${strings.formatTimeOfDay(TimeOfDay.fromDateTime(start))}';
  }

  Widget _item(ExamDirectoryRow row) {
    final subtitle = _subtitle(row);
    return ListTile(
        title: Text((row['title'] ?? row['id']).toString()),
        subtitle: subtitle == null ? null : Text(subtitle),
        onTap: () => Navigator.pop(context, row));
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
          title: Text(widget.title),
          content: SizedBox(
              width: 480,
              height: MediaQuery.sizeOf(context).height * .48,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null)
                      Text(_error!,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    Expanded(
                        child: ListView(children: [
                      if (_items.isEmpty && !_busy && _error == null)
                        Text(_next == null
                            ? 'لا توجد سجلات متاحة.'
                            : 'تتوفر صفحات أخرى للبحث عن سجلاتك.'),
                      for (final row in _items.values) _item(row),
                      if (_next != null && _error == null)
                        TextButton(
                            onPressed: _busy ? null : () => _page(),
                            child: const Text('عرض المزيد')),
                      if (_error != null)
                        TextButton(
                            onPressed:
                                _busy ? null : () => _page(reset: _retryReset),
                            child: const Text('إعادة المحاولة')),
                    ])),
                  ])),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => _page(reset: true),
                child: const Text('تحديث')),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إغلاق')),
          ]));
}
