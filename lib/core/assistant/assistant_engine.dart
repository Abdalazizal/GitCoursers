import 'dart:convert';
import 'dart:math' as math;

import '../ai/intent_model.dart';
import '../calendar/academic_calendar.dart';
import '../calendar/calendar_reminder_rules.dart';
import '../catalog/catalog_search.dart';
import '../home/home_focus.dart';
import '../home/home_goals.dart';
import '../home/home_hub.dart';
import '../home/home_plan_coordinator.dart';
import '../home/home_task_actions.dart';
import '../knowledge/knowledge_studio.dart';
import '../learning/day_plan_schedule.dart';
import '../learning/study_duration.dart';
import '../learning/study_plan.dart';
import '../learning/study_planner.dart';
import '../storage/plan_storage.dart';
import 'arabic_command_parser.dart';
import 'assistant_command.dart';

/// Screens the assistant can offer after an answer.
enum AssistantView { none, tasks, calendar, notes, goals, focus, appearance }

class AssistantField {
  const AssistantField(this.label, this.value);
  final String label;
  final String value;
}

/// A change prepared from a command and shown to the user before saving.
/// Nothing is written until [AssistantEngine.commit] is called with it.
class AssistantChange {
  AssistantChange({
    required this.summary,
    required this.fields,
    required this.before,
    required this.after,
    required this.expectedRaw,
    required this.view,
    required this.doneText,
    required this.command,
    this.plan = false,
    this.warnings = const [],
    this.editable = const {},
    this.calendarChanged = false,
  });

  final String summary;
  final List<AssistantField> fields;
  final Map<String, List<Map<String, dynamic>>> before;
  final Map<String, List<Map<String, dynamic>>> after;
  final Map<String, String?> expectedRaw;
  final AssistantView view;
  final String doneText;
  final AssistantCommand command;

  /// Study-plan edits use HomePlanCoordinator, so linked calendar sessions
  /// and the home activity journal stay consistent.
  final bool plan;
  final List<String> warnings;

  /// Which details the confirmation card lets the user change: date, time,
  /// duration.
  final Set<String> editable;

  /// Phone reminders must be rescheduled after saving.
  final bool calendarChanged;
}

class AssistantChoice {
  const AssistantChoice(this.label, this.command, {this.subtitle = ''});
  final String label;
  final String subtitle;
  final AssistantCommand command;
}

class AssistantHit {
  const AssistantHit(this.title, this.subtitle, this.view, {this.id});
  final String title;
  final String subtitle;
  final AssistantView view;
  final String? id;
}

class AssistantFocusRequest {
  const AssistantFocusRequest(
      {required this.title,
      required this.minutes,
      this.taskId,
      this.resume = false});
  final String title;
  final int minutes;
  final String? taskId;

  /// A session is already running: open it instead of starting another.
  final bool resume;
}

class AssistantReply {
  const AssistantReply(
    this.text, {
    this.lines = const [],
    this.change,
    this.choices = const [],
    this.destinations = const [],
    this.hits = const [],
    this.view = AssistantView.none,
    this.suggestions = const [],
    this.focus,
    this.themeMode,
    this.textStep = 0,
    this.undo = false,
    this.openNow,
    this.openView = false,
    this.error = false,
  });

  final String text;
  final List<String> lines;
  final AssistantChange? change;
  final List<AssistantChoice> choices;
  final List<CatalogMatch> destinations;
  final List<AssistantHit> hits;
  final AssistantView view;
  final List<String> suggestions;
  final AssistantFocusRequest? focus;
  final String? themeMode;
  final int textStep;
  final bool undo;

  /// A single clear destination: open it right away.
  final CatalogMatch? openNow;

  /// Open [view] right away (the user asked for that screen).
  final bool openView;
  final bool error;
}

class AssistantReceipt {
  AssistantReceipt(this.change, this.writtenRaw);
  final AssistantChange change;
  final Map<String, String?> writtenRaw;
}

class _Blocked implements Exception {
  const _Blocked(this.message);
  final String message;
}

/// Arabic dates, times and durations for answers.
class AssistantFormat {
  const AssistantFormat._();
  static const weekdays = [
    'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد' //
  ];
  static const months = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', //
    'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
  ];

  static String day(DateTime d, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
    final name =
        '${weekdays[d.weekday - 1]} ${d.day} ${months[d.month - 1]}${d.year != now.year ? ' ${d.year}' : ''}';
    return switch (diff) {
      0 => 'اليوم، $name',
      1 => 'غدًا، $name',
      2 => 'بعد غد، $name',
      -1 => 'أمس، $name',
      _ => name,
    };
  }

  static String time(int minuteOfDay) {
    final h = minuteOfDay ~/ 60;
    final m = minuteOfDay % 60;
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'ص' : 'م'}';
  }

  static String clock(DateTime t) => time(t.hour * 60 + t.minute);

  static String minutes(int total) {
    String mins(int n) => n == 1
        ? 'دقيقة'
        : n == 2
            ? 'دقيقتان'
            : n <= 10
                ? '$n دقائق'
                : '$n دقيقة';
    if (total < 60) return mins(total);
    final h = total ~/ 60;
    final m = total % 60;
    final hours = h == 1
        ? 'ساعة'
        : h == 2
            ? 'ساعتان'
            : h <= 10
                ? '$h ساعات'
                : '$h ساعة';
    if (m == 0) return hours;
    if (m == 30) return '$hours ونصف';
    if (m == 15) return '$hours وربع';
    return '$hours و${mins(m)}';
  }

  static String count(int n, String one, String two, String few, String many) =>
      n == 0
          ? 'لا $many'
          : n == 1
              ? one
              : n == 2
                  ? two
                  : n <= 10
                      ? '$n $few'
                      : '$n $many';
  static String tasks(int n) =>
      count(n, 'مهمة واحدة', 'مهمتان', 'مهام', 'مهمة');
  static String events(int n) =>
      count(n, 'موعد واحد', 'موعدان', 'مواعيد', 'موعدًا');
}

/// The on-device assistant: turns an Arabic sentence into an answer or a
/// prepared change over the user's own local data (plan, calendar, notes,
/// goals). Every write is shown for confirmation first, checked against the
/// stored revision when saved, and can be undone. Grades, permissions and
/// accounts are outside its reach by design.
class AssistantEngine {
  AssistantEngine(
      {required this.store,
      this.sections = const [],
      this.model,
      DateTime Function()? clock})
      : clock = clock ?? DateTime.now;

  final PlanStorage store;
  List<Map<String, dynamic>> sections;
  IntentModel? model;
  final DateTime Function() clock;
  int _serial = 0;

  DateTime get _now => clock();
  DateTime get _today => DateTime(_now.year, _now.month, _now.day);
  String _id(String prefix) =>
      '${prefix}_${_now.microsecondsSinceEpoch}_${_serial++}';

  static const examples = [
    'ماذا عندي اليوم؟',
    'أضف مهمة مراجعة الشبكات بكرة 45 دقيقة',
    'عندي اختبار الرياضيات الأحد الساعة 10 صباحًا وذكرني قبلها بساعة',
    'أنجزت مهمة مراجعة الشبكات',
    'أجّل مهمة الفيزياء إلى الخميس',
    'اكتب ملاحظة: أهم نقاط الدرس اليوم...',
    'ابدأ جلسة تركيز 25 دقيقة',
    'هدفي إنجاز 20 مهمة هذا الشهر',
    'ابحث عن الشبكات',
    'افتح المكتبة',
    'فعّل الوضع الليلي',
  ];

  AssistantReply respond(String text) =>
      respondTo(ArabicCommandParser.parse(text, now: _now));

  AssistantReply respondTo(AssistantCommand c) {
    try {
      return switch (c.intent) {
        AssistantIntent.help => help(),
        AssistantIntent.undo => const AssistantReply('', undo: true),
        AssistantIntent.briefing => briefing(c.period),
        AssistantIntent.addTask => _addTask(c),
        AssistantIntent.completeTask => _completeTask(c),
        AssistantIntent.postponeTask => _postponeTask(c),
        AssistantIntent.deleteTask => _deleteTask(c),
        AssistantIntent.addEvent => _addEvent(c),
        AssistantIntent.moveEvent => _moveEvent(c),
        AssistantIntent.cancelEvent => _cancelEvent(c),
        AssistantIntent.addNote => _addNote(c),
        AssistantIntent.addGoal => _addGoal(c),
        AssistantIntent.startFocus => _focus(c),
        AssistantIntent.search => _search(c.title),
        AssistantIntent.navigate => _navigate(c.title),
        AssistantIntent.setTheme => AssistantReply(
            switch (c.themeMode) {
              'dark' => 'فعّلت الوضع الليلي.',
              'light' => 'فعّلت الوضع النهاري.',
              _ => 'أصبح المظهر يتبع إعداد الجهاز.',
            },
            themeMode: c.themeMode,
            view: AssistantView.appearance),
        AssistantIntent.textSize => AssistantReply(
            c.textStep > 0 ? 'كبّرت الخط درجة.' : 'صغّرت الخط درجة.',
            textStep: c.textStep,
            view: AssistantView.appearance),
        AssistantIntent.restricted => _restricted(c),
        AssistantIntent.unknown => _unknown(c.text),
      };
    } on _Blocked catch (e) {
      return AssistantReply(e.message, error: true);
    } on FormatException catch (e) {
      return AssistantReply('لم أنفّذ الطلب: ${e.message}', error: true);
    } catch (e) {
      return AssistantReply('تعذّر تجهيز الطلب؛ لم يتغيّر شيء. ($e)',
          error: true);
    }
  }

  // ---------------------------------------------------------------- reading
  List<Map<String, dynamic>> _records(String key, String label,
      List<String> Function(List<Map<String, dynamic>>) validate) {
    final List<Map<String, dynamic>> rows;
    try {
      rows = store.readRecords(key);
    } catch (_) {
      throw _Blocked(
          'تعذّرت قراءة $label؛ لم أغيّر شيئًا. افتح الشاشة الخاصة بها لمراجعتها.');
    }
    final errors = validate(rows);
    if (errors.isNotEmpty) {
      throw _Blocked(
          '$label فيها بيانات غير صالحة (${errors.first})؛ لم أغيّر شيئًا. أصلحها من شاشتها أولًا.');
    }
    return rows;
  }

  List<Map<String, dynamic>> _plan() =>
      _records(StudyPlan.key, 'خطة الدراسة', StudyPlan.validate);
  List<Map<String, dynamic>> _sessions() {
    try {
      return store.readRecords(StudyPlanner.sessionsKey);
    } catch (_) {
      throw const _Blocked('تعذّرت قراءة جلسات التقويم المرتبطة بالخطة.');
    }
  }

  List<Map<String, dynamic>> _calendar() =>
      _records(AcademicCalendar.key, 'التقويم', AcademicCalendar.validate);
  List<Map<String, dynamic>> _notes() =>
      _records(KnowledgeStudio.key, 'الملاحظات', KnowledgeStudio.validate);
  List<Map<String, dynamic>> _goals() =>
      _records(HomeGoals.key, 'الأهداف', HomeGoals.validate);

  // --------------------------------------------------------------- matching
  static String _stem(String w) {
    for (final p in const ['وال', 'بال', 'فال', 'كال', 'لل', 'ال']) {
      if (w.startsWith(p) && w.length > p.length + 1) {
        return w.substring(p.length);
      }
    }
    return w;
  }

  static Set<String> _words(String s) => ArabicCommandParser.normalize(s)
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.length > 1)
      .map(_stem)
      .toSet();

  /// 0..1: how well [query] names [title].
  static double similarity(String query, String title) {
    final nq = ArabicCommandParser.normalize(query).trim();
    final nt = ArabicCommandParser.normalize(title).trim();
    if (nq.isEmpty || nt.isEmpty) return 0;
    if (nq == nt) return 1;
    final q = _words(query);
    final t = _words(title);
    if (q.isEmpty || t.isEmpty) return 0;
    var score = q.where(t.contains).length / q.length;
    if (nt.contains(nq)) score = math.max(score, .95);
    return score;
  }

  /// Best matches first; nearest day breaks ties.
  List<Map<String, dynamic>> _match(List<Map<String, dynamic>> rows,
      String query, String Function(Map<String, dynamic>) titleOf,
      {DateTime? Function(Map<String, dynamic>)? dateOf}) {
    final scored = <(Map<String, dynamic>, double)>[];
    for (final row in rows) {
      final s = similarity(query, titleOf(row));
      if (s >= .5) scored.add((row, s));
    }
    int distance(Map<String, dynamic> row) {
      final d = dateOf?.call(row);
      return d == null ? 99999 : d.difference(_today).inDays.abs();
    }

    scored.sort((a, b) {
      final c = b.$2.compareTo(a.$2);
      return c != 0 ? c : distance(a.$1).compareTo(distance(b.$1));
    });
    if (scored.length > 1 && scored[0].$2 - scored[1].$2 >= .2) {
      return [scored.first.$1];
    }
    final top = scored.isEmpty ? 0.0 : scored.first.$2;
    return [
      for (final s in scored)
        if (top - s.$2 < .2) s.$1
    ];
  }

  DateTime? _taskDay(Map<String, dynamic> t) => HomeHub.validDate(t['date']);
  String _taskLine(Map<String, dynamic> t) {
    final d = _taskDay(t);
    final start = DayPlanSchedule.start(t);
    return [
      if (d != null) AssistantFormat.day(d, _now),
      if (start != null) AssistantFormat.clock(start),
      AssistantFormat.minutes(
          StudyDuration.roundedMinutes(StudyDuration.seconds(t)).clamp(1, 480)),
    ].join(' • ');
  }

  // ------------------------------------------------------------------ tasks
  AssistantReply _addTask(AssistantCommand c) {
    if (c.title.trim().isEmpty) {
      return const AssistantReply('ما اسم المهمة؟',
          suggestions: ['أضف مهمة مراجعة الشبكات بكرة 45 دقيقة']);
    }
    final plan = _plan();
    final sessions = _sessions();
    final date = c.date ??
        (c.minuteOfDay != null && c.minuteOfDay! < _now.hour * 60 + _now.minute
            ? _today.add(const Duration(days: 1))
            : _today);
    final warnings = <String>[];
    var minutes = c.durationMinutes ?? 30;
    if (minutes > 480) {
      warnings.add('أقصى مدة لمهمة واحدة 8 ساعات؛ قسّمها إلى مهام أصغر.');
      minutes = 480;
    }
    final title =
        c.title.length > 120 ? c.title.substring(0, 120) : c.title.trim();
    final next = HomeHub.createQuickTask(plan, title, date, minutes,
        id: _id('assistant'));
    next.last['source'] = 'assistant';
    if (c.minuteOfDay != null) {
      next.last['startAt'] = DayPlanSchedule.encode(DateTime(date.year,
          date.month, date.day, c.minuteOfDay! ~/ 60, c.minuteOfDay! % 60));
    }
    if (c.priority != null) next.last['priority'] = c.priority;
    final errors = StudyPlan.validate(next);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    if (date.isBefore(_today)) warnings.add('اليوم المختار مضى.');
    final key = HomeHub.day(date);
    if (plan.any((t) =>
        t['date'] == key &&
        t['done'] != true &&
        similarity(title, t['title']?.toString() ?? '') == 1)) {
      warnings.add('لديك مهمة بالاسم نفسه في اليوم نفسه.');
    }
    final load = plan
            .where((t) => t['date'] == key)
            .fold<int>(0, (s, t) => s + StudyDuration.seconds(t)) ~/
        60;
    if (load + minutes > 480) {
      warnings.add(
          'سيصبح مجموع مهام هذا اليوم ${AssistantFormat.minutes(load + minutes)}؛ قد يكون كثيرًا.');
    }
    return AssistantReply('سأضيف هذه المهمة إلى خطتك:',
        change: AssistantChange(
          summary: 'مهمة جديدة',
          fields: [
            AssistantField('المهمة', title),
            AssistantField('اليوم', AssistantFormat.day(date, _now)),
            if (c.minuteOfDay != null)
              AssistantField('الوقت', AssistantFormat.time(c.minuteOfDay!)),
            AssistantField('المدة', AssistantFormat.minutes(minutes)),
            if (c.priority != null)
              AssistantField(
                  'الأولوية', c.priority == 'urgent' ? 'عاجلة' : 'عالية'),
          ],
          before: {StudyPlan.key: plan, StudyPlanner.sessionsKey: sessions},
          after: {StudyPlan.key: next},
          expectedRaw: const {},
          plan: true,
          view: AssistantView.tasks,
          doneText: 'أضفت «$title» إلى خطتك.',
          command: c,
          warnings: warnings,
          editable: const {'date', 'time', 'duration'},
        ));
  }

  List<AssistantChoice> _taskChoices(
          List<Map<String, dynamic>> rows, AssistantCommand c) =>
      [
        for (final t in rows.take(6))
          AssistantChoice(
              t['title'].toString(), c.copyWith(targetId: t['id'].toString()),
              subtitle: _taskLine(t))
      ];

  /// The one task [c] is about, or a reply asking which one.
  (Map<String, dynamic>?, AssistantReply?) _pickTask(
      List<Map<String, dynamic>> plan, AssistantCommand c,
      {required bool undoneOnly, required String verb}) {
    final pool = [
      for (final t in plan)
        if (!undoneOnly || t['done'] != true) t
    ];
    if (c.targetId != null) {
      final t = pool.where((e) => e['id'] == c.targetId).firstOrNull;
      if (t != null) return (t, null);
    }
    final todayKey = HomeHub.day(_today);
    final nearby = [
      for (final t in pool)
        if ((t['date']?.toString() ?? '').compareTo(todayKey) <= 0) t
    ]..sort((a, b) =>
        (b['date']?.toString() ?? '').compareTo(a['date']?.toString() ?? ''));
    if (c.title.trim().isEmpty) {
      if (nearby.isEmpty) {
        return (
          null,
          const AssistantReply('لا توجد مهام غير منجزة لليوم أو متأخرة.',
              suggestions: ['ماذا عندي هذا الأسبوع؟'])
        );
      }
      return (
        null,
        AssistantReply('أي مهمة تريد أن $verb؟',
            choices: _taskChoices(nearby, c))
      );
    }
    final found = _match(pool, c.title, (t) => t['title']?.toString() ?? '',
        dateOf: _taskDay);
    if (found.length == 1) return (found.single, null);
    if (found.isEmpty) {
      return (
        null,
        AssistantReply(
            'لم أجد ${undoneOnly ? 'مهمة غير منجزة' : 'مهمة'} باسم «${c.title}».',
            lines: nearby.isEmpty ? const [] : const ['مهام اليوم والمتأخرة:'],
            choices: _taskChoices(nearby, c))
      );
    }
    return (
      null,
      AssistantReply('وجدت أكثر من مهمة بهذا الاسم؛ أيها تقصد؟',
          choices: _taskChoices(found, c))
    );
  }

  AssistantReply _completeTask(AssistantCommand c) {
    final plan = _plan();
    final (task, ask) =
        _pickTask(plan, c, undoneOnly: true, verb: 'أسجّلها منجزة');
    if (task == null) return ask!;
    final next = HomeHub.completeTask(plan, task['id'].toString(), true, _now);
    return AssistantReply('سأسجّل هذه المهمة منجزة:',
        change: AssistantChange(
          summary: 'إنجاز مهمة',
          fields: [
            AssistantField('المهمة', task['title'].toString()),
            AssistantField('موعدها', _taskLine(task)),
          ],
          before: {StudyPlan.key: plan, StudyPlanner.sessionsKey: _sessions()},
          after: {StudyPlan.key: next},
          expectedRaw: const {},
          plan: true,
          view: AssistantView.tasks,
          doneText: 'أحسنت! سجّلت «${task['title']}» منجزة.',
          command: c.copyWith(targetId: task['id'].toString()),
        ));
  }

  AssistantReply _postponeTask(AssistantCommand c) {
    final plan = _plan();
    final (task, ask) = _pickTask(plan, c, undoneOnly: true, verb: 'أؤجلها');
    if (task == null) return ask!;
    final tomorrow = _today.add(const Duration(days: 1));
    final date = c.date ?? tomorrow;
    if (!date.isAfter(_today)) {
      return AssistantReply('التأجيل يكون إلى يوم لاحق. إلى أي يوم؟',
          suggestions: [
            'أجّل مهمة ${task['title']} إلى بكرة',
            'أجّل مهمة ${task['title']} إلى الخميس',
          ]);
    }
    final start = DayPlanSchedule.start(task);
    final minute = c.minuteOfDay ??
        (start == null ? null : start.hour * 60 + start.minute);
    final to = DateTime(date.year, date.month, date.day, (minute ?? 0) ~/ 60,
        (minute ?? 0) % 60);
    final reason =
        c.reason.trim().isEmpty ? 'بطلب منك عبر المساعد' : c.reason.trim();
    final next = HomeTaskActions.postpone(plan, task['id'].toString(),
        to: to,
        now: _now,
        reason: reason.length > 120 ? reason.substring(0, 120) : reason);
    return AssistantReply('سأؤجل هذه المهمة:',
        change: AssistantChange(
          summary: 'تأجيل مهمة',
          fields: [
            AssistantField('المهمة', task['title'].toString()),
            AssistantField('من', _taskLine(task)),
            AssistantField('إلى', AssistantFormat.day(date, _now)),
            AssistantField('السبب', reason),
          ],
          before: {StudyPlan.key: plan, StudyPlanner.sessionsKey: _sessions()},
          after: {StudyPlan.key: next},
          expectedRaw: const {},
          plan: true,
          view: AssistantView.tasks,
          doneText:
              'أجّلت «${task['title']}» إلى ${AssistantFormat.day(date, _now)}.',
          command: c.copyWith(targetId: task['id'].toString()),
          editable: const {'date'},
        ));
  }

  AssistantReply _deleteTask(AssistantCommand c) {
    final plan = _plan();
    final (task, ask) = _pickTask(plan, c, undoneOnly: false, verb: 'أحذفها');
    if (task == null) return ask!;
    final next = [
      for (final t in plan)
        if (t['id'] != task['id']) Map<String, dynamic>.from(t)
    ];
    return AssistantReply('سأحذف هذه المهمة من خطتك:',
        change: AssistantChange(
          summary: 'حذف مهمة',
          fields: [
            AssistantField('المهمة', task['title'].toString()),
            AssistantField('موعدها', _taskLine(task)),
            if (task['done'] == true) const AssistantField('الحالة', 'منجزة'),
          ],
          before: {StudyPlan.key: plan, StudyPlanner.sessionsKey: _sessions()},
          after: {StudyPlan.key: next},
          expectedRaw: const {},
          plan: true,
          view: AssistantView.tasks,
          doneText: 'حذفت «${task['title']}». يمكنك التراجع الآن إن أردت.',
          command: c.copyWith(targetId: task['id'].toString()),
          warnings: const ['الحذف يزيل المهمة من الخطة؛ زر التراجع يعيدها.'],
        ));
  }

  // --------------------------------------------------------------- calendar
  static const _defaultEventMinutes = <String, int>{
    'exam': 120,
    'project': 60,
    'meeting': 60,
    'study': 60,
    'other': 30,
  };

  DateTime _eventStart(Map<String, dynamic> e) =>
      DateTime.parse(e['startUtc'] as String).toLocal();

  /// Next occurrence from now, or the first one for past single events.
  DateTime _nextOccurrence(Map<String, dynamic> e) {
    final next = AcademicCalendar.occurrences(
        [e], _now, _now.add(const Duration(days: 400)),
        maxPerEvent: 1);
    return next.isEmpty
        ? _eventStart(e)
        : DateTime.parse(next.first['instanceStartUtc'] as String).toLocal();
  }

  String _eventLine(Map<String, dynamic> e) {
    final s = _nextOccurrence(e);
    return '${AssistantFormat.day(s, _now)} • ${AssistantFormat.clock(s)}';
  }

  AssistantReply _addEvent(AssistantCommand c) {
    if (c.title.trim().isEmpty) {
      return const AssistantReply('ما عنوان الموعد؟',
          suggestions: ['عندي اختبار الشبكات الأحد الساعة 10 صباحًا']);
    }
    final events = _calendar();
    final raw = store.read(AcademicCalendar.key);
    final warnings = <String>[];
    var minute = c.minuteOfDay;
    var date = c.date;
    if (minute == null) {
      final soon = _now.add(const Duration(hours: 1));
      minute = date == null || date == _today ? soon.hour * 60 : 9 * 60;
      if (date == null && soon.day != _now.day) {
        date = _today.add(const Duration(days: 1));
      }
      warnings.add(
          'لم تذكر وقتًا؛ اخترت ${AssistantFormat.time(minute)}. غيّره إن أردت.');
    }
    date ??= minute < _now.hour * 60 + _now.minute
        ? _today.add(const Duration(days: 1))
        : _today;
    final duration =
        (c.durationMinutes ?? _defaultEventMinutes[c.eventType] ?? 60)
            .clamp(5, 1440);
    final start =
        DateTime(date.year, date.month, date.day, minute ~/ 60, minute % 60);
    final end = start.add(Duration(minutes: duration));
    final title =
        c.title.length > 120 ? c.title.substring(0, 120) : c.title.trim();
    final row = AcademicCalendar.create(
      id: _id('assistant_event'),
      title: title,
      startsAt: start,
      endsAt: end,
      type: AcademicCalendar.types.containsKey(c.eventType)
          ? c.eventType
          : 'other',
      repeat: c.repeat,
      priority: c.priority ?? (c.eventType == 'exam' ? 'high' : 'normal'),
      reminderMinutes: [
        if (c.reminderMinutes != null) c.reminderMinutes!,
      ],
      notes: 'أُضيف عبر المساعد',
      now: _now,
    );
    final next = [...events, row];
    final errors = AcademicCalendar.validate(next);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    if (start.isBefore(_now)) warnings.add('وقت الموعد مضى.');
    for (final other in AcademicCalendar.conflicts(events, row).take(3)) {
      final s = DateTime.parse(other['instanceStartUtc'] as String).toLocal();
      warnings.add(
          'يتعارض مع «${other['title']}» (${AssistantFormat.day(s, _now)} ${AssistantFormat.clock(s)}).');
    }
    return AssistantReply('سأضيف هذا الموعد إلى تقويمك:',
        change: AssistantChange(
          summary: 'موعد جديد',
          fields: [
            AssistantField('العنوان', title),
            AssistantField('النوع', AcademicCalendar.types[row['type']]!),
            AssistantField('اليوم', AssistantFormat.day(start, _now)),
            AssistantField('الوقت',
                '${AssistantFormat.clock(start)} – ${AssistantFormat.clock(end)} (${AssistantFormat.minutes(duration)})'),
            if (c.repeat != 'none')
              AssistantField('التكرار', AcademicCalendar.repeats[c.repeat]!),
            if (c.reminderMinutes != null)
              AssistantField('التذكير',
                  CalendarReminderRules.choices[c.reminderMinutes] ?? ''),
          ],
          before: {AcademicCalendar.key: events},
          after: {AcademicCalendar.key: next},
          expectedRaw: {AcademicCalendar.key: raw},
          view: AssistantView.calendar,
          doneText: 'أضفت «$title» إلى تقويمك.',
          command: c.copyWith(date: date, minuteOfDay: minute),
          warnings: warnings,
          editable: const {'date', 'time', 'duration'},
          calendarChanged: true,
        ));
  }

  (Map<String, dynamic>?, AssistantReply?) _pickEvent(
      List<Map<String, dynamic>> events, AssistantCommand c, String verb) {
    final live = [
      for (final e in events)
        if (e['archived'] != true && e['status'] != 'cancelled') e
    ];
    List<AssistantChoice> choices(List<Map<String, dynamic>> rows) => [
          for (final e in rows.take(6))
            AssistantChoice(
                e['title'].toString(), c.copyWith(targetId: e['id'].toString()),
                subtitle: _eventLine(e))
        ];
    if (c.targetId != null) {
      final e = live.where((x) => x['id'] == c.targetId).firstOrNull;
      if (e != null) return (e, null);
    }
    final upcoming = [...live]
      ..removeWhere((e) => _nextOccurrence(e).isBefore(_now))
      ..sort((a, b) => _nextOccurrence(a).compareTo(_nextOccurrence(b)));
    if (c.title.trim().isEmpty) {
      return (
        null,
        AssistantReply(
            upcoming.isEmpty
                ? 'لا توجد مواعيد قادمة.'
                : 'أي موعد تريد أن $verb؟',
            choices: choices(upcoming))
      );
    }
    final found = _match(live, c.title, (e) => e['title']?.toString() ?? '',
        dateOf: _nextOccurrence);
    if (found.length == 1) return (found.single, null);
    if (found.isEmpty) {
      return (
        null,
        AssistantReply('لم أجد موعدًا باسم «${c.title}».',
            lines: upcoming.isEmpty ? const [] : const ['مواعيدك القادمة:'],
            choices: choices(upcoming))
      );
    }
    return (
      null,
      AssistantReply('وجدت أكثر من موعد بهذا الاسم؛ أيها تقصد؟',
          choices: choices(found))
    );
  }

  AssistantReply _moveEvent(AssistantCommand c) {
    final events = _calendar();
    final raw = store.read(AcademicCalendar.key);
    final (event, ask) = _pickEvent(events, c, 'أنقله');
    if (event == null) return ask!;
    if (c.date == null && c.minuteOfDay == null) {
      return AssistantReply('إلى متى أنقل «${event['title']}»؟', suggestions: [
        'انقل موعد ${event['title']} إلى بكرة',
        'انقل موعد ${event['title']} إلى الساعة 5',
      ]);
    }
    final oldStart = _eventStart(event);
    final length = DateTime.parse(event['endUtc'] as String)
        .difference(DateTime.parse(event['startUtc'] as String));
    final day = c.date ?? oldStart;
    final minute = c.minuteOfDay ?? oldStart.hour * 60 + oldStart.minute;
    final start =
        DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
    final moved =
        AcademicCalendar.reschedule(event, start, start.add(length), now: _now);
    final next = [
      for (final e in events)
        if (e['id'] == event['id']) moved else e
    ];
    final warnings = <String>[
      if (event['repeat'] != 'none')
        'هذا موعد متكرر؛ سينتقل التكرار كله ابتداءً من الموعد الجديد.',
      if (start.isBefore(_now)) 'الوقت الجديد مضى.',
      for (final other in AcademicCalendar.conflicts(events, moved).take(3))
        'يتعارض مع «${other['title']}».',
    ];
    return AssistantReply('سأنقل هذا الموعد:',
        change: AssistantChange(
          summary: 'نقل موعد',
          fields: [
            AssistantField('الموعد', event['title'].toString()),
            AssistantField('من',
                '${AssistantFormat.day(oldStart, _now)} • ${AssistantFormat.clock(oldStart)}'),
            AssistantField('إلى',
                '${AssistantFormat.day(start, _now)} • ${AssistantFormat.clock(start)}'),
          ],
          before: {AcademicCalendar.key: events},
          after: {AcademicCalendar.key: next},
          expectedRaw: {AcademicCalendar.key: raw},
          view: AssistantView.calendar,
          doneText: 'نقلت «${event['title']}».',
          command: c.copyWith(
              targetId: event['id'].toString(), date: day, minuteOfDay: minute),
          warnings: warnings,
          editable: const {'date', 'time'},
          calendarChanged: true,
        ));
  }

  AssistantReply _cancelEvent(AssistantCommand c) {
    final events = _calendar();
    final raw = store.read(AcademicCalendar.key);
    final (event, ask) = _pickEvent(events, c, 'ألغيه');
    if (event == null) return ask!;
    final stamp = _now.toUtc().toIso8601String();
    final next = [
      for (final e in events)
        if (e['id'] == event['id'])
          {...e, 'status': 'cancelled', 'updatedAt': stamp}
        else
          e
    ];
    final errors = AcademicCalendar.validate(next);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return AssistantReply(
        'سألغي هذا الموعد (يبقى محفوظًا في التقويم بحالة «ملغي»):',
        change: AssistantChange(
          summary: 'إلغاء موعد',
          fields: [
            AssistantField('الموعد', event['title'].toString()),
            AssistantField('موعده', _eventLine(event)),
          ],
          before: {AcademicCalendar.key: events},
          after: {AcademicCalendar.key: next},
          expectedRaw: {AcademicCalendar.key: raw},
          view: AssistantView.calendar,
          doneText: 'ألغيت «${event['title']}».',
          command: c.copyWith(targetId: event['id'].toString()),
          calendarChanged: true,
        ));
  }

  // ------------------------------------------------------------ notes/goals
  AssistantReply _addNote(AssistantCommand c) {
    if (c.body.trim().isEmpty) {
      return const AssistantReply('ماذا أكتب في الملاحظة؟',
          suggestions: ['اكتب ملاحظة: الطبقة الثالثة مسؤولة عن التوجيه']);
    }
    final notes = _notes();
    final raw = store.read(KnowledgeStudio.key);
    final title = c.title.trim().isEmpty ? 'ملاحظة سريعة' : c.title.trim();
    final doc = KnowledgeStudio.create(
        id: _id('assistant_note'),
        title: title,
        markdown: c.body.trim(),
        tags: const ['ملاحظة سريعة'],
        now: _now);
    final next = [...notes, doc];
    final errors = KnowledgeStudio.validate(next);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final preview = c.body.trim().length > 160
        ? '${c.body.trim().substring(0, 160)}…'
        : c.body.trim();
    return AssistantReply('سأحفظ هذه الملاحظة في دفتر المعرفة:',
        change: AssistantChange(
          summary: 'ملاحظة جديدة',
          fields: [
            AssistantField('العنوان', title),
            AssistantField('النص', preview),
            AssistantField('المجلد', doc['folder'].toString()),
          ],
          before: {KnowledgeStudio.key: notes},
          after: {KnowledgeStudio.key: next},
          expectedRaw: {KnowledgeStudio.key: raw},
          view: AssistantView.notes,
          doneText: 'حفظت الملاحظة «$title».',
          command: c,
        ));
  }

  AssistantReply _addGoal(AssistantCommand c) {
    final metric = c.goalMetric;
    if (metric == null) {
      return AssistantReply('بماذا نقيس الهدف؟', choices: [
        for (final m in HomeGoals.metrics.entries.take(4))
          AssistantChoice(m.value, c.copyWith(goalMetric: m.key))
      ]);
    }
    final target = c.goalTarget;
    if (target == null || target < 1) {
      return AssistantReply('كم الرقم المستهدف؟',
          suggestions: ['هدفي إنجاز 20 مهمة هذا الشهر']);
    }
    final goals = _goals();
    final raw = store.read(HomeGoals.key);
    final due = c.date ?? _today.add(const Duration(days: 30));
    if (due.isBefore(_today)) {
      return const AssistantReply('تاريخ نهاية الهدف مضى؛ اختر تاريخًا قادمًا.',
          error: true);
    }
    final label = HomeGoals.metrics[metric]!;
    final words = c.title.trim().split(RegExp(r'\s+'));
    final title = c.title.trim().isNotEmpty &&
            (words.length >= 2 || RegExp(r'\d').hasMatch(c.title))
        ? c.title.trim()
        : '$target $label';
    final next = HomeGoals.add(goals,
        id: _id('goal'),
        title: title.length > 140 ? title.substring(0, 140) : title,
        metric: metric,
        target: target,
        start: _today,
        due: due);
    return AssistantReply('سأضيف هذا الهدف ويُقاس من سجلاتك الفعلية:',
        change: AssistantChange(
          summary: 'هدف جديد',
          fields: [
            AssistantField('الهدف', title),
            AssistantField('المقياس', label),
            AssistantField('المطلوب', '$target'),
            AssistantField('من', AssistantFormat.day(_today, _now)),
            AssistantField('حتى', AssistantFormat.day(due, _now)),
          ],
          before: {HomeGoals.key: goals},
          after: {HomeGoals.key: next},
          expectedRaw: {HomeGoals.key: raw},
          view: AssistantView.goals,
          doneText: 'أضفت هدف «$title». أتابعه معك من سجلاتك.',
          command: c,
          editable: const {'date'},
        ));
  }

  // ------------------------------------------------------------------ focus
  AssistantReply _focus(AssistantCommand c) {
    List<Map<String, dynamic>> active = const [];
    try {
      active = store.readRecords(HomeFocus.activeKey);
    } catch (_) {}
    if (active.isNotEmpty) {
      final t = active.first['title']?.toString() ?? 'جلسة تركيز';
      return AssistantReply('لديك جلسة تركيز قائمة «$t»؛ سأفتحها لك.',
          focus: AssistantFocusRequest(title: t, minutes: 25, resume: true),
          view: AssistantView.focus);
    }
    final minutes = (c.durationMinutes ?? 25).clamp(1, 480);
    String? taskId;
    var title = c.title.trim();
    try {
      final plan = store.readRecords(StudyPlan.key);
      if (title.isNotEmpty) {
        final found = _match([
          for (final t in plan)
            if (t['done'] != true) t
        ], title, (t) => t['title']?.toString() ?? '', dateOf: _taskDay);
        if (found.length == 1) {
          taskId = found.single['id']?.toString();
          title = found.single['title'].toString();
        }
      }
    } catch (_) {}
    if (title.isEmpty) title = 'جلسة دراسة مركزة';
    return AssistantReply(
        'جاهز لجلسة تركيز «$title» مدتها ${AssistantFormat.minutes(minutes)}.',
        lines: const ['يتوقف العدّ إذا غادرت التطبيق، ولا يُحتسب وقت الخلفية.'],
        focus: AssistantFocusRequest(
            title: title, minutes: minutes, taskId: taskId),
        view: AssistantView.focus);
  }

  // --------------------------------------------------------------- briefing
  String get _greeting => _now.hour < 12 ? 'صباح الخير' : 'مساء الخير';

  AssistantReply greeting() {
    final b = briefing(BriefingPeriod.today);
    return AssistantReply('$_greeting! ${b.text}',
        lines: b.lines,
        suggestions: b.suggestions.isEmpty
            ? const ['ماذا تستطيع أن تفعل؟']
            : [...b.suggestions, 'ماذا تستطيع أن تفعل؟'],
        error: b.error);
  }

  List<Map<String, dynamic>> _eventsBetween(DateTime from, DateTime to) {
    try {
      final events = store.readRecords(AcademicCalendar.key);
      if (AcademicCalendar.validate(events).isNotEmpty) return const [];
      return AcademicCalendar.occurrences(events, from, to)
          .where((e) => e['status'] != 'done')
          .toList();
    } catch (_) {
      return const [];
    }
  }

  AssistantReply briefing(BriefingPeriod period) {
    List<Map<String, dynamic>> plan;
    var planProblem = false;
    try {
      plan = store.readRecords(StudyPlan.key);
      if (StudyPlan.validate(plan).isNotEmpty) {
        plan = const [];
        planProblem = true;
      }
    } catch (_) {
      plan = const [];
      planProblem = true;
    }
    final lines = <String>[];
    final suggestions = <String>[];
    final overdue = HomeHub.urgent(plan, _now);
    if (period == BriefingPeriod.overdue) {
      if (overdue.isEmpty) {
        return const AssistantReply('لا توجد مهام متأخرة. ممتاز!',
            view: AssistantView.tasks);
      }
      for (final t in overdue.take(8)) {
        lines.add('• ${t['title']} — ${_taskLine(t)}');
      }
      suggestions.add('أجّل مهمة ${overdue.first['title']} إلى بكرة');
      suggestions.add('أنجزت مهمة ${overdue.first['title']}');
      return AssistantReply(
          'لديك ${AssistantFormat.tasks(overdue.length)} متأخرة:',
          lines: lines,
          suggestions: suggestions,
          view: AssistantView.tasks);
    }
    if (period == BriefingPeriod.week) {
      var tasks = 0, events = 0;
      for (var i = 0; i < 7; i++) {
        final d = _today.add(Duration(days: i));
        final dayTasks =
            HomeHub.tasksForDay(plan, d).where((t) => t['done'] != true).length;
        final dayEvents =
            _eventsBetween(d, d.add(const Duration(days: 1))).length;
        tasks += dayTasks;
        events += dayEvents;
        if (dayTasks + dayEvents > 0) {
          lines.add(
              '• ${AssistantFormat.day(d, _now)}: ${AssistantFormat.tasks(dayTasks)}، ${AssistantFormat.events(dayEvents)}');
        }
      }
      return AssistantReply(
          tasks + events == 0
              ? 'أسبوعك فارغ حتى الآن.'
              : 'في الأيام السبعة القادمة: ${AssistantFormat.tasks(tasks)} و${AssistantFormat.events(events)}.',
          lines: lines,
          suggestions: const ['أضف مهمة مراجعة الشبكات بكرة 45 دقيقة'],
          view: AssistantView.calendar);
    }
    final day = period == BriefingPeriod.tomorrow
        ? _today.add(const Duration(days: 1))
        : _today;
    final dayTasks = HomeHub.tasksForDay(plan, day);
    final open = dayTasks.where((t) => t['done'] != true).toList();
    final done = dayTasks.length - open.length;
    final from = period == BriefingPeriod.today ? _now : day;
    final events = _eventsBetween(from, day.add(const Duration(days: 1)));
    final when = period == BriefingPeriod.today ? 'اليوم' : 'غدًا';
    final parts = <String>[
      if (dayTasks.isEmpty)
        'لا مهام $when'
      else
        '$when ${AssistantFormat.tasks(open.length)} متبقية'
            '${done > 0 ? ' (أنجزت $done)' : ''}',
      if (events.isNotEmpty)
        '${AssistantFormat.events(events.length)} ${period == BriefingPeriod.today ? 'قادمة' : ''}'
            .trim(),
      if (period == BriefingPeriod.today && overdue.isNotEmpty)
        '${AssistantFormat.tasks(overdue.length)} متأخرة',
    ];
    for (final e in events.take(5)) {
      final s = DateTime.parse(e['instanceStartUtc'] as String).toLocal();
      lines.add('• ${AssistantFormat.clock(s)} — ${e['title']}');
    }
    for (final t in open.take(6)) {
      lines.add('• مهمة: ${t['title']} — ${_taskLine(t)}');
    }
    if (period == BriefingPeriod.today) {
      for (final t in overdue.take(3)) {
        lines.add('• متأخرة: ${t['title']} — ${_taskLine(t)}');
      }
      try {
        final focus =
            HomeFocus.overview(store.readRecords(HomeFocus.historyKey), _now);
        final minutes = (focus['todaySeconds'] ?? 0) ~/ 60;
        if (minutes > 0) {
          parts.add('ركّزت ${AssistantFormat.minutes(minutes)}');
        }
      } catch (_) {}
    }
    if (open.isNotEmpty) {
      suggestions.add('ابدأ جلسة تركيز على ${open.first['title']}');
      suggestions.add('أنجزت مهمة ${open.first['title']}');
    }
    if (period == BriefingPeriod.today && overdue.isNotEmpty) {
      suggestions.add('أجّل مهمة ${overdue.first['title']} إلى بكرة');
    }
    if (open.isEmpty && events.isEmpty) {
      suggestions.add(
          'أضف مهمة مراجعة الشبكات ${period == BriefingPeriod.today ? 'اليوم' : 'بكرة'} 30 دقيقة');
    }
    return AssistantReply(
        '${parts.join('، ')}.'
        '${planProblem ? ' (تعذّرت قراءة خطة الدراسة)' : ''}',
        lines: lines,
        suggestions: suggestions,
        view: AssistantView.tasks,
        error: planProblem);
  }

  // ------------------------------------------------------ search/navigation
  List<CatalogMatch> _destinations(String query) {
    final found = <CatalogMatch>[];
    final seen = <String>{};
    for (final m in CatalogSearch.find(sections, query, limit: 6)) {
      if (seen.add('${m.sectionId}/${m.childId}')) found.add(m);
    }
    final ai = model;
    if (ai != null && IntentModel.normalize(query).isNotEmpty) {
      for (final guess in ai.rank(query)) {
        if (guess.confidence < .2) continue;
        for (final section in sections) {
          if (section['enabled'] == false || section['children'] is! List) {
            continue;
          }
          for (final child in section['children'] as List) {
            if (child is Map &&
                child['enabled'] != false &&
                child['id'] == guess.id &&
                seen.add('${section['id']}/${child['id']}')) {
              found.add(CatalogMatch(
                  section: section,
                  child: Map<String, dynamic>.from(child),
                  score: (guess.confidence * 100).round()));
            }
          }
        }
      }
    }
    return found.take(6).toList();
  }

  static const _views = <String, AssistantView>{
    'التقويم': AssistantView.calendar,
    'تقويمي': AssistantView.calendar,
    'المواعيد': AssistantView.calendar,
    'مواعيدي': AssistantView.calendar,
    'الملاحظات': AssistantView.notes,
    'ملاحظاتي': AssistantView.notes,
    'دفتر المعرفه': AssistantView.notes,
    'المعرفه': AssistantView.notes,
    'التركيز': AssistantView.focus,
    'مؤقت التركيز': AssistantView.focus,
    'الخطه': AssistantView.tasks,
    'خطتي': AssistantView.tasks,
    'المهام': AssistantView.tasks,
    'مهامي': AssistantView.tasks,
    'خطه الدراسه': AssistantView.tasks,
    'الاهداف': AssistantView.goals,
    'اهدافي': AssistantView.goals,
    'المظهر': AssistantView.appearance,
    'الالوان': AssistantView.appearance,
    'الاعدادات': AssistantView.appearance,
  };

  AssistantReply _navigate(String query) {
    final q = query.trim();
    if (q.isEmpty) {
      return const AssistantReply('ماذا أفتح لك؟',
          suggestions: ['افتح التقويم', 'افتح المكتبة', 'افتح الملاحظات']);
    }
    final view = _views[ArabicCommandParser.normalize(q)];
    if (view != null) {
      return AssistantReply('أفتح لك $q.', view: view, openView: true);
    }
    if (sections.isEmpty) {
      return const AssistantReply('لا أستطيع فتح الأقسام من هنا.');
    }
    final found = _destinations(q);
    if (found.isEmpty) {
      return AssistantReply('لم أجد قسمًا باسم «$q».',
          suggestions: ['ابحث عن $q']);
    }
    final best = found.first;
    if (found.length == 1 || best.score >= 80) {
      return AssistantReply('أفتح لك «${best.title}».',
          openNow: best, destinations: found);
    }
    return AssistantReply('أي هذه تقصد؟', destinations: found);
  }

  AssistantReply _search(String query) {
    final q = query.trim();
    if (q.isEmpty) {
      return const AssistantReply('عن ماذا أبحث؟',
          suggestions: ['ابحث عن الشبكات']);
    }
    final hits = <AssistantHit>[];
    bool hit(String text) =>
        similarity(q, text) >= .5 ||
        ArabicCommandParser.normalize(text)
            .contains(ArabicCommandParser.normalize(q));
    try {
      for (final t in store.readRecords(StudyPlan.key)) {
        if (hit(t['title']?.toString() ?? '')) {
          hits.add(AssistantHit(
              t['title'].toString(),
              '${t['done'] == true ? 'مهمة منجزة' : 'مهمة'} • ${_taskLine(t)}',
              AssistantView.tasks,
              id: t['id']?.toString()));
        }
      }
    } catch (_) {}
    try {
      for (final e in store.readRecords(AcademicCalendar.key)) {
        if (e['archived'] == true) continue;
        if (hit('${e['title']} ${e['notes'] ?? ''}')) {
          hits.add(AssistantHit(e['title'].toString(),
              'موعد • ${_eventLine(e)}', AssistantView.calendar,
              id: e['id']?.toString()));
        }
      }
    } catch (_) {}
    try {
      for (final d in store.readRecords(KnowledgeStudio.key)) {
        if (d['archived'] == true) continue;
        final body = d['markdown']?.toString() ?? '';
        if (hit('${d['title']}') || hit(body)) {
          final snippet = body.length > 80 ? '${body.substring(0, 80)}…' : body;
          hits.add(AssistantHit(
              d['title'].toString(), 'ملاحظة • $snippet', AssistantView.notes,
              id: d['id']?.toString()));
        }
      }
    } catch (_) {}
    try {
      for (final g in store.readRecords(HomeGoals.key)) {
        if (g['archived'] != true && hit(g['title']?.toString() ?? '')) {
          hits.add(AssistantHit(g['title'].toString(),
              'هدف حتى ${g['dueDate']}', AssistantView.goals,
              id: g['id']?.toString()));
        }
      }
    } catch (_) {}
    final destinations = sections.isEmpty ? <CatalogMatch>[] : _destinations(q);
    final total = hits.length + destinations.length;
    return AssistantReply(
        total == 0
            ? 'لم أجد شيئًا عن «$q» في مهامك ومواعيدك وملاحظاتك وأقسام التطبيق.'
            : 'وجدت عن «$q»:',
        hits: hits.take(12).toList(),
        destinations: destinations);
  }

  AssistantReply _restricted(AssistantCommand c) {
    final destinations = sections.isEmpty
        ? <CatalogMatch>[]
        : _destinations(c.text).take(3).toList();
    return AssistantReply(
        'لا أغيّر الدرجات أو الصلاحيات أو الحسابات من جملة واحدة. هذه قرارات تحتاج مراجعة بشرية من الشاشة المختصة، وتُسجَّل هناك.',
        lines: destinations.isEmpty
            ? const []
            : const ['يمكنك فتح الشاشة المختصة من هنا:'],
        destinations: destinations);
  }

  AssistantReply help() => const AssistantReply(
        'أنا مساعدك داخل التطبيق، وأعمل على جهازك دون إنترنت. اكتب أو أملِ عليّ بالعربية، وأجهّز لك الطلب لتؤكده قبل الحفظ:',
        lines: [
          '• المهام: أضف، أنجزت، أجّل، احذف.',
          '• المواعيد: أضف موعدًا أو اختبارًا بيوم ووقت وتكرار وتذكير، انقل، ألغِ.',
          '• الملاحظات: اكتب ملاحظة: ...',
          '• الأهداف: هدفي إنجاز 20 مهمة هذا الشهر.',
          '• التركيز: ابدأ جلسة تركيز 25 دقيقة.',
          '• يومك: ماذا عندي اليوم؟ بكرة؟ هذا الأسبوع؟ المتأخر؟',
          '• البحث والتنقل: ابحث عن...، افتح...',
          '• المظهر: فعّل الوضع الليلي، كبّر الخط.',
          '• تراجع: يلغي آخر تغيير نفّذته.',
          'لا أغيّر الدرجات أو الصلاحيات أو الحسابات.',
        ],
        suggestions: examples,
      );

  AssistantReply _unknown(String text) {
    final destinations = sections.isEmpty
        ? <CatalogMatch>[]
        : _destinations(text).take(4).toList();
    final search = _search(text);
    if (destinations.isEmpty && search.hits.isEmpty) {
      return const AssistantReply(
          'لم أفهم الطلب. جرّب صيغة مثل الأمثلة التالية:',
          suggestions: [
            'ماذا عندي اليوم؟',
            'أضف مهمة مراجعة الشبكات بكرة',
            'افتح المكتبة',
            'ماذا تستطيع أن تفعل؟',
          ]);
    }
    return AssistantReply('هذا ما وجدته عن «${text.trim()}»:',
        destinations: destinations, hits: search.hits);
  }

  // ---------------------------------------------------------------- writing
  /// Saves a confirmed change. Rejected (nothing written) when the stored
  /// data changed after the change was prepared.
  Future<AssistantReceipt> commit(AssistantChange change) async {
    if (change.plan) {
      await HomePlanCoordinator.commit(
          store: store,
          before: change.before[StudyPlan.key]!,
          after: change.after[StudyPlan.key]!,
          sessions: change.before[StudyPlanner.sessionsKey]!,
          now: _now);
    } else {
      await store.writeRecordsBatch(change.after,
          expectedRaw: change.expectedRaw);
    }
    return AssistantReceipt(
        change, {for (final key in change.after.keys) key: store.read(key)});
  }

  /// Restores what [receipt] replaced, only if nothing changed since.
  Future<void> undo(AssistantReceipt receipt) async {
    final change = receipt.change;
    if (change.plan) {
      final current = store.readRecords(StudyPlan.key);
      if (jsonEncode(current) != jsonEncode(change.after[StudyPlan.key])) {
        throw StateError(
            'تغيّرت الخطة بعد التنفيذ، لذلك لم أتراجع تلقائيًا. عدّلها من شاشة الخطة.');
      }
      await HomePlanCoordinator.commit(
          store: store,
          before: current,
          after: change.before[StudyPlan.key]!,
          sessions: store.readRecords(StudyPlanner.sessionsKey),
          now: _now);
      return;
    }
    for (final entry in receipt.writtenRaw.entries) {
      if (store.read(entry.key) != entry.value) {
        throw StateError(
            'تغيّرت البيانات بعد التنفيذ، لذلك لم أتراجع تلقائيًا.');
      }
    }
    await store.writeRecordsBatch(
        {for (final key in change.after.keys) key: change.before[key]!},
        expectedRaw: receipt.writtenRaw);
  }
}
