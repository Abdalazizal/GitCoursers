import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/text_limits.dart';
import '../../../app/widgets/horizon_datetime_control.dart';
import '../../../app/widgets/academy_card.dart';
import 'day_plan_design.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter/services.dart';
import '../../../app/widgets/horizon_mountain_art.dart';

/// A real study-plan task editor: only values supported by StudyPlan are
/// persisted (title, date, duration). The rest are visual affordances.
class PremiumTaskDraft {
  const PremiumTaskDraft(
      this.title, this.minutes, this.date, this.durationSeconds,
      {required this.priority, required this.notes, this.startAt});
  final String title;
  final int minutes;
  final DateTime date;
  final int durationSeconds;
  final String priority;
  final String notes;
  final DateTime? startAt;
}

class PremiumTaskDialog extends StatefulWidget {
  const PremiumTaskDialog(
      {super.key, required this.initialDate, this.initialTask});
  final Map<String, dynamic>? initialTask;
  final DateTime initialDate;

  @override
  State<PremiumTaskDialog> createState() => _PremiumTaskDialogState();
}

class _PremiumTaskDialogState extends State<PremiumTaskDialog> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _minutes = TextEditingController(text: '30');
  final _seconds = TextEditingController(text: '0');
  final _customDays = TextEditingController(text: '1');
  final _notes = TextEditingController();
  String _priority = 'normal';
  Timer? _timer;
  DateTime? _timerLastTick;
  int _remainingSeconds = 30 * 60;
  bool _timerRunning = false;
  late DateTime _day = widget.initialDate;
  DateTime? _startAt;

  @override
  void initState() {
    super.initState();
    final existing = widget.initialTask;
    if (existing != null) {
      _title.text = existing['title']?.toString() ?? '';
      final duration = existing['durationSeconds'] is int
          ? existing['durationSeconds'] as int
          : ((existing['minutes'] as int?) ?? 30) * 60;
      _minutes.text = (duration ~/ 60).toString();
      _seconds.text = (duration % 60).toString();
      _remainingSeconds = duration;
      _priority = existing['priority']?.toString() ?? 'normal';
      _notes.text = existing['notes']?.toString() ?? '';
      _startAt = DateTime.tryParse(existing['startAt']?.toString() ?? '');
    }
    _title.addListener(_redraw);
    _minutes.addListener(_redraw);
    _seconds.addListener(_redraw);
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _title.removeListener(_redraw);
    _timer?.cancel();
    _minutes.removeListener(_redraw);
    _seconds.removeListener(_redraw);
    _seconds.dispose();
    _notes.dispose();
    _customDays.dispose();
    _title.dispose();
    _minutes.dispose();
    super.dispose();
  }

  void _setMinutes(int value) {
    _minutes.text = value.clamp(0, 480).toString();
    setState(() {});
  }

  int get _totalSeconds =>
      (int.tryParse(_minutes.text) ?? 0) * 60 +
      (int.tryParse(_seconds.text) ?? 0);

  void _changeDate(int days) =>
      setState(() => _day = DateTime(_day.year, _day.month, _day.day + days));

  void _startPauseTimer() {
    if (_timerRunning) {
      _timer?.cancel();
      setState(() {
        _timerRunning = false;
        _timerLastTick = null;
      });
      return;
    }
    if (_remainingSeconds <= 0) _remainingSeconds = _totalSeconds;
    if (_remainingSeconds <= 0) return;
    _timerLastTick = DateTime.now();
    setState(() => _timerRunning = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        // Count actual elapsed wall-clock seconds, not timer callbacks.
        // Delayed browser callbacks must not make the preview run slowly.
        final now = DateTime.now();
        final elapsed = now.difference(_timerLastTick ?? now).inSeconds;
        if (elapsed > 0) {
          _remainingSeconds = (_remainingSeconds - elapsed).clamp(0, 28800);
          _timerLastTick =
              (_timerLastTick ?? now).add(Duration(seconds: elapsed));
        }
        if (_remainingSeconds == 0) {
          timer.cancel();
          _timerRunning = false;
          _timerLastTick = null;
        }
      });
    });
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(PremiumTaskDraft(
        _title.text.trim(),
        // The existing StudyPlan schema uses whole minutes (minimum 5).
        // Preserve the exact seconds separately in the draft for future consumers.
        ((_totalSeconds + 59) ~/ 60).clamp(1, 480),
        _day,
        _totalSeconds,
        priority: _priority,
        notes: _notes.text.trim(),
        startAt: _startAt == null
            ? null
            : DateTime(_day.year, _day.month, _day.day, _startAt!.hour,
                _startAt!.minute)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final narrow = MediaQuery.sizeOf(context).width < 540;
    return Dialog(
      insetPadding:
          EdgeInsets.symmetric(horizontal: narrow ? 10 : 28, vertical: 18),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: AcademyDesignMetrics.scaled(context, 26)),
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                  scheme.primary,
                  scheme.secondary,
                  scheme.tertiary,
                ])),
                child: Stack(children: [
                  const Positioned.fill(
                      child: IgnorePointer(
                          child: CustomPaint(
                              painter: HorizonMountainPainter(opacity: .17)))),
                  Row(children: [
                    Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .17),
                            borderRadius:
                                AcademyDesignMetrics.scaled(context, 14)),
                        child: const Icon(Icons.task_alt_rounded,
                            color: Colors.white, size: 28)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(
                              widget.initialTask == null
                                  ? 'مهمة دراسية جديدة'
                                  : 'تعديل المهمة الدراسية',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold)),
                          const Text(
                              'حدّد هدفك، واختر وقت الدراسة، ثم أضفه إلى خطتك',
                              maxLines: 3,
                              style:
                                  TextStyle(color: Colors.white, fontSize: 12))
                        ])),
                    IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white)),
                  ])
                ])),
            Flexible(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                        key: _form,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextFormField(
                                  controller: _title,
                                  autofocus: true,
                                  maxLength: 120,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                      labelText: 'عنوان المهمة',
                                      hintText:
                                          'مثال: مراجعة درس أساسيات الشبكات',
                                      prefixIcon: Icon(Icons.edit_note_rounded),
                                      border: OutlineInputBorder()),
                                  validator: (v) => (v?.trim().isEmpty ?? true)
                                      ? 'اكتب عنوان المهمة'
                                      : null),
                              const SizedBox(height: 7),
                              Wrap(spacing: 7, runSpacing: 7, children: [
                                for (final example in [
                                  'مراجعة درس',
                                  'حل تمارين',
                                  'إعداد ملخص'
                                ])
                                  ActionChip(
                                      avatar: const Icon(
                                          Icons.auto_awesome_rounded,
                                          size: 16),
                                      label: Text(example),
                                      onPressed: () {
                                        if (_title.text.trim().isEmpty) {
                                          _title.text = example;
                                        }
                                      }),
                              ]),
                              const SizedBox(height: 14),
                              Text('الأولوية',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 7),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                for (final entry in const [
                                  ('low', 'منخفضة'),
                                  ('normal', 'عادية'),
                                  ('high', 'مرتفعة'),
                                  ('urgent', 'عاجلة')
                                ])
                                  ChoiceChip(
                                      label: Text(entry.$2),
                                      selected: _priority == entry.$1,
                                      onSelected: (_) =>
                                          setState(() => _priority = entry.$1)),
                              ]),
                              const SizedBox(height: 10),
                              TextFormField(
                                  controller: _notes,
                                  maxLines: 3,
                                  maxLength: 1000,
                                  decoration: const InputDecoration(
                                      labelText: 'ملاحظات المهمة (اختياري)',
                                      hintText:
                                          'خطوات التنفيذ أو المراجع المطلوبة',
                                      prefixIcon: Icon(Icons.notes_rounded),
                                      border: OutlineInputBorder())),
                              const SizedBox(height: 14),
                              Text('المدة المخططة',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 9),
                              Row(children: [
                                IconButton.filledTonal(
                                    tooltip: 'تقليل 10 دقائق',
                                    onPressed: () => _setMinutes(
                                        (int.tryParse(_minutes.text) ?? 30) -
                                            10),
                                    icon: const Icon(Icons.remove)),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: TextFormField(
                                        controller: _minutes,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short),
                                          FilteringTextInputFormatter.digitsOnly
                                        ],
                                        textAlign: TextAlign.center,
                                        decoration: const InputDecoration(
                                            suffixText: 'دقيقة',
                                            labelText: 'الدقائق',
                                            border: OutlineInputBorder()),
                                        validator: (value) {
                                          final n =
                                              int.tryParse(value?.trim() ?? '');
                                          return n == null ||
                                                  n < 0 ||
                                                  n > 480 ||
                                                  _totalSeconds < 1 ||
                                                  _totalSeconds > 28800
                                              ? 'حدد مدة من ثانية إلى 8 ساعات'
                                              : null;
                                        })),
                                const SizedBox(width: 8),
                                IconButton.filledTonal(
                                    tooltip: 'زيادة 10 دقائق',
                                    onPressed: () => _setMinutes(
                                        (int.tryParse(_minutes.text) ?? 30) +
                                            10),
                                    icon: const Icon(Icons.add)),
                              ]),
                              const SizedBox(height: 8),
                              TextFormField(
                                  controller: _seconds,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short),
                                    FilteringTextInputFormatter.digitsOnly
                                  ],
                                  decoration: const InputDecoration(
                                      labelText: 'الثواني (0–59)',
                                      prefixIcon: Icon(Icons.timer_outlined),
                                      border: OutlineInputBorder()),
                                  validator: (value) {
                                    final n = int.tryParse(value?.trim() ?? '');
                                    return n == null || n < 0 || n > 59
                                        ? 'الثواني من 0 إلى 59'
                                        : null;
                                  }),
                              const SizedBox(height: 8),
                              Wrap(spacing: 8, runSpacing: 6, children: [
                                for (final n in [15, 25, 30, 45, 60, 90])
                                  ChoiceChip(
                                      label: Text('$n دقيقة'),
                                      selected: _minutes.text == '$n',
                                      onSelected: (_) => _setMinutes(n)),
                              ]),
                              const SizedBox(height: 16),
                              Text('مؤقت الدراسة',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 6),
                              Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                        '${(_remainingSeconds ~/ 3600).toString().padLeft(2, '0')}:'
                                        '${((_remainingSeconds ~/ 60) % 60).toString().padLeft(2, '0')}:'
                                        '${(_remainingSeconds % 60).toString().padLeft(2, '0')}',
                                        style: const TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.bold)),
                                    FilledButton.tonalIcon(
                                        onPressed: _startPauseTimer,
                                        icon: Icon(_timerRunning
                                            ? Icons.pause
                                            : Icons.play_arrow),
                                        label: Text(_timerRunning
                                            ? 'إيقاف مؤقت'
                                            : 'بدء')),
                                    OutlinedButton.icon(
                                        onPressed: () {
                                          _timer?.cancel();
                                          setState(() {
                                            _timerRunning = false;
                                            _timerLastTick = null;
                                            _remainingSeconds = _totalSeconds;
                                          });
                                        },
                                        icon: const Icon(Icons.restart_alt),
                                        label: const Text('إعادة ضبط')),
                                  ]),
                              const SizedBox(height: 8),
                              const Text(
                                  'هذه معاينة للمؤقت قبل الحفظ. بعد إضافة المهمة، افتح «مؤقت الدراسة» من بطاقتها ليبقى العد محفوظًا عند إغلاق النافذة أو التطبيق.',
                                  style: TextStyle(fontSize: 12)),
                              const SizedBox(height: 16),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                for (final option in [
                                  (0, 'اليوم'),
                                  (1, 'غدًا'),
                                  (7, 'بعد أسبوع')
                                ])
                                  ChoiceChip(
                                      label: Text(option.$2),
                                      selected: DateUtils.isSameDay(
                                          _day,
                                          DateTime.now()
                                              .add(Duration(days: option.$1))),
                                      onSelected: (_) => setState(() => _day =
                                          DateTime(
                                              DateTime.now().year,
                                              DateTime.now().month,
                                              DateTime.now().day + option.$1))),
                              ]),
                              const SizedBox(height: 10),
                              Text('تحكم متقدم بالتاريخ',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                ActionChip(
                                    label: const Text('اليوم'),
                                    onPressed: () =>
                                        setState(() => _day = DateTime.now())),
                                ActionChip(
                                    label: const Text('اليوم السابق'),
                                    onPressed: () => _changeDate(-1)),
                                ActionChip(
                                    label: const Text('اليوم التالي'),
                                    onPressed: () => _changeDate(1)),
                                ActionChip(
                                    label: const Text('أسبوع سابق'),
                                    onPressed: () => _changeDate(-7)),
                                ActionChip(
                                    label: const Text('أسبوع لاحق'),
                                    onPressed: () => _changeDate(7)),
                                ActionChip(
                                    label: const Text('شهر سابق'),
                                    onPressed: () => setState(() => _day =
                                        DateTime(_day.year, _day.month - 1,
                                            _day.day))),
                                ActionChip(
                                    label: const Text('شهر لاحق'),
                                    onPressed: () => setState(() => _day =
                                        DateTime(_day.year, _day.month + 1,
                                            _day.day))),
                              ]),
                              const SizedBox(height: 8),
                              Row(children: [
                                Expanded(
                                    child: TextField(
                                        controller: _customDays,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short),
                                          FilteringTextInputFormatter.digitsOnly
                                        ],
                                        decoration: const InputDecoration(
                                            labelText: 'عدد أيام مخصص',
                                            border: OutlineInputBorder()))),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                    onPressed: () => _changeDate(
                                        (int.tryParse(_customDays.text) ?? 1)
                                            .clamp(1, 3650)),
                                    child: const Text('بعد')),
                                const SizedBox(width: 5),
                                OutlinedButton(
                                    onPressed: () => _changeDate(
                                        -(int.tryParse(_customDays.text) ?? 1)
                                            .clamp(1, 3650)),
                                    child: const Text('قبل')),
                              ]),
                              const SizedBox(height: 8),
                              AcademyCard(
                                  color: scheme.primaryContainer
                                      .withValues(alpha: .4),
                                  child: ListTile(
                                      leading: const Icon(
                                          Icons.event_available_rounded),
                                      title: const Text('اليوم الدراسي'),
                                      subtitle: Text(
                                          '${_day.year}-${_day.month.toString().padLeft(2, '0')}-${_day.day.toString().padLeft(2, '0')}'),
                                      trailing: const Icon(
                                          Icons.keyboard_arrow_down_rounded),
                                      onTap: () async {
                                        final chosen =
                                            await DayPlanDesign.pickDate(
                                                context, _day);
                                        if (chosen != null && mounted) {
                                          setState(() => _day = chosen);
                                        }
                                      })),
                              const SizedBox(height: 12),
                              ListTile(
                                leading: const Icon(Icons.access_time_rounded),
                                title: const Text('موعد بدء المهمة (اختياري)'),
                                subtitle: Text(_startAt == null
                                    ? 'بدون ساعة محددة — اختر الوقت بنفسك'
                                    : '${_startAt!.hour.toString().padLeft(2, '0')}:${_startAt!.minute.toString().padLeft(2, '0')}'),
                                onTap: () async {
                                  final picked =
                                      await HorizonDateTimeControl.pick(context,
                                          initial: _startAt ??
                                              DateTime(_day.year, _day.month,
                                                  _day.day, 9));
                                  if (picked != null && mounted) {
                                    setState(() {
                                      _day = DateTime(picked.year, picked.month,
                                          picked.day);
                                      _startAt = picked;
                                    });
                                  }
                                },
                                trailing: _startAt == null
                                    ? const Icon(Icons.edit_calendar_outlined)
                                    : IconButton(
                                        tooltip: 'إزالة وقت البداية',
                                        icon: const Icon(Icons.close),
                                        onPressed: () =>
                                            setState(() => _startAt = null)),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                      gradient: LinearGradient(colors: [
                                        scheme.primary.withValues(alpha: .12),
                                        scheme.secondary.withValues(alpha: .10)
                                      ]),
                                      borderRadius: AcademyDesignMetrics.scaled(
                                          context, 17),
                                      border: Border.all(
                                          color: scheme.primary
                                              .withValues(alpha: .22))),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(children: [
                                          Icon(Icons.visibility_rounded,
                                              color: scheme.primary),
                                          const SizedBox(width: 8),
                                          // Expanded: overflowed by 112px
                                          // on a 360px-wide phone.
                                          const Expanded(
                                              child: Text(
                                                  'معاينة المهمة قبل الإضافة',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800)))
                                        ]),
                                        const SizedBox(height: 8),
                                        Text(
                                            _title.text.trim().isEmpty
                                                ? 'عنوان المهمة سيظهر هنا'
                                                : _title.text.trim(),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                        const SizedBox(height: 5),
                                        Text(
                                            '${_minutes.text.isEmpty ? '0' : _minutes.text} دقيقة و${_seconds.text.isEmpty ? '0' : _seconds.text} ثانية • '
                                            '${_day.year}/${_day.month}/${_day.day}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall),
                                      ])),
                              const SizedBox(height: 8),
                              const Text(
                                  'تُحفظ المهمة فعليًا في الخطة. يمكنك تغيير موعدها بعد الإضافة.',
                                  style: TextStyle(fontSize: 12)),
                            ])))),
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: LayoutBuilder(builder: (context, bounds) {
                  final cancel = OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('إلغاء'));
                  final add = FilledButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('إضافة المهمة'));
                  if (bounds.maxWidth < 310) {
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [add, const SizedBox(height: 8), cancel]);
                  }
                  return Row(children: [
                    Expanded(child: cancel),
                    const SizedBox(width: 12),
                    Expanded(child: add)
                  ]);
                })),
          ])),
    );
  }
}
