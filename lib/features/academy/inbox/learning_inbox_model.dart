const learningInboxScope =
    'private_internal_course_completion_in_app_notifications_only';
const learningInboxEvents = <String, String>{
  'requestLesson': 'طلب إنجاز درس بانتظار تحققك',
  'verifyLesson': 'تحقق المعلم من طلب إنجازك',
  'approveLesson': 'اعتماد إنجاز الدرس داخليًا',
  'rejectLesson': 'رفض طلب إنجاز الدرس',
  'revokeLesson': 'سحب اعتماد إنجاز الدرس',
  'approveCourse': 'اعتماد إتمام الدورة داخليًا',
  'revokeCourse': 'سحب اعتماد إتمام الدورة',
  'trainingFeedbackReturned': 'إعادة واجب للتعديل',
  'trainingFeedbackReviewed': 'مراجعة واجب تدريبي',
  'trainingDueSoon': 'اقتراب موعد تسليم واجب',
  'prerequisiteUnlocked': 'إتاحة متطلب تعليمي',
  'calendarReminder': 'تذكير بموعد أكاديمي',
};

class LearningInboxItem {
  LearningInboxItem.fromMap(Map<String, dynamic> data)
      : id = data['notificationId'] as String,
        courseId = data['courseId'] as String,
        eventType = data['eventType'] as String,
        status = data['status'] as String,
        revision = data['revision'] as int,
        createdOn = data['createdOn'] as String,
        dueOn = data['dueOn'] as String?,
        eventStartAtMs = data['eventStartAtMs'] as int? {
    if (id.isEmpty ||
        courseId.isEmpty ||
        revision < 1 ||
        !const {'read', 'unread'}.contains(status) ||
        !learningInboxEvents.containsKey(eventType) ||
        DateTime.tryParse(createdOn) == null ||
        (eventType == 'calendarReminder' &&
            (eventStartAtMs == null || eventStartAtMs! <= 0))) {
      throw const FormatException('invalid inbox item');
    }
  }
  final String id, courseId, eventType, status, createdOn;
  final String? dueOn;
  final int revision;
  final int? eventStartAtMs;
  bool get unread => status == 'unread';
  Map<String, dynamic> get readRequest =>
      {'notificationId': id, 'expectedRevision': revision};
}

class LearningInboxPage {
  LearningInboxPage.fromMap(Map<String, dynamic> data,
      {required String? status, required String? eventType})
      : items = (data['items'] as List)
            .map((v) =>
                LearningInboxItem.fromMap(Map<String, dynamic>.from(v as Map)))
            .toList(),
        cursor = data['nextCursor'] == null
            ? null
            : Map<String, dynamic>.from(data['nextCursor'] as Map) {
    if (data['scope'] != learningInboxScope ||
        data['pageSize'] != 20 ||
        items.length > 20 ||
        items.map((v) => v.id).toSet().length != items.length ||
        items.any((v) =>
            (status != null && v.status != status) ||
            (eventType != null && v.eventType != eventType)) ||
        (cursor != null &&
            (cursor!['id'] is! String ||
                cursor!['status'] != status ||
                cursor!['eventType'] != eventType ||
                items.isEmpty ||
                cursor!['id'] != items.last.id))) {
      throw const FormatException('invalid inbox page');
    }
  }
  final List<LearningInboxItem> items;
  final Map<String, dynamic>? cursor;
}

class LearningInboxCounts {
  LearningInboxCounts.fromMap(Map<String, dynamic> data)
      : total = data['total'] as int,
        unread = data['unread'] as int,
        read = data['read'] as int,
        consistent = data['consistent'] as bool {
    if (data['scope'] != learningInboxScope ||
        [total, unread, read].any((v) => v < 0) ||
        consistent != (total == unread + read)) {
      throw const FormatException('invalid inbox counts');
    }
  }
  final int total, unread, read;
  final bool consistent;
}
