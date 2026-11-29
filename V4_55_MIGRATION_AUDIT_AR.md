# V4.55 — دفعة تحويل الوقت ومراجعة المصدر

تم فحص 323 ملف Dart في lib.

## تعديلات فعلية
- إزالة مدخلات الدقائق التوافقية المكررة من محرر إعدادات الطالب؛ الثواني هي المدخل الأساسي، والدقائق مشتقة عند الحفظ.
- إدراج durationSeconds ضمن حقول إصدار محتوى الدروس حتى يُرصد تعديل الثواني.
- عدم فرض خمس دقائق على تقديرات التوصيات القصيرة.
- التحقق من الاستراحة بالثواني عند توفير breakSeconds مباشرة.
- إضافة DurationMigration لتحويل مجموعات المهام والجلسات والمناهج والتوصيات والإعدادات مع الحفاظ على البيانات القديمة.
- إضافة خمسة اختبارات انحدار للهجرة والثواني وتغيير إصدارات الدروس.

## نتيجة مسح ثابت (ليس إثباتًا لاكتمال التحويل)

عدد المواضع المرشحة للمراجعة في تعبيرات الدقائق: 24

- `lib/features/academy/audio_lesson_screen.dart:214` — `final m = d.inMinutes.remainder(60);`
- `lib/features/home/home_coach_screen.dart:106` — `final start = DateTime.now().add(Duration(minutes: startDelay));`
- `lib/features/calendar/academic_calendar_screen.dart:339` — `var end = source == null ? start.add(const Duration(minutes: 45))`
- `lib/features/calendar/academic_calendar_screen.dart:494` — `onPressed: () => update(() => end = start.add(Duration(minutes: minutes)))),`
- `lib/features/calendar/academic_calendar_screen.dart:504` — `? const Duration(minutes: 45) : length);`
- `lib/features/calendar/academic_calendar_screen.dart:509` — `start = start.add(const Duration(minutes: 15));`
- `lib/features/calendar/academic_calendar_screen.dart:510` — `end = end.add(const Duration(minutes: 15));`
- `lib/features/calendar/academic_calendar_screen.dart:515` — `start = start.subtract(const Duration(minutes: 15));`
- `lib/features/calendar/academic_calendar_screen.dart:516` — `end = end.subtract(const Duration(minutes: 15));`
- `lib/features/calendar/academic_calendar_screen.dart:525` — `? const Duration(minutes: 45) : length);`
- `lib/features/notifications/notification_center.dart:30` — `timer = Timer.periodic(const Duration(minutes: 1), (_) {`
- `lib/features/home/widgets/persistent_study_timer.dart:13` — `if (minutes is int && minutes >= 1 && minutes <= 480) return minutes * 60;`
- `lib/features/home/widgets/student_recent_activity.dart:29` — `if(!elapsed.isNegative && elapsed.inMinutes<60) return 'منذ ${elapsed.inMinutes} دقيقة';`
- `lib/core/academy/academy_duration.dart:7` — `return minutes is int && minutes > 0 ? minutes * 60 : 0;`
- `lib/core/learning/day_timeline.dart:35` — `final next = start.add(Duration(minutes: steps * stepMinutes));`
- `lib/core/home/home_task_actions.dart:13` — `final exact = durationSeconds ?? minutes * 60;`
- `lib/core/calendar/calendar_reminder_rules.dart:50` — `final time = start.subtract(Duration(minutes: minutes));`
- `lib/core/calendar/academic_calendar.dart:47` — `'fixedOffsetMinutes': startsAt.timeZoneOffset.inMinutes,`
- `lib/core/calendar/academic_calendar.dart:71` — `'fixedOffsetMinutes': startsAt.timeZoneOffset.inMinutes,`
- `lib/core/calendar/academic_calendar.dart:107` — `end.difference(start).inMinutes > 7 * 24 * 60 ||`
- `lib/core/calendar/academic_calendar.dart:141` — `final localBase = base.add(Duration(minutes: offset));`
- `lib/core/calendar/academic_calendar.dart:170` — `.subtract(Duration(minutes: offset));`
- `lib/core/calendar/academic_calendar.dart:221` — `if (event['repeat'] == 'monthly') 'RRULE:FREQ=MONTHLY;BYMONTHDAY=${DateTime.parse(event['startUtc'] as String).add(Duration(minutes: event['`
- `lib/core/notifications/reminder_schedule.dart:13` — `final at = start.subtract(Duration(minutes: minutesBefore));`

## حدود التحقق
- لم يتم تشغيل Flutter analyze/test: Flutter SDK غير متوفر هنا.
- الهجرة المتاحة دوال صريحة؛ لا يتم تعديل البيانات المخزنة تلقائيًا عند بدء التطبيق، منعًا لتغيير غير مختبر.
- لا يعني غياب تعبيرات الدقائق في المسح اكتمال جميع المسارات؛ يجب اختبار الاستيراد والتصدير على Android والويب.