import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../projects/project_schedule.dart';
import '../calendar/academic_calendar.dart';
import '../calendar/calendar_reminder_rules.dart';
import 'reminder_schedule.dart';
import 'notification_preferences.dart';
import 'review_notification_schedule.dart';

/// Android-only scheduled notifications. Web/other platforms retain in-app reminders.
class LocalReminders {
  LocalReminders._();
  static final instance = LocalReminders._();
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void> _calendarScheduleTail = Future<void>.value();
  Future<void> _studyScheduleTail = Future<void>.value();
  Future<void> _digestScheduleTail = Future<void>.value();
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> _ensureInitialized() async {
    if (!supported) return false;
    if (!_initialized) {
      tzdata.initializeTimeZones();
      const android = AndroidInitializationSettings('@drawable/ic_launcher');
      _initialized = await _plugin
              .initialize(const InitializationSettings(android: android)) ??
          false;
    }
    return _initialized;
  }

  Future<bool> initializeAndRequestPermission() async {
    if (!await _ensureInitialized()) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// Queue study notification changes. A newer disable cannot be undone by an
  /// older in-flight scheduling request. The queue is independent from calendar
  /// and overdue-digest notifications, which own different ID namespaces.
  Future<void> sync(List<Map<String, dynamic>> sessions,
      {required bool enabled,
      required int minutesBefore,
      Map<String, dynamic>? preferences}) async {
    final previous = _studyScheduleTail;
    final completed = Completer<void>();
    _studyScheduleTail = completed.future;
    try {
      await previous;
      await _replaceStudyReminders(sessions,
          enabled: enabled,
          minutesBefore: minutesBefore,
          preferences: preferences);
    } finally {
      completed.complete();
    }
  }

  Future<void> _replaceStudyReminders(List<Map<String, dynamic>> sessions,
      {required bool enabled,
      required int minutesBefore,
      Map<String, dynamic>? preferences}) async {
    if (!supported) return;
    // Disabling reminders must still cancel previously scheduled alarms even
    // when notification permission has since been revoked.
    if (enabled) {
      final permission = await initializeAndRequestPermission();
      if (!permission) throw StateError('لم يتم السماح بإشعارات الهاتف');
    } else if (!await _ensureInitialized()) {
      return;
    }
    // Only cancel IDs managed by the study planner, not unrelated notifications.
    final pending = await _plugin.pendingNotificationRequests();
    final ids = {
      for (final s in sessions)
        for (var slot = 0; slot < 5; slot++)
          ReminderSchedule.notificationIdForSlot(s['id'], slot)
    };
    // Previously deleted sessions are tracked separately in persistent settings by the caller.
    // A pending request is a study reminder when its payload says so, or when it has
    // no payload and its ID matches a session. Project and review requests never match.
    final legacyIds = sessions
        .map((s) => ReminderSchedule.legacyNotificationId(s['id']))
        .toSet();
    for (final n in pending) {
      final payload = n.payload;
      final studyByPayload =
          payload != null && payload.startsWith('academy:session:');
      final studyByIdOnly = payload == null &&
          !ReminderSchedule.isReservedId(n.id) &&
          (ids.contains(n.id) || legacyIds.contains(n.id));
      if (studyByPayload || studyByIdOnly) await _plugin.cancel(n.id);
    }
    if (!enabled) return;
    final now = DateTime.now();
    for (final s in sessions) {
      final times = ReminderSchedule.scheduledTimes(s, minutesBefore, now,
          preferences: NotificationPreferences.normalize(preferences));
      final category = s['category'] == 'exam' ? 'exam' : 'study';
      for (var slot = 0; slot < times.length; slot++) {
        final when = times[slot];
        await _plugin.zonedSchedule(
          ReminderSchedule.notificationIdForSlot(s['id'], slot),
          category == 'exam'
              ? 'موعد الاختبار: ${s['title']}'
              : 'موعد المذاكرة: ${s['title']}',
          'المادة: ${s['subject'] ?? ''} • تبدأ الجلسة قريباً',
          tz.TZDateTime.from(when.toUtc(), tz.UTC),
          const NotificationDetails(
              android: AndroidNotificationDetails(
                  'study_sessions_v320', 'تذكيرات الدراسة',
                  channelDescription: 'تنبيهات جلسات الدراسة المجدولة',
                  importance: Importance.high,
                  priority: Priority.high)),
          payload: 'academy:session:${s['id']}:$slot',
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    }
  }

  /// Calendar-only Android reminders. The 55–59 million namespace avoids
  /// study (>=100 million), projects (40 million), and review IDs. Every
  /// cancellation checks its own payload so other channels remain intact.
  /// Web continues to show reminders in the in-app notification center.
  Future<void> syncCalendarReminders(List<Map<String, dynamic>> events,
      {required bool enabled}) async {
    // Serialize edits and enable/disable actions. A late old scheduling call
    // must not re-create an alarm after a newer cancellation.
    final previous = _calendarScheduleTail;
    final completed = Completer<void>();
    _calendarScheduleTail = completed.future;
    try {
      await previous;
      await _scheduleCalendarReminders(events, enabled: enabled);
    } finally {
      completed.complete();
    }
  }

  Future<void> _scheduleCalendarReminders(List<Map<String, dynamic>> events,
      {required bool enabled}) async {
    if (!supported) return;
    if (AcademicCalendar.validate(events).isNotEmpty) {
      throw const FormatException(
          'بيانات التقويم غير سليمة؛ لم تُجدول التنبيهات');
    }
    if (!await _ensureInitialized()) return;
    if (enabled && !await initializeAndRequestPermission()) {
      throw StateError('إذن تنبيهات Android غير متاح');
    }
    final pending = await _plugin.pendingNotificationRequests();
    // Permission is not required to cancel already-owned notifications.
    for (final request in pending) {
      if (request.payload?.startsWith('academy:calendar:') == true) {
        await _plugin.cancel(request.id);
      }
    }
    if (!enabled) return;
    final now = DateTime.now();
    final windowEnd = now.add(const Duration(days: 31));
    final occurrences = AcademicCalendar.occurrences(
        events, now.subtract(const Duration(days: 1)), windowEnd);
    final alarms = CalendarReminderRules.upcoming(occurrences, now);
    final usedIds = <int>{};
    for (final alarm in alarms) {
      var hash = 0x811c9dc5;
      for (final unit in alarm.identity.codeUnits) {
        hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
      }
      var id = 55000000 + (hash & 0x7fffffff) % 4000000;
      while (!usedIds.add(id)) {
        id = id == 58999999 ? 55000000 : id + 1;
      }
      await _plugin.zonedSchedule(
        id,
        'موعدك الأكاديمي: ${alarm.title}',
        alarm.minutesBefore == 0
            ? 'حان وقت الموعد'
            : 'يبدأ الموعد بعد ${alarm.minutesBefore} دقيقة',
        tz.TZDateTime.from(alarm.notifyAtUtc, tz.UTC),
        const NotificationDetails(
            android: AndroidNotificationDetails(
                'academic_calendar_v404', 'التقويم الأكاديمي',
                channelDescription:
                    'تذكيرات المواعيد الأكاديمية التي اختارها المستخدم',
                importance: Importance.high,
                priority: Priority.high)),
        payload: 'academy:calendar:${alarm.identity}',
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  /// Fixed ID for the overdue-tasks digest; rescheduling replaces it.
  static const overdueDigestId = 20260318;

  /// Serializes every digest edit so an older async request cannot recreate
  /// an alarm after a newer cancellation. Cancellation works without permission.
  Future<void> syncOverdueDigest(
      {required DateTime? when, required int count}) async {
    if (count < 0) throw ArgumentError.value(count, 'count');
    final previous = _digestScheduleTail;
    final completed = Completer<void>();
    _digestScheduleTail = completed.future;
    try {
      await previous;
      await _replaceOverdueDigest(when: when, count: count);
    } finally {
      completed.complete();
    }
  }

  Future<void> _replaceOverdueDigest(
      {required DateTime? when, required int count}) async {
    if (!supported) return;
    if (!await _ensureInitialized()) {
      if (when != null && count > 0) {
        throw StateError('تعذر تهيئة إشعارات Android');
      }
      return;
    }
    // Cancel even when permission has been revoked or no overdue tasks remain.
    await _plugin.cancel(overdueDigestId);
    if (when == null || count == 0) return;
    if (!when.isAfter(DateTime.now())) {
      throw const FormatException(
          'موعد تذكير المهام المتأخرة يجب أن يكون مستقبليًا');
    }
    if (!await initializeAndRequestPermission()) {
      throw StateError('لم يتم السماح بإشعارات الهاتف');
    }
    await _plugin.zonedSchedule(
      overdueDigestId,
      'لديك $count مهام متأخرة',
      'افتح المهام العاجلة لتأجيلها أو تجزئتها',
      tz.TZDateTime.from(when.toUtc(), tz.UTC),
      const NotificationDetails(
          android: AndroidNotificationDetails(
              'overdue_tasks_v346', 'المهام المتأخرة',
              channelDescription: 'تذكير يومي واحد بالمهام المتأخرة',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority)),
      payload: 'academy:overdue:digest',
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Schedules one upcoming review notification, without changing study reminders.
  Future<void> syncReview(
      {required List<Map<String, dynamic>> questions,
      required List<Map<String, dynamic>> states,
      required Map<String, dynamic> preferences}) async {
    if (!supported) return;
    final allowed = await initializeAndRequestPermission();
    if (!allowed) throw StateError('لم يتم السماح بإشعارات الهاتف');
    await _plugin.cancel(ReviewNotificationSchedule.notificationId);
    final when = ReviewNotificationSchedule.next(
        questions: questions,
        states: states,
        now: DateTime.now(),
        preferences: preferences);
    if (when == null) return;
    await _plugin.zonedSchedule(
      ReviewNotificationSchedule.notificationId,
      'حان وقت مراجعة معلوماتك',
      'افتح الأكاديمية وراجع الأسئلة المستحقة',
      tz.TZDateTime.from(when.toUtc(), tz.UTC),
      const NotificationDetails(
          android: AndroidNotificationDetails(
              'spaced_review_v322', 'تذكيرات المراجعة',
              channelDescription:
                  'تذكير بمراجعة الأسئلة وفق جدول المراجعة المتباعدة',
              importance: Importance.high,
              priority: Priority.high)),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Replaces every project deadline reminder with [reminders] (from ProjectSchedule.reminders).
  /// Only IDs in the project range are cancelled, so study and review reminders stay intact.
  Future<void> syncProjectReminders(
      List<Map<String, dynamic>> reminders) async {
    if (!supported) return;
    final allowed = await initializeAndRequestPermission();
    if (!allowed) throw StateError('لم يتم السماح بإشعارات الهاتف');
    for (var i = 0; i < ProjectSchedule.maxReminders; i++) {
      await _plugin.cancel(ProjectSchedule.reminderIdBase + i);
    }
    for (final r in reminders.take(ProjectSchedule.maxReminders)) {
      await _plugin.zonedSchedule(
        r['id'] as int,
        r['title'] as String,
        r['body'] as String,
        tz.TZDateTime.from((r['at'] as DateTime).toUtc(), tz.UTC),
        const NotificationDetails(
            android: AndroidNotificationDetails(
                'project_deadlines_v380', 'مواعيد المشاريع',
                channelDescription:
                    'تذكير بمواعيد المشاريع والمراحل والمهام المفتوحة',
                importance: Importance.high,
                priority: Priority.high)),
        payload: 'projects:deadline',
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  /// Cancels the reminder of a deleted session, including one scheduled under the
  /// older ID formula. Project and review IDs are never cancelled here.
  Future<void> cancelSession(Object? id) async {
    if (!supported) return;
    await _plugin.cancel(ReminderSchedule.notificationId(id));
    // A legacy ID at or above minNotificationId may equal another active session's
    // new ID, so only IDs below that range are cancelled here. Those left above it
    // are removed by the payload check in sync.
    final legacy = ReminderSchedule.legacyNotificationId(id);
    if (legacy < ReminderSchedule.minNotificationId &&
        !ReminderSchedule.isReservedId(legacy)) {
      await _plugin.cancel(legacy);
    }
  }
}
