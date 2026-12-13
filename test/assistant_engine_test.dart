import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/assistant/assistant_command.dart';
import 'package:smart_horizons_academy/core/assistant/assistant_engine.dart';
import 'package:smart_horizons_academy/core/calendar/academic_calendar.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';
import 'package:smart_horizons_academy/core/home/home_goals.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/storage/plan_storage.dart';

class MemoryStore implements PlanStorage {
  final Map<String, String> data = {};
  int writes = 0;

  @override
  String? read(String key) => data[key];

  @override
  List<Map<String, dynamic>> readRecords(String key) {
    final raw = data[key];
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<void> writeRecordsBatch(
      Map<String, List<Map<String, dynamic>>> updates,
      {Map<String, String?>? expectedRaw}) async {
    if (expectedRaw != null) {
      for (final e in expectedRaw.entries) {
        if (data[e.key] != e.value) throw StateError('stale');
      }
    }
    writes++;
    for (final e in updates.entries) {
      data[e.key] = jsonEncode(e.value);
    }
  }
}

/// Sunday 13 December 2026, 15:00 local.
final now = DateTime(2026, 12, 13, 15);

Map<String, dynamic> task(String id, String title, String date,
        {bool done = false}) =>
    {
      'id': id,
      'nodeId': 'manual:$id',
      'title': title,
      'date': date,
      'minutes': 30,
      'durationSeconds': 1800,
      'done': done,
    };

void main() {
  late MemoryStore store;
  late AssistantEngine engine;
  setUp(() {
    store = MemoryStore();
    engine = AssistantEngine(store: store, clock: () => now);
  });

  void seedPlan(List<Map<String, dynamic>> rows) =>
      store.data[StudyPlan.key] = jsonEncode(rows);

  test('adding a task waits for confirmation, then saves and undoes', () async {
    final reply = engine.respond('أضف مهمة مراجعة الشبكات بكرة 45 دقيقة');
    final change = reply.change!;
    expect(store.writes, 0, reason: 'nothing is saved before confirmation');
    expect(change.fields.map((f) => f.value),
        containsAll(['مراجعة الشبكات', 'غدًا، الإثنين 14 ديسمبر', '45 دقيقة']));
    final receipt = await engine.commit(change);
    final saved = store.readRecords(StudyPlan.key);
    expect(saved, hasLength(1));
    expect(saved.single['title'], 'مراجعة الشبكات');
    expect(saved.single['date'], '2026-12-14');
    expect(saved.single['minutes'], 45);
    expect(saved.single['source'], 'assistant');
    expect(StudyPlan.validate(saved), isEmpty);
    // The home activity journal records the change like any plan edit.
    expect(store.readRecords(HomeEventLog.key), isNotEmpty);
    await engine.undo(receipt);
    expect(store.readRecords(StudyPlan.key), isEmpty);
  });

  test('a task with a time keeps a valid start', () async {
    final change =
        engine.respond('أضف مذاكرة الفيزياء بكرة الساعة 5 لمدة ساعة').change!;
    await engine.commit(change);
    final row = store.readRecords(StudyPlan.key).single;
    expect(row['startAt'], '2026-12-14T17:00:00');
    expect(row['minutes'], 60);
  });

  test('a change prepared before another edit is not saved over it', () async {
    final change = engine.respond('أضف مهمة قراءة بكرة').change!;
    seedPlan([task('x', 'مهمة من شاشة أخرى', '2026-12-13')]);
    await expectLater(engine.commit(change), throwsA(isA<StateError>()));
    expect(store.readRecords(StudyPlan.key).single['id'], 'x');
  });

  test('complete finds the task by name, ignoring "ال" and spelling', () async {
    seedPlan([
      task('a', 'مراجعة الشبكات', '2026-12-13'),
      task('b', 'حل واجب الرياضيات', '2026-12-13'),
    ]);
    final reply = engine.respond('أنجزت مهمة مراجعه شبكات');
    await engine.commit(reply.change!);
    final rows = store.readRecords(StudyPlan.key);
    expect(rows.firstWhere((t) => t['id'] == 'a')['done'], isTrue);
    expect(rows.firstWhere((t) => t['id'] == 'b')['done'], isFalse);
  });

  test('ambiguous names ask which one, and the choice is exact', () async {
    seedPlan([
      task('a', 'مراجعة الفصل الأول', '2026-12-13'),
      task('b', 'مراجعة الفصل الثاني', '2026-12-13'),
    ]);
    final reply = engine.respond('أنجزت مهمة مراجعة الفصل');
    expect(reply.change, isNull);
    expect(reply.choices, hasLength(2));
    final chosen = engine.respondTo(reply.choices.last.command);
    await engine.commit(chosen.change!);
    expect(
        store.readRecords(StudyPlan.key).firstWhere(
            (t) => t['id'] == reply.choices.last.command.targetId)['done'],
        isTrue);
  });

  test('unknown task name lists today\'s tasks instead of guessing', () {
    seedPlan([task('a', 'مراجعة الشبكات', '2026-12-13')]);
    final reply = engine.respond('أنجزت مهمة الكيمياء');
    expect(reply.change, isNull);
    expect(reply.choices.single.label, 'مراجعة الشبكات');
  });

  test('postpone keeps the id and records the reason', () async {
    seedPlan([task('a', 'الفيزياء', '2026-12-13')]);
    final change =
        engine.respond('أجّل مهمة الفيزياء إلى الخميس لأني مريض').change!;
    await engine.commit(change);
    final row = store.readRecords(StudyPlan.key).single;
    expect(row['id'], 'a');
    expect(row['date'], '2026-12-17');
    expect(row['postponeReason'], 'لأني مريض');
    expect(row['postponedFrom'], '2026-12-13');
  });

  test('postponing to today is refused', () {
    seedPlan([task('a', 'الفيزياء', '2026-12-13')]);
    final reply = engine.respond('أجّل مهمة الفيزياء إلى اليوم');
    expect(reply.change, isNull);
  });

  test('delete then undo restores the task', () async {
    seedPlan([task('a', 'الفيزياء', '2026-12-13')]);
    final receipt =
        await engine.commit(engine.respond('احذف مهمة الفيزياء').change!);
    expect(store.readRecords(StudyPlan.key), isEmpty);
    await engine.undo(receipt);
    expect(store.readRecords(StudyPlan.key).single['id'], 'a');
  });

  test('undo is refused when the data changed after the action', () async {
    final receipt =
        await engine.commit(engine.respond('أضف مهمة قراءة بكرة').change!);
    final rows = store.readRecords(StudyPlan.key);
    rows.single['title'] = 'عدّلها المستخدم';
    seedPlan(rows);
    await expectLater(engine.undo(receipt), throwsA(isA<StateError>()));
    expect(store.readRecords(StudyPlan.key).single['title'], 'عدّلها المستخدم');
  });

  test('invalid stored plan blocks writes and says so', () {
    store.data[StudyPlan.key] = jsonEncode([
      {'id': '', 'title': 'x'}
    ]);
    final reply = engine.respond('أضف مهمة قراءة بكرة');
    expect(reply.change, isNull);
    expect(reply.error, isTrue);
    expect(reply.text, contains('لم أغيّر شيئًا'));
  });

  group('calendar', () {
    test('adds an exam with reminder, repetition and valid record', () async {
      final change = engine
          .respond(
              'أضف اختبار الرياضيات يوم الخميس الساعة 10 صباحًا وذكرني قبلها بساعة')
          .change!;
      expect(change.calendarChanged, isTrue);
      await engine.commit(change);
      final row = store.readRecords(AcademicCalendar.key).single;
      expect(row['title'], 'اختبار الرياضيات');
      expect(row['type'], 'exam');
      expect(row['reminderMinutes'], [60]);
      expect(DateTime.parse(row['startUtc']).toLocal(),
          DateTime(2026, 12, 17, 10));
      expect(
          DateTime.parse(row['endUtc']).toLocal(), DateTime(2026, 12, 17, 12));
      expect(AcademicCalendar.validate([row]), isEmpty);
    });

    test('warns about a conflict before saving', () async {
      await engine.commit(engine
          .respond('عندي اجتماع بكرة الساعة 10 صباحا لمدة ساعتين')
          .change!);
      final second =
          engine.respond('عندي لقاء الدكتور بكرة الساعة 11 صباحا').change!;
      expect(second.warnings.join(), contains('يتعارض'));
    });

    test('a missing time is chosen and flagged', () {
      final change = engine.respond('ذكرني بالاختبار يوم الخميس').change!;
      expect(change.warnings.first, contains('لم تذكر وقتًا'));
      expect(change.command.minuteOfDay, 9 * 60);
    });

    test('move and cancel an event, then undo the cancel', () async {
      await engine.commit(
          engine.respond('أضف اختبار الشبكات يوم الخميس الساعة 10').change!);
      await engine.commit(engine
          .respond('انقل موعد اختبار الشبكات إلى الأحد القادم الساعة 9 صباحا')
          .change!);
      var row = store.readRecords(AcademicCalendar.key).single;
      expect(
          DateTime.parse(row['startUtc']).toLocal(), DateTime(2026, 12, 20, 9));
      expect((row['history'] as List), hasLength(1));
      final receipt =
          await engine.commit(engine.respond('ألغِ اختبار الشبكات').change!);
      row = store.readRecords(AcademicCalendar.key).single;
      expect(row['status'], 'cancelled');
      await engine.undo(receipt);
      expect(store.readRecords(AcademicCalendar.key).single['status'],
          'scheduled');
    });
  });

  test('note is saved to the knowledge notebook with its full text', () async {
    final change = engine
        .respond('اكتب ملاحظة: الطبقة الثالثة للتوجيه\nوالرابعة للنقل')
        .change!;
    await engine.commit(change);
    final doc = store.readRecords(KnowledgeStudio.key).single;
    expect(doc['markdown'], 'الطبقة الثالثة للتوجيه\nوالرابعة للنقل');
    expect(doc['title'], 'الطبقة الثالثة للتوجيه');
    expect(KnowledgeStudio.validate([doc]), isEmpty);
  });

  test('goal is measurable and dated', () async {
    final change = engine.respond('هدفي إنجاز 20 مهمة هذا الشهر').change!;
    await engine.commit(change);
    final goal = store.readRecords(HomeGoals.key).single;
    expect(goal['metric'], 'tasks');
    expect(goal['target'], 20);
    expect(goal['startDate'], '2026-12-13');
    expect(goal['dueDate'], '2026-12-31');
    expect(HomeGoals.validate([goal]), isEmpty);
    final ask = engine.respond('هدفي أن أتحسن');
    expect(ask.change, isNull);
    expect(ask.choices, isNotEmpty);
  });

  test('focus links to the matching task', () {
    seedPlan([task('a', 'مراجعة الشبكات', '2026-12-13')]);
    final reply = engine.respond('ابدأ جلسة تركيز 50 دقيقة على الشبكات');
    expect(reply.focus!.minutes, 50);
    expect(reply.focus!.taskId, 'a');
    expect(reply.focus!.title, 'مراجعة الشبكات');
  });

  test('briefing counts today, overdue and appointments', () async {
    seedPlan([
      task('a', 'مراجعة الشبكات', '2026-12-13'),
      task('b', 'تمرين', '2026-12-13', done: true),
      task('c', 'واجب قديم', '2026-12-10'),
    ]);
    await engine
        .commit(engine.respond('عندي اجتماع اليوم الساعة 6 مساء').change!);
    final reply = engine.respond('ماذا عندي اليوم؟');
    expect(reply.text, contains('مهمة واحدة متبقية'));
    expect(reply.text, contains('أنجزت 1'));
    expect(reply.text, contains('موعد واحد'));
    expect(reply.text, contains('متأخرة'));
    expect(reply.lines.join('\n'), contains('6:00 م — اجتماع'));
    final late = engine.respond('مهامي المتأخرة');
    expect(late.lines.single, contains('واجب قديم'));
  });

  test('search covers tasks, appointments and notes', () async {
    seedPlan([task('a', 'مراجعة الشبكات', '2026-12-13')]);
    await engine
        .commit(engine.respond('اكتب ملاحظة: بروتوكولات الشبكات').change!);
    final reply = engine.respond('ابحث عن الشبكات');
    final views = reply.hits.map((h) => h.view).toSet();
    expect(views, containsAll([AssistantView.tasks, AssistantView.notes]));
  });

  test('navigation opens a clear destination and asks otherwise', () {
    engine.sections = [
      {
        'id': 's1',
        'title': 'المكتبة والمصادر',
        'children': [
          {'id': 'c1', 'title': 'المكتبة الرقمية'},
          {'id': 'c2', 'title': 'مصادر الدروس'},
        ]
      }
    ];
    final open = engine.respond('افتح المكتبة الرقمية');
    expect(open.openNow?.childId, 'c1');
    expect(engine.respond('افتح التقويم').view, AssistantView.calendar);
  });

  test('grades and permissions are refused', () {
    final reply = engine.respond('غيّر درجة الطالب أحمد إلى 90');
    expect(reply.change, isNull);
    expect(reply.text, contains('لا أغيّر الدرجات'));
  });

  test('every example in help is understood', () {
    for (final e in AssistantEngine.examples) {
      final reply = engine.respond(e);
      expect(reply.text.contains('لم أفهم'), isFalse, reason: e);
    }
  });

  test('theme and undo intents are handed to the screen', () {
    expect(engine.respond('فعّل الوضع الليلي').themeMode, 'dark');
    expect(engine.respond('تراجع').undo, isTrue);
    expect(
        engine
            .respondTo(const AssistantCommand(
                intent: AssistantIntent.textSize, text: '', textStep: 1))
            .textStep,
        1);
  });

  test('Arabic formatting', () {
    expect(AssistantFormat.minutes(90), 'ساعة ونصف');
    expect(AssistantFormat.minutes(120), 'ساعتان');
    expect(AssistantFormat.minutes(45), '45 دقيقة');
    expect(AssistantFormat.minutes(5), '5 دقائق');
    expect(AssistantFormat.time(17 * 60 + 30), '5:30 م');
    expect(AssistantFormat.time(0), '12:00 ص');
    expect(AssistantFormat.tasks(2), 'مهمتان');
  });
}
