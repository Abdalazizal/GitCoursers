import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:async';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_mountain_art.dart';
import '../../core/home/home_focus.dart';
import '../../core/home/home_hub.dart';
import '../../core/learning/study_plan.dart';
import '../../core/learning/study_planner.dart';
import '../../core/home/home_plan_coordinator.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// The time counter runs in foreground only; lifecycle interruptions pause it.
class HomeFocusScreen extends StatefulWidget {
  const HomeFocusScreen(
      {super.key,
      required this.store,
      this.suggestedTitle,
      this.suggestedTaskId,
      this.selectedSessionId});
  final LocalStore store;
  final String? suggestedTitle;
  final String? suggestedTaskId;

  /// Exact saved focus session requested by the activity journal.
  final String? selectedSessionId;
  @override
  State<HomeFocusScreen> createState() => _HomeFocusScreenState();
}

class _HomeFocusScreenState extends State<HomeFocusScreen>
    with WidgetsBindingObserver {
  List<Map<String, dynamic>> history = [];
  Map<String, dynamic>? active;
  Timer? tick;
  String? error;
  bool busy = false;
  bool pauseRequested = false;
  bool recoveredSession = false;
  bool finishing = false;
  int tickCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      history = widget.store.readRecords(HomeFocus.historyKey);
      final activeRecords = widget.store.readRecords(HomeFocus.activeKey);
      if (HomeFocus.validateHistory(history).isNotEmpty ||
          HomeFocus.validateActive(activeRecords).isNotEmpty) {
        throw const FormatException('invalid focus storage');
      }
      if (activeRecords.isNotEmpty) {
        // Do not treat background time as focused study after an app restart.
        recoveredSession = activeRecords.first['startedAt'] != null;
        active = HomeFocus.recover(activeRecords.first);
      }
    } catch (_) {
      error =
          'تعذر قراءة جلسات التركيز. لم تُحذف البيانات، وتم تعطيل التعديلات لحمايتها.';
    }
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && active?['startedAt'] != null) {
        setState(() {});
        tickCount++;
        if (tickCount >= 15 && !busy) {
          tickCount = 0;
          _checkpoint();
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (active?['startedAt'] != null) {
        if (busy) {
          pauseRequested = true;
        } else {
          _pause();
        }
      }
    }
  }

  @override
  void dispose() {
    // Navigating away should not silently count time spent on other screens.
    // Avoid setState or awaiting inside dispose.
    if (!finishing && active?['startedAt'] != null) {
      final parked = HomeFocus.paused(active!, DateTime.now());
      unawaited(widget.store.writeRecords(HomeFocus.activeKey, [parked]));
    }
    tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _persistActive(Map<String, dynamic>? next) async {
    if (busy || error != null) return;
    setState(() => busy = true);
    try {
      await widget.store
          .writeRecords(HomeFocus.activeKey, next == null ? [] : [next]);
      if (mounted) setState(() => active = next);
    } catch (e) {
      _toast('تعذر حفظ حالة المؤقت: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
      if (pauseRequested && active?['startedAt'] != null) {
        pauseRequested = false;
        await _pause();
      } else {
        pauseRequested = false;
      }
    }
  }

  Future<void> _checkpoint() async {
    if (active == null || active!['startedAt'] == null || busy) return;
    await _persistActive(HomeFocus.checkpoint(active!, DateTime.now()));
  }

  Future<void> _start() async {
    final title = TextEditingController(
        text: widget.suggestedTitle ?? 'جلسة دراسة مركزة');
    var taskId = widget.suggestedTaskId ?? '';
    var targetMinutes = 25;
    final durationText = TextEditingController(text: '25');
    final secondsText = TextEditingController(text: '0');
    List<Map<String, dynamic>> tasks = [];
    try {
      tasks = widget.store
          .readRecords(StudyPlan.key)
          .where((e) =>
              e['done'] != true && e['id'] is String && e['title'] is String)
          .toList();
    } catch (_) {
      _toast('تعذر قراءة مهام الخطة. يمكنك بدء جلسة مستقلة.');
    }
    final choices = tasks.take(40).toList();
    if (!choices.any((e) => e['id'] == taskId)) taskId = '';
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, durationText, secondsText],
              child: StatefulBuilder(
                  builder: (ctx, change) => AlertDialog(
                        title: Row(children: [
                          Icon(Icons.self_improvement_rounded,
                              color: Theme.of(ctx).colorScheme.primary),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('جلسة تركيز جديدة')),
                        ]),
                        content: SizedBox(
                            width: 460,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  TextField(
                                      controller: title,
                                      maxLength: 100,
                                      decoration: const InputDecoration(
                                          labelText: 'ماذا ستدرس؟')),
                                  const SizedBox(height: 10),
                                  AcademySelectField<String>(
                                      label: 'مهمة مرتبطة (اختياري)',
                                      icon: Icons.link_rounded,
                                      value: taskId,
                                      options: {
                                        '': 'جلسة مستقلة',
                                        for (final task in choices)
                                          task['id'] as String:
                                              task['title'] as String
                                      },
                                      onChanged: (value) =>
                                          change(() => taskId = value ?? '')),
                                  const SizedBox(height: 12),
                                  const Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text('مدة التركيز بالدقائق',
                                          style: TextStyle(
                                              fontWeight: FontWeight.w700))),
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    IconButton.filledTonal(
                                        tooltip: 'تقليل دقيقة واحدة',
                                        onPressed: () => change(() {
                                              targetMinutes = (int.tryParse(
                                                          durationText.text) ??
                                                      25) -
                                                  1;
                                              targetMinutes =
                                                  targetMinutes.clamp(1, 480);
                                              durationText.text =
                                                  '$targetMinutes';
                                            }),
                                        icon: const Icon(Icons.remove)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: TextField(
                                            inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                            controller: durationText,
                                            keyboardType: TextInputType.number,
                                            textAlign: TextAlign.center,
                                            decoration: const InputDecoration(
                                                border: OutlineInputBorder(),
                                                suffixText: 'دقيقة',
                                                helperText:
                                                    'من 1 إلى 480 دقيقة'))),
                                    const SizedBox(width: 8),
                                    IconButton.filledTonal(
                                        tooltip: 'زيادة دقيقة واحدة',
                                        onPressed: () => change(() {
                                              targetMinutes = (int.tryParse(
                                                          durationText.text) ??
                                                      25) +
                                                  1;
                                              targetMinutes =
                                                  targetMinutes.clamp(1, 480);
                                              durationText.text =
                                                  '$targetMinutes';
                                            }),
                                        icon: const Icon(Icons.add)),
                                  ]),
                                  const SizedBox(height: 10),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: secondsText,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                          labelText: 'ثوانٍ إضافية (0–59)',
                                          helperText:
                                              'ضبط دقيق لمدة جلسة التركيز')),
                                  const SizedBox(height: 10),
                                  Wrap(spacing: 7, runSpacing: 7, children: [
                                    for (final number in [
                                      1,
                                      5,
                                      12,
                                      20,
                                      25,
                                      45,
                                      60,
                                      90
                                    ])
                                      ChoiceChip(
                                          label: Text('$number دقيقة'),
                                          selected:
                                              durationText.text == '$number',
                                          onSelected: (_) => change(() {
                                                targetMinutes = number;
                                                durationText.text = '$number';
                                              }))
                                  ]),
                                  const SizedBox(height: 8),
                                  const Text(
                                      'المدة هدف إرشادي وليست إيقافاً تلقائياً. عند مغادرة التطبيق يتوقف احتساب الوقت.'),
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('بدء'))
                        ],
                      ))));
      if (!mounted || accepted != true) return;
      if (title.text.trim().isEmpty) {
        _toast('أدخل اسم الجلسة');
        return;
      }
      final requested = int.tryParse(durationText.text.trim());
      final extraSeconds = int.tryParse(secondsText.text.trim());
      if (requested == null ||
          requested < 0 ||
          requested > 480 ||
          extraSeconds == null ||
          extraSeconds < 0 ||
          extraSeconds > 59 ||
          requested * 60 + extraSeconds < 1 ||
          requested * 60 + extraSeconds > 28800) {
        _toast('المدة من ثانية واحدة إلى 8 ساعات؛ الثواني بين 0 و59');
        return;
      }
      targetMinutes = requested;
      final now = DateTime.now();
      await _persistActive({
        'id': 'focus_${now.microsecondsSinceEpoch}',
        'title': title.text.trim(),
        'taskId': taskId,
        'seconds': 0,
        'targetMinutes': (requested * 60 + extraSeconds + 59) ~/ 60,
        'targetSeconds': requested * 60 + extraSeconds,
        'startedAt': now.toUtc().toIso8601String(),
        'intervals': <Map<String, dynamic>>[],
      });
    } finally {
      title.dispose();
      durationText.dispose();
      secondsText.dispose();
    }
  }

  Future<void> _pause() async {
    if (active == null || active!['startedAt'] == null) return;
    await _persistActive(HomeFocus.paused(active!, DateTime.now()));
  }

  Future<void> _resume() async {
    if (active == null) return;
    await _persistActive(
        {...active!, 'startedAt': DateTime.now().toUtc().toIso8601String()});
  }

  Future<void> _finish() async {
    if (active == null || busy || error != null) return;
    final now = DateTime.now();
    Map<String, dynamic> record;
    try {
      record = HomeFocus.finish(active!, now);
    } catch (_) {
      _toast('ابدأ جلسة لمدة ثانية على الأقل قبل حفظها.');
      return;
    }
    setState(() {
      busy = true;
      finishing = true;
    });
    try {
      final rawHistory = widget.store.read(HomeFocus.historyKey);
      final rawActive = widget.store.read(HomeFocus.activeKey);
      final saved = widget.store.readRecords(HomeFocus.historyKey);
      final currentActive = widget.store.readRecords(HomeFocus.activeKey);
      if (HomeFocus.validateHistory(saved).isNotEmpty ||
          HomeFocus.validateActive(currentActive).isNotEmpty ||
          currentActive.isEmpty ||
          currentActive.single['id'] != record['id']) {
        throw StateError('تغيرت حالة الجلسة؛ حدّث الشاشة أولاً.');
      }
      final next = saved.any((r) => r['id'] == record['id'])
          ? saved
          : [...saved, record];
      if (HomeFocus.validateHistory(next).isNotEmpty) {
        throw const FormatException('invalid history');
      }
      // History and active checkpoint are committed as one guarded operation.
      await widget.store.writeRecordsBatch({
        HomeFocus.historyKey: next,
        HomeFocus.activeKey: <Map<String, dynamic>>[],
      }, expectedRaw: {
        HomeFocus.historyKey: rawHistory,
        HomeFocus.activeKey: rawActive,
      });
      history = next;
      active = null;
      if (mounted) setState(() {});
    } catch (e) {
      _toast('تعذر إنهاء الجلسة: ${describeError(e)}');
      return;
    } finally {
      finishing = false;
      if (mounted) setState(() => busy = false);
    }
    if (!mounted) return;
    final id = record['taskId']?.toString() ?? '';
    if (id.isEmpty) return;
    final markDone = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('هل أنجزت المهمة؟'),
                content: const Text(
                    'حفظ مدة جلسة التركيز لا يكمل المهمة تلقائياً. هل تريد اعتماد إنجازها الآن؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('ليس بعد')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('نعم، اكتملت'))
                ]));
    if (markDone != true) return;
    try {
      final plan = widget.store.readRecords(StudyPlan.key);
      if (StudyPlan.validate(plan).isNotEmpty) {
        throw const FormatException('invalid plan');
      }
      final updated = HomeHub.completeTask(plan, id, true, now);
      final sessions = widget.store.readRecords(StudyPlanner.sessionsKey);
      await HomePlanCoordinator.commit(
          store: widget.store,
          before: plan,
          after: updated,
          sessions: sessions);
      _toast('تم حفظ تقدم المهمة.');
    } catch (_) {
      _toast('حُفظت الجلسة، لكن لم تتغير المهمة بسبب مشكلة بيانات أو حفظ.');
    }
  }

  Future<void> _discard() async {
    if (active == null) return;
    final confirm = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إلغاء الجلسة؟'),
                content: const Text('لن تُضاف هذه الجلسة لسجل الوقت الفعلي.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('عودة')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إلغاء الجلسة'))
                ]));
    if (confirm == true) await _persistActive(null);
  }

  String _clock(int seconds) =>
      '${(seconds ~/ 3600).toString().padLeft(2, '0')}:'
      '${((seconds % 3600) ~/ 60).toString().padLeft(2, '0')}:'
      '${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final stats = HomeFocus.overview(history, DateTime.now());
    final seconds =
        active == null ? 0 : HomeFocus.elapsed(active!, DateTime.now());
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
        appBar: AcademyAppBar(title: const Text('استوديو التركيز الدراسي')),
        body: HorizonListView
            .children(padding: const EdgeInsets.all(18), children: [
          if (widget.selectedSessionId != null)
            Builder(builder: (context) {
              final matches = history
                  .where((r) => r['id'] == widget.selectedSessionId)
                  .toList();
              if (matches.length != 1) {
                return const HorizonNotice(
                    icon: Icons.link_off,
                    title: 'تعذر فتح جلسة التركيز المحددة',
                    body:
                        'الجلسة غير موجودة أو معرفها مكرر. لم يتم اختيار جلسة أخرى.');
              }
              final session = matches.single;
              final duration = session['seconds'];
              return Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('جلسة التركيز المحددة من سجل النشاط',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 8),
                            Text(session['title']?.toString() ?? 'جلسة تركيز'),
                            Text(
                                'البداية: ${session['startedAt'] ?? 'غير متاحة'}'),
                            Text(
                                'النهاية: ${session['endedAt'] ?? 'غير متاحة'}'),
                            Text(
                                'المدة المسجلة: ${duration is int ? _clock(duration) : 'غير متاحة'}'),
                            const Text(
                                'المدة المسجلة لا تثبت الحضور أو الإتقان.'),
                          ])));
            }),
          if (recoveredSession)
            HorizonNotice(
                icon: Icons.restore_outlined,
                title: 'جلسة سابقة مستعادة بوضع الإيقاف المؤقت',
                body: 'استعدنا آخر وقت محفوظ من فحص المؤقت الدوري. '
                    'لا يُحسب وقت إغلاق التطبيق أو العمل في الخلفية. اضغط استئناف عندما تعود للدراسة.'),
          if (error != null)
            MaterialBanner(
                content: Text(error!),
                leading: const Icon(Icons.warning_amber),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('رجوع'))
                ]),
          Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    scheme.primaryContainer,
                    scheme.tertiaryContainer
                  ]),
                  border:
                      Border.all(color: scheme.primary.withValues(alpha: .28)),
                  boxShadow: [
                    BoxShadow(
                        color: scheme.primary.withValues(alpha: .14),
                        blurRadius: 22,
                        offset: const Offset(0, 8))
                  ],
                  borderRadius: AcademyDesignMetrics.scaled(context, 25)),
              child: Stack(children: [
                const Positioned.fill(
                    child: IgnorePointer(
                        child: CustomPaint(
                            painter: HorizonMountainPainter(opacity: .10)))),
                Column(children: [
                  const Icon(Icons.timer_outlined, size: 48),
                  const SizedBox(height: 12),
                  Text(active?['title']?.toString() ?? 'ابدأ دراسة مركزة',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(_clock(seconds),
                      style: Theme.of(context)
                          .textTheme
                          .displayMedium
                          ?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontFeatures: const [
                            FontFeature.tabularFigures()
                          ])),
                  const SizedBox(height: 8),
                  if (active != null &&
                      HomeFocus.targetSeconds(active!) != null) ...[
                    Text(
                        'الهدف: ${_clock(HomeFocus.targetSeconds(active!)!)} · المتبقي: '
                        '${_clock((HomeFocus.targetSeconds(active!)! - seconds).clamp(0, 28800))}'),
                    const SizedBox(height: 7),
                    Semantics(
                        label: 'نسبة إنجاز هدف جلسة التركيز',
                        child: LinearProgressIndicator(
                            value: (seconds / HomeFocus.targetSeconds(active!)!)
                                .clamp(0.0, 1.0)
                                .toDouble(),
                            minHeight: 9)),
                    if (seconds >= HomeFocus.targetSeconds(active!)!)
                      const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                              'اكتمل الوقت المستهدف. يمكنك إنهاء الجلسة أو الاستمرار؛ لا يتم حفظها تلقائياً.')),
                  ],
                  Text(active == null
                      ? 'لا توجد جلسة نشطة'
                      : active!['startedAt'] == null
                          ? 'متوقفة مؤقتاً'
                          : 'يتم قياس وقت الدراسة الآن'),
                  const SizedBox(height: 16),
                  HorizonFlow(
                      spacing: 9,
                      runSpacing: 9,
                      alignment: WrapAlignment.center,
                      children: [
                        if (active == null)
                          FilledButton.icon(
                              onPressed: busy || error != null ? null : _start,
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('جلسة جديدة')),
                        if (active != null && active!['startedAt'] != null)
                          OutlinedButton.icon(
                              onPressed: busy ? null : _pause,
                              icon: const Icon(Icons.pause),
                              label: const Text('إيقاف مؤقت')),
                        if (active != null && active!['startedAt'] == null)
                          FilledButton.icon(
                              onPressed: busy ? null : _resume,
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('استئناف')),
                        if (active != null)
                          FilledButton.icon(
                              onPressed: busy ? null : _finish,
                              icon: const Icon(Icons.task_alt),
                              label: const Text('إنهاء وحفظ')),
                        if (active != null)
                          TextButton.icon(
                              onPressed: busy ? null : _discard,
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('إلغاء')),
                      ]),
                ])
              ])),
          const SizedBox(height: 16),
          HorizonFlow(spacing: 9, runSpacing: 9, children: [
            HorizonInfoChip(
                avatar: const Icon(Icons.today, size: 18),
                label: Text(
                    'الوقت المسجل اليوم: ${(stats['todaySeconds']! / 60).toStringAsFixed(1)} دقيقة')),
            HorizonInfoChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: Text(
                    'هذا الأسبوع: ${(stats['weekSeconds']! / 60).toStringAsFixed(1)} دقيقة')),
            HorizonInfoChip(
                avatar: const Icon(Icons.check, size: 18),
                label: Text('${history.length} جلسة محفوظة')),
          ]),
          const SizedBox(height: 16),
          if (history.isNotEmpty) ...[
            Text('نشاط الأسبوع',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...List.generate(7, (index) {
              final counts = HomeFocus.weeklySeconds(history, DateTime.now());
              const days = [
                'الاثنين',
                'الثلاثاء',
                'الأربعاء',
                'الخميس',
                'الجمعة',
                'السبت',
                'الأحد'
              ];
              final maxSeconds = counts.reduce((a, b) => a > b ? a : b);
              return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    SizedBox(
                        width: 66,
                        child: Text(days[index],
                            style: Theme.of(context).textTheme.bodySmall)),
                    Expanded(
                        child: LinearProgressIndicator(
                            value: maxSeconds == 0
                                ? 0
                                : counts[index] / maxSeconds)),
                    const SizedBox(width: 8),
                    SizedBox(
                        width: 64,
                        child: Text(
                            '${(counts[index] / 60).toStringAsFixed(1)} د',
                            textAlign: TextAlign.end)),
                  ]));
            }),
            const SizedBox(height: 16),
          ],
          Text('الجلسات السابقة',
              style: Theme.of(context).textTheme.titleLarge),
          if (history.isEmpty)
            HorizonEmptyState(
                icon: Icons.inbox_outlined, title: 'لا توجد جلسات محفوظة بعد.'),
          ...history.reversed.take(20).map((row) => HorizonListRow(
              leading: const Icon(Icons.timer),
              title: Text(row['title']?.toString() ?? 'جلسة'),
              subtitle: Text(HomeHub.localTimestamp(row['endedAt'])),
              trailing: Text(
                  '${((row['seconds'] as int) / 60).toStringAsFixed(1)} د'))),
          const SizedBox(height: 14),
          const Text(
              'يحتسب المؤقت وقت عمله أثناء استخدام التطبيق. الانتقال إلى الخلفية يوقفه لحماية دقة الأرقام. ليست هذه بيانات تثبت الإتقان.'),
        ]));
  }
}
