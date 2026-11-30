import 'horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../text_limits.dart';
import 'package:flutter/material.dart';
import 'academy_search_text.dart';

/// A bounded, lazily built selector for large academic datasets.
/// Selection stays with the caller; cancel never modifies the form.
class AcademySearchSelectDialog<T> extends StatefulWidget {
  const AcademySearchSelectDialog(
      {super.key, required this.label, required this.options, this.selected});
  final String label;
  final Map<T, String> options;
  final T? selected;
  @override
  State<AcademySearchSelectDialog<T>> createState() =>
      _AcademySearchSelectDialogState<T>();
}

class _AcademySearchSelectDialogState<T>
    extends State<AcademySearchSelectDialog<T>> {
  String query = '';
  late List<(MapEntry<T, String>, String)> _indexed;
  late List<MapEntry<T, String>> _matches;
  @override
  void initState() {
    super.initState();
    _index();
  }

  @override
  void didUpdateWidget(covariant AcademySearchSelectDialog<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.options, widget.options)) _index();
  }

  void _index() {
    _indexed = [
      for (final e in widget.options.entries)
        (e, AcademySearchText.normalize(e.value))
    ];
    _filter(query);
  }

  void _filter(String value) {
    query = value;
    final normalized = AcademySearchText.normalize(value);
    _matches = [
      for (final e in _indexed)
        if (AcademySearchText.matches(e.$2, normalized)) e.$1
    ];
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    return AlertDialog(
        title: Text(widget.label),
        content: SizedBox(
            width: 480,
            height: MediaQuery.sizeOf(context)
                    .height
                    .clamp(300.0, 680.0)
                    .toDouble() *
                .52,
            child: Column(children: [
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  autofocus: true,
                  onChanged: (value) => setState(() => _filter(value)),
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      labelText: 'بحث في الخيارات')),
              const SizedBox(height: 8),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('${matches.length} خيار')),
              const SizedBox(height: 4),
              Expanded(
                  child: matches.isEmpty
                      ? const Center(
                          child: HorizonInlineEmpty('لا توجد نتائج مطابقة'))
                      : ListView.builder(
                          itemCount: matches.length,
                          itemBuilder: (context, index) {
                            final item = matches[index];
                            final active = item.key == widget.selected;
                            return ListTile(
                                selected: active,
                                title: Text(item.value),
                                trailing: active
                                    ? const Icon(
                                        Icons.check_circle_outline_rounded)
                                    : null,
                                onTap: () => Navigator.pop(context, item.key));
                          })),
            ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'))
        ]);
  }
}
