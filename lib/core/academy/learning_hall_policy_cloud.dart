/// Client-side rendering contract for approved course/lesson hall controls.
/// The server is always authoritative; none of these settings grant enrollment,
/// official completion, or entitlement to protected files.
class LearningHallPolicyCloud {
  const LearningHallPolicyCloud._();
  static const flags = <String, String>{
    'videoEnabled': 'تشغيل الفيديو',
    'audioEnabled': 'تشغيل الصوت',
    'pdfEnabled': 'قراءة ملفات PDF',
    'notesEnabled': 'ملاحظات الطالب السحابية',
    'allowDownload': 'السماح بروابط تنزيل الملفات',
    'allowOffline': 'سياسة نسخ الدراسة دون اتصال (ترخيص النسخ لم يربط بعد)',
    'allowExport': 'سياسة تصدير الدفتر (بعض المسارات المحلية خارج الربط)',
    'allowAssistant': 'سياسة المساعد التعليمي (خدمة AI لم توصل بعد)',
    'allowLiveSessions': 'سياسة الجلسات المباشرة (محرك البث غير موصل)',
    'allowStudentComments': 'سياسة النقاشات (نظام الإشراف غير موصل)',
    'requireCaptions': 'سياسة الترجمة النصية (التحقق الآلي غير موصل)',
    'requireActivityReview': 'سياسة مراجعة النشاط (ليست شرطًا للإنجاز الرسمي)',
  };
  static const defaults = <String, dynamic>{
    'videoEnabled': true,
    'audioEnabled': true,
    'pdfEnabled': true,
    'notesEnabled': true,
    'allowDownload': true,
    'allowOffline': false,
    'allowExport': true,
    'allowAssistant': false,
    'allowLiveSessions': false,
    'allowStudentComments': false,
    'requireCaptions': false,
    'requireActivityReview': false,
    'maxPlaybackSpeed': 1.5,
    'maxDownloads': 50,
    'offlineDays': 0,
    'maxFileMiB': 24,
  };
  static const scope =
      'approved_learning_hall_controls_not_official_learning_evidence';
  static Map<String, dynamic>? parseEffective(Object? response) {
    if (response is! Map) return null;
    final data = Map<String, dynamic>.from(response);
    if (data['scope'] != scope ||
        data['courseRevision'] is! int ||
        data['lessonRevision'] is! int ||
        data['settings'] is! Map ||
        data['courseRevision'] < 0 ||
        data['lessonRevision'] < 0) {
      return null;
    }
    final settings = Map<String, dynamic>.from(data['settings'] as Map);
    if (settings.length != defaults.length ||
        settings.keys.any((k) => !defaults.containsKey(k))) {
      return null;
    }
    for (final key in flags.keys) {
      if (settings[key] is! bool) return null;
    }
    if (![1, 1.25, 1.5, 1.75, 2].contains(settings['maxPlaybackSpeed']) ||
        settings['maxDownloads'] is! int ||
        settings['maxDownloads'] < 0 ||
        settings['maxDownloads'] > 50 ||
        settings['offlineDays'] is! int ||
        settings['offlineDays'] < 0 ||
        settings['offlineDays'] > 30 ||
        settings['maxFileMiB'] is! int ||
        settings['maxFileMiB'] < 1 ||
        settings['maxFileMiB'] > 48) {
      return null;
    }
    if ((settings['allowOffline'] && !settings['allowDownload']) ||
        (!settings['allowDownload'] && settings['maxDownloads'] != 0) ||
        (settings['allowDownload'] && settings['maxDownloads'] == 0) ||
        (!settings['allowOffline'] && settings['offlineDays'] != 0) ||
        (settings['allowOffline'] && settings['offlineDays'] == 0)) {
      return null;
    }
    return {...data, 'settings': settings};
  }
}
