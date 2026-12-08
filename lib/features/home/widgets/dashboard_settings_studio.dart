import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_app_bar.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import '../../../app/widgets/academy_card.dart';
import 'package:flutter/material.dart';
import '../../../core/home/dashboard_settings.dart';

/// A draft-only, scroll-safe student settings editor. Saving is handled by
/// its parent; cancelling never touches the persisted LocalStore.
class DashboardSettingsStudio extends StatefulWidget {
  const DashboardSettingsStudio({super.key, required this.initial});
  final DashboardSettings initial;

  @override
  State<DashboardSettingsStudio> createState() =>
      _DashboardSettingsStudioState();
}

class _DashboardSettingsStudioState extends State<DashboardSettingsStudio> {
  late final TextEditingController _name;
  late final Map<String, TextEditingController> _numbers;
  late String _mode;
  late String _chart;
  late bool _phone, _lock, _goals;
  int _tab = 0;
  String? _validation;

  static const _fields = <String, (String, int, int, int, int)>{
    'maxTasksPerDay': ('الحد الأقصى لمهام اليوم', 1, 50, 1, 10),
    'dayBudgetSeconds': ('ميزانية اليوم بالثواني', 1, 43200, 1, 10800),
    'focusSeconds': ('جلسة التركيز بالثواني', 1, 3600, 1, 1500),
    'breakSeconds': ('الاستراحة بالثواني', 1, 1800, 1, 300),
    'studyStartHour': ('ساعة بدء الدراسة (0–22)', 0, 22, 1, 8),
    'studyEndHour': ('ساعة نهاية الدراسة (1–24)', 1, 24, 1, 22),
    'weakThreshold': ('حد التنبيه للمواد الضعيفة (%)', 40, 80, 5, 60),
  };

  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    _name = TextEditingController(text: s.name);
    _mode = s.mode;
    _chart = s.chartType;
    _phone = s.phonePreview;
    _lock = s.lockLayout;
    _goals = s.showGoals;
    _numbers = {
      'maxTasksPerDay': TextEditingController(text: '${s.maxTasksPerDay}'),
      'dayBudgetSeconds':
          TextEditingController(text: '${s.exactDayBudgetSeconds}'),
      'focusSeconds': TextEditingController(text: '${s.exactFocusSeconds}'),
      'breakSeconds': TextEditingController(text: '${s.exactBreakSeconds}'),
      'studyStartHour': TextEditingController(text: '${s.studyStartHour}'),
      'studyEndHour': TextEditingController(text: '${s.studyEndHour}'),
      'weakThreshold': TextEditingController(text: '${s.weakThreshold}'),
    };
  }

  @override
  void dispose() {
    _name.dispose();
    for (final c in _numbers.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? _value(String key) => int.tryParse(_numbers[key]!.text.trim());

  void _adjust(String key, int direction) {
    final info = _fields[key]!;
    final next = ((_value(key) ?? info.$5) + info.$4 * direction)
        .clamp(info.$2, info.$3)
        .toInt();
    setState(() {
      _numbers[key]!.text = '$next';
      _validation = null;
    });
  }

  void _save() {
    final validated = <String, int>{};
    for (final entry in _fields.entries) {
      final n = _value(entry.key);
      if (n == null || n < entry.value.$2 || n > entry.value.$3) {
        setState(() => _validation =
            'أدخل قيمة صحيحة لـ «${entry.value.$1}» بين ${entry.value.$2} و${entry.value.$3}.');
        return;
      }
      validated[entry.key] = n;
    }
    if (validated['studyStartHour']! >= validated['studyEndHour']!) {
      setState(() =>
          _validation = 'يجب أن تكون ساعة نهاية الدراسة بعد ساعة بدايتها.');
      return;
    }
    Navigator.of(context).pop(DashboardSettings(
      name: _name.text.trim(),
      mode: _mode,
      phonePreview: _phone,
      lockLayout: _lock,
      showGoals: _goals,
      chartType: _chart,
      dayBudgetMinutes: (validated['dayBudgetSeconds']! + 59) ~/ 60,
      maxTasksPerDay: validated['maxTasksPerDay']!,
      focusMinutes: (validated['focusSeconds']! + 59) ~/ 60,
      dayBudgetSeconds: validated['dayBudgetSeconds']!,
      focusSeconds: validated['focusSeconds']!,
      breakSeconds: validated['breakSeconds']!,
      breakMinutes: (validated['breakSeconds']! + 59) ~/ 60,
      studyStartHour: validated['studyStartHour']!,
      studyEndHour: validated['studyEndHour']!,
      weakThreshold: validated['weakThreshold']!,
    ));
  }

  void _reset() {
    const d = DashboardSettings(name: '', mode: 'normal');
    setState(() {
      _name.text = d.name;
      _mode = d.mode;
      _chart = d.chartType;
      _phone = d.phonePreview;
      _lock = d.lockLayout;
      _goals = d.showGoals;
      for (final key in _fields.keys) {
        _numbers[key]!.text = '${_fields[key]!.$5}';
      }
      _validation = null;
    });
  }

  Widget _number(String key) {
    final info = _fields[key]!;
    return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(info.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(children: [
            IconButton.filledTonal(
                tooltip: 'إنقاص ${info.$4}',
                onPressed: () => _adjust(key, -1),
                icon: const Icon(Icons.remove_rounded)),
            const SizedBox(width: 8),
            Expanded(
                child: TextField(
                    inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                    key: ValueKey('settings_$key'),
                    controller: _numbers[key],
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        filled: true,
                        fillColor:
                            Theme.of(context).colorScheme.surfaceContainerLow,
                        helperText:
                            'من ${info.$2} إلى ${info.$3} • خطوة ${info.$4}',
                        border: OutlineInputBorder(
                            borderRadius:
                                AcademyDesignMetrics.scaled(context, 13))),
                    onChanged: (_) => setState(() => _validation = null))),
            const SizedBox(width: 8),
            IconButton.filledTonal(
                tooltip: 'زيادة ${info.$4}',
                onPressed: () => _adjust(key, 1),
                icon: const Icon(Icons.add_rounded)),
          ]),
        ]));
  }

  Widget _controls() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
            controller: _name,
            maxLength: 40,
            decoration: const InputDecoration(
                labelText: 'الاسم في بطاقة الترحيب',
                prefixIcon: Icon(Icons.person_outline_rounded))),
        const SizedBox(height: 10),
        const Text('وضع لوحة الطالب',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in DashboardSettings.modes)
            ChoiceChip(
                label: Text(DashboardSettings.modeLabels[m] ?? m),
                selected: _mode == m,
                onSelected: (_) => setState(() => _mode = m)),
        ]),
        const Divider(height: 22),
        SwitchListTile.adaptive(
            title: const Text('معاينة عرض الهاتف'),
            subtitle: const Text('يُطبّق عرض الهاتف على لوحة الطالب بعد الحفظ'),
            value: _phone,
            onChanged: (v) => setState(() => _phone = v)),
        SwitchListTile.adaptive(
            title: const Text('قفل إعادة ترتيب العناصر'),
            value: _lock,
            onChanged: (v) => setState(() => _lock = v)),
        SwitchListTile.adaptive(
            title: const Text('عرض الأهداف التعليمية'),
            value: _goals,
            onChanged: (v) => setState(() => _goals = v)),
        const Divider(),
        const Text('نوع المخطط البياني',
            style: TextStyle(fontWeight: FontWeight.w700)),
        Wrap(spacing: 8, children: [
          ChoiceChip(
              label: const Text('أعمدة'),
              selected: _chart == 'bars',
              onSelected: (_) => setState(() => _chart = 'bars')),
          ChoiceChip(
              label: const Text('خطي'),
              selected: _chart == 'line',
              onSelected: (_) => setState(() => _chart = 'line')),
        ]),
        _number('weakThreshold'),
      ]);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 650;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AcademyAppBar(
              title: const Text('إعدادات لوحة الطالب'),
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary),
          body: SafeArea(
              child: Column(children: [
            Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.secondary
                ])),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final entry in const [
                    (0, Icons.tune_rounded, 'المظهر والإعدادات'),
                    (1, Icons.today_outlined, 'ميزانية اليوم'),
                    (2, Icons.timer_outlined, 'التركيز والوقت'),
                  ])
                    ChoiceChip(
                        avatar: Icon(entry.$2, size: 18),
                        label: Text(entry.$3),
                        selected: _tab == entry.$1,
                        onSelected: (_) => setState(() => _tab = entry.$1)),
                ])),
            Expanded(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 770),
                        child: ListView(
                            padding: EdgeInsets.all(narrow ? 12 : 22),
                            children: [
                              AcademyCard(
                                  elevation: 0,
                                  color: Theme.of(context).cardColor,
                                  child: Padding(
                                      padding: const EdgeInsets.all(18),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Text(
                                                [
                                                  'المظهر والإعدادات',
                                                  'ميزانية اليوم الدراسي',
                                                  'جلسات التركيز وساعات النشاط'
                                                ][_tab],
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleLarge),
                                            const SizedBox(height: 14),
                                            if (_tab == 0) _controls(),
                                            if (_tab == 1) ...[
                                              _number('dayBudgetSeconds'),
                                              _number('maxTasksPerDay'),
                                              const Text(
                                                  'يمكنك كتابة أي قيمة في الحدود الموضحة. تُطبّق على خطة اليوم بعد الحفظ.'),
                                            ],
                                            if (_tab == 2) ...[
                                              _number('focusSeconds'),
                                              _number('breakSeconds'),
                                              _number('studyStartHour'),
                                              _number('studyEndHour'),
                                            ],
                                          ]))),
                              if (_validation != null)
                                Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Text(_validation!,
                                        style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error))),
                            ])))),
            Container(
                padding: const EdgeInsets.all(12),
                color: Colors.white,
                child: HorizonFlow(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                          onPressed: _reset,
                          icon: const Icon(Icons.restart_alt_rounded),
                          label: const Text('استعادة الافتراضي')),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                          label: const Text('إلغاء')),
                      FilledButton.icon(
                          onPressed: _save,
                          icon: const Icon(Icons.check_circle_outline_rounded),
                          label: const Text('حفظ وتطبيق')),
                    ])),
          ]))),
    );
  }
}
