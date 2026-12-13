import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/assistant/arabic_command_parser.dart';
import 'package:smart_horizons_academy/core/assistant/assistant_command.dart';

/// Sunday 13 December 2026, 15:00 local.
final now = DateTime(2026, 12, 13, 15);
AssistantCommand p(String s) => ArabicCommandParser.parse(s, now: now);
DateTime day(int m, int d) => DateTime(2026, m, d);

void main() {
  group('intent', () {
    final cases = <String, AssistantIntent>{
      'أضف مهمة مراجعة الشبكات بكرة 45 دقيقة': AssistantIntent.addTask,
      'ذكرني أراجع الفيزياء بكرة': AssistantIntent.addTask,
      'مهمة: حل تمارين الفصل الثالث': AssistantIntent.addTask,
      'أضف اختبار الرياضيات يوم الأحد الساعة 10 صباحًا':
          AssistantIntent.addEvent,
      'عندي اجتماع مع المشرف بكرة الساعة 11': AssistantIntent.addEvent,
      'ذكرني أتصل بالدكتور بكرة الساعة 5': AssistantIntent.addEvent,
      'مذاكرة الشبكات كل يوم الساعة 8 مساء': AssistantIntent.addEvent,
      'أنجزت مهمة مراجعة الشبكات': AssistantIntent.completeTask,
      'علّم مهمة الفيزياء منجزة': AssistantIntent.completeTask,
      'تم إنجاز مهمة التقرير': AssistantIntent.completeTask,
      'أجّل مهمة الفيزياء إلى الخميس لأني مريض': AssistantIntent.postponeTask,
      'انقل موعد اختبار الشبكات إلى الأحد القادم الساعة 10':
          AssistantIntent.moveEvent,
      'احذف مهمة مراجعة الشبكات': AssistantIntent.deleteTask,
      'ألغِ موعد الدكتور': AssistantIntent.cancelEvent,
      'اكتب ملاحظة: الشبكات تعتمد على البروتوكولات': AssistantIntent.addNote,
      'دوّن أن الاختبار سيكون صعبًا': AssistantIntent.addNote,
      'هدفي إنجاز 20 مهمة هذا الشهر': AssistantIntent.addGoal,
      'ابدأ جلسة تركيز 25 دقيقة على الشبكات': AssistantIntent.startFocus,
      'ماذا عندي اليوم؟': AssistantIntent.briefing,
      'وش عندي بكرة': AssistantIntent.briefing,
      'مهامي المتأخرة': AssistantIntent.briefing,
      'صباح الخير': AssistantIntent.briefing,
      'ابحث عن الشبكات': AssistantIntent.search,
      'افتح المكتبة': AssistantIntent.navigate,
      'فعّل الوضع الليلي': AssistantIntent.setTheme,
      'كبّر الخط': AssistantIntent.textSize,
      'تراجع': AssistantIntent.undo,
      'ماذا تستطيع أن تفعل؟': AssistantIntent.help,
      'غيّر درجة الطالب أحمد إلى 90': AssistantIntent.restricted,
      'امنح المستخدم صلاحيات المدير': AssistantIntent.restricted,
      'الشبكات': AssistantIntent.unknown,
    };
    for (final c in cases.entries) {
      test(
          c.key, () => expect(p(c.key).intent, c.value, reason: '${p(c.key)}'));
    }
  });

  group('task details', () {
    test('title, tomorrow and minutes', () {
      final c = p('أضف مهمة مراجعة الشبكات بكرة 45 دقيقة');
      expect(c.title, 'مراجعة الشبكات');
      expect(c.date, day(12, 14));
      expect(c.durationMinutes, 45);
      expect(c.minuteOfDay, isNull);
    });
    test('Arabic-Indic digits and hour-and-a-half', () {
      final c = p('أضف مهمة قراءة الفصل ٣ بعد بكرة لمدة ساعة ونص');
      expect(c.title, 'قراءة الفصل ٣');
      expect(c.date, day(12, 15));
      expect(c.durationMinutes, 90);
    });
    test('urgent priority is not part of the title', () {
      final c = p('أضف مهمة عاجلة تسليم التقرير اليوم');
      expect(c.priority, 'urgent');
      expect(c.title, 'تسليم التقرير');
      expect(c.date, day(12, 13));
    });
    test('explicit day/month and month names', () {
      expect(p('أضف مهمة مراجعة يوم 20/12').date, day(12, 20));
      expect(p('أضف مهمة مراجعة 5 يناير').date, DateTime(2027, 1, 5));
      expect(p('أضف مهمة مراجعة 2027-02-03').date, DateTime(2027, 2, 3));
      // A day that does not exist is not guessed.
      expect(p('أضف مهمة مراجعة 31/2').date, isNull);
    });
    test('after N days and next week', () {
      expect(p('أضف مهمة مراجعة بعد 3 أيام').date, day(12, 16));
      expect(p('أضف مهمة مراجعة بعد يومين').date, day(12, 15));
      expect(p('أضف مهمة مراجعة الأسبوع القادم').date, day(12, 20));
    });
  });

  group('event details', () {
    test('weekday, time with morning mark, type and title', () {
      final c = p('أضف اختبار الرياضيات يوم الخميس الساعة 10 صباحًا');
      expect(c.title, 'اختبار الرياضيات');
      expect(c.eventType, 'exam');
      expect(c.date, day(12, 17));
      expect(c.minuteOfDay, 10 * 60);
    });
    test('same weekday is today, "القادم" is next week', () {
      expect(p('أضف موعد الدكتور الأحد الساعة 6 مساء').date, day(12, 13));
      expect(p('أضف موعد الدكتور الأحد القادم الساعة 6').date, day(12, 20));
    });
    test('afternoon hours without a mark mean pm', () {
      expect(p('عندي اجتماع بكرة الساعة 5').minuteOfDay, 17 * 60);
      expect(p('عندي اجتماع بكرة الساعة 9').minuteOfDay, 9 * 60);
      // Said at 15:00 for today: 8 o'clock means 20:00.
      expect(p('عندي اجتماع اليوم الساعة 8').minuteOfDay, 20 * 60);
    });
    test('half, quarter and colon times', () {
      expect(p('عندي لقاء بكرة الساعة 4 ونص العصر').minuteOfDay, 16 * 60 + 30);
      expect(p('عندي لقاء بكرة الساعة 9 الا ربع').minuteOfDay, 8 * 60 + 45);
      expect(p('عندي لقاء بكرة 17:30').minuteOfDay, 17 * 60 + 30);
      expect(p('عندي لقاء بكرة الساعة خمسة المغرب').minuteOfDay, 17 * 60);
    });
    test('repeat, duration and reminder', () {
      final c = p(
          'مذاكرة الشبكات كل يوم الساعة 8 مساء لمدة ساعتين وذكرني قبلها بنص ساعة');
      expect(c.repeat, 'daily');
      expect(c.minuteOfDay, 20 * 60);
      expect(c.durationMinutes, 120);
      expect(c.reminderMinutes, 30);
      expect(c.eventType, 'study');
      expect(c.title, 'مذاكرة الشبكات');
    });
    test('weekly on a named day', () {
      final c = p('أضف محاضرة الشبكات كل ثلاثاء الساعة 9');
      expect(c.repeat, isNot('none'));
      final d = p('أضف محاضرة الشبكات كل الثلاثاء الساعة 9');
      expect(d.repeat, 'weekly');
      expect(d.date, day(12, 15));
    });
    test('remind me in an hour', () {
      final c = p('ذكرني بعد ساعة أتصل بأحمد');
      expect(c.intent, AssistantIntent.addEvent);
      expect(c.date, day(12, 13));
      expect(c.minuteOfDay, 16 * 60);
      expect(c.reminderMinutes, 0);
      expect(c.title, 'أتصل بأحمد');
    });
    test('reminder snapped to an allowed choice', () {
      expect(ArabicCommandParser.snapReminder(10), 15);
      expect(ArabicCommandParser.snapReminder(120), 60);
      expect(ArabicCommandParser.snapReminder(2000), 1440);
    });
  });

  group('other commands', () {
    test('complete keeps only the task name', () {
      expect(p('علّم مهمة الفيزياء منجزة').title, 'الفيزياء');
      expect(p('أنجزت مهمة مراجعة الشبكات').title, 'مراجعة الشبكات');
    });
    test('postpone reason and new day', () {
      final c = p('أجّل مهمة الفيزياء إلى الخميس لأني مريض');
      expect(c.title, 'الفيزياء');
      expect(c.date, day(12, 17));
      expect(c.reason, 'لأني مريض');
    });
    test('move event', () {
      final c = p('انقل موعد اختبار الشبكات إلى الأحد القادم الساعة 10');
      expect(c.title, 'اختبار الشبكات');
      expect(c.date, day(12, 20));
      expect(c.minuteOfDay, 10 * 60);
    });
    test('note body keeps the text after the colon', () {
      final c =
          p('اكتب ملاحظة: الشبكات تعتمد على البروتوكولات\nوالطبقات السبع');
      expect(c.body, 'الشبكات تعتمد على البروتوكولات\nوالطبقات السبع');
      expect(c.title, 'الشبكات تعتمد على البروتوكولات');
      expect(p('دوّن أن الاختبار سيكون صعبًا يوم الأحد').body,
          'الاختبار سيكون صعبًا يوم الأحد');
    });
    test('goal metric, target and due date', () {
      final c = p('هدفي إنجاز 20 مهمة هذا الشهر');
      expect(c.goalMetric, 'tasks');
      expect(c.goalTarget, 20);
      expect(c.date, day(12, 31));
      final f = p('ضع هدف 10 ساعات تركيز خلال أسبوعين');
      expect(f.intent, AssistantIntent.addGoal);
      expect(f.goalMetric, 'focus_minutes');
      expect(f.goalTarget, 600);
      expect(f.date, day(12, 27));
    });
    test('focus title and minutes', () {
      final c = p('ابدأ جلسة تركيز 25 دقيقة على الشبكات');
      expect(c.durationMinutes, 25);
      expect(c.title, 'الشبكات');
    });
    test('briefing periods', () {
      expect(p('وش عندي بكرة').period, BriefingPeriod.tomorrow);
      expect(p('مهامي المتأخرة').period, BriefingPeriod.overdue);
      expect(p('ماذا عندي هذا الأسبوع').period, BriefingPeriod.week);
      expect(p('ماذا عندي اليوم').period, BriefingPeriod.today);
    });
    test('theme modes', () {
      expect(p('فعّل الوضع الليلي').themeMode, 'dark');
      expect(p('أطفئ الوضع الداكن').themeMode, 'light');
      expect(p('خلي المظهر فاتح').themeMode, 'light');
      expect(p('اجعل الوضع حسب النظام').themeMode, 'system');
      expect(p('صغّر الخط').textStep, -1);
    });
    test('search and navigation queries', () {
      expect(p('ابحث عن الشبكات').title, 'الشبكات');
      expect(p('افتح شاشة المكتبة').title, 'المكتبة');
      expect(p('لو سمحت افتح التقويم').title, 'التقويم');
    });
    test('task words outweigh sensitive words', () {
      expect(p('أضف مهمة مراجعة درجات الفصل').intent, AssistantIntent.addTask);
    });
  });
}
