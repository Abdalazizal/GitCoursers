import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_card.dart';
import 'package:flutter/material.dart';
import '../../core/labs/py_trace.dart';

/// Step-by-step trace of a small Python subset (see [PyTrace] for what is supported).
/// Runs only inside the app: no external code, and the code is not saved here.
class PythonTraceScreen extends StatefulWidget {
  const PythonTraceScreen({super.key, this.initialCode = ''});

  final String initialCode;

  @override
  State<PythonTraceScreen> createState() => _PythonTraceScreenState();
}

class _PythonTraceScreenState extends State<PythonTraceScreen> {
  static const int _maxChars = PyTrace.maxCodeChars;

  late final TextEditingController _controller =
      TextEditingController(text: widget.initialCode);
  PyTraceResult? _result;
  String _ranCode = '';
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _run() {
    final code = _controller.text;
    final result = PyTrace.run(code);
    setState(() {
      _result = result;
      _ranCode = code;
      _index = 0;
    });
  }

  void _go(int to) {
    final r = _result;
    if (r == null || r.steps.isEmpty) return;
    setState(() => _index = to.clamp(0, r.steps.length - 1).toInt());
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('تتبّع الكود خطوة بخطوة')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
              'مفسّر Python فرعي داخل التطبيق. لا يُشغَّل أي كود خارجي، ولا يُحفظ الكود هنا.'),
          const SizedBox(height: 4),
          const Text(
              'مدعوم: الإسناد، print، if و elif و else، while، for في range، '
              'الأعداد والنصوص والقيم المنطقية، و + - * // % والمقارنات. '
              'غير مدعوم: الدوال والقوائم والقواميس والاستيراد.'),
          const SizedBox(height: 4),
          Text(
              'الحدود: ${PyTrace.maxCodeChars} حرف للكود، و${PyTrace.defaultMaxSteps} خطوة لكل تشغيل.'),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLines: null,
            minLines: 6,
            maxLength: _maxChars,
            keyboardType: TextInputType.multiline,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: const InputDecoration(
              labelText: 'الكود (Python)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _run, child: const Text('تشغيل التتبّع')),
          const SizedBox(height: 16),
          if (result != null) ..._resultViews(result),
        ],
      ),
    );
  }

  List<Widget> _resultViews(PyTraceResult r) {
    final scheme = Theme.of(context).colorScheme;
    final widgets = <Widget>[];

    if (r.error != null) {
      widgets.add(AcademyCard(
        key: const ValueKey('error'),
        color: scheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text('السطر ${r.errorLine ?? '-'}: ${r.error}'),
        ),
      ));
      widgets.add(const SizedBox(height: 12));
    }

    if (r.steps.isEmpty) {
      widgets.add(const Text('لم يُنفَّذ أي سطر.'));
      return widgets;
    }

    final step = r.steps[_index];
    final lines = _ranCode.split('\n');
    final isLast = _index == r.steps.length - 1;

    widgets.addAll([
      Text('الخطوة ${_index + 1} من ${r.steps.length}',
          key: const ValueKey('step_counter')),
      const SizedBox(height: 8),
      Row(children: [
        OutlinedButton(
          key: const ValueKey('prev'),
          onPressed: _index > 0 ? () => _go(_index - 1) : null,
          child: const Text('السابق'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          key: const ValueKey('next'),
          onPressed: isLast ? null : () => _go(_index + 1),
          child: const Text('التالي'),
        ),
      ]),
      const SizedBox(height: 12),
      const Text('الكود (السطر الحالي مميّز)'),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        color: scheme.surfaceContainerHighest,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < lines.length; i++)
              Container(
                key: ValueKey('code_${i + 1}'),
                width: double.infinity,
                color: i + 1 == step.line ? scheme.primaryContainer : null,
                child: Text(
                  '${(i + 1).toString().padLeft(2)}  ${lines[i]}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      const Text('الذاكرة: المتغيرات بعد هذه الخطوة'),
      if (step.vars.isEmpty) const HorizonInlineEmpty('لا توجد متغيرات بعد.'),
      for (final e in step.vars.entries)
        ListTile(
          key: ValueKey('var_${e.key}'),
          dense: true,
          title: Text(e.key, textDirection: TextDirection.ltr),
          trailing: Text(
            '${PyTrace.display(e.value)}  (${PyTrace.typeLabel(e.value)})',
            textDirection: TextDirection.ltr,
          ),
        ),
      const SizedBox(height: 12),
      const Text('المخرجات حتى هذه الخطوة'),
      Text(
        step.output.isEmpty ? '(لا مخرجات بعد)' : step.output,
        key: const ValueKey('output'),
        textDirection: TextDirection.ltr,
        style: const TextStyle(fontFamily: 'monospace'),
      ),
    ]);

    if (isLast && r.ok) {
      widgets.addAll([
        const SizedBox(height: 12),
        const Text('انتهى التنفيذ بنجاح.', key: ValueKey('finished')),
      ]);
    }
    return widgets;
  }
}
