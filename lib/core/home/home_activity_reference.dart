/// Resolves a Home activity to the *current* local source record. An event is
/// not proof that its source still exists. Never fall back to a similarly
/// named record, and never treat an offline history entry as a server audit.
class HomeActivityReference {
  static Map<String, String>? resolve({
    required Map<String, dynamic> event,
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required List<Map<String, dynamic>> focus,
  }) {
    final type = event['type']?.toString();
    final id = event['entityId'];
    if (type == 'task' || type == 'action') {
      if (id is! String || id.isEmpty) return null;
      final matches = tasks.where((task) => task['id'] == id).toList();
      if (matches.length != 1) return null;
      for (final task in matches) {
        return <String, String>{
          'type': 'task',
          'id': id,
          'title': task['title']?.toString() ?? 'مهمة محفوظة',
          'detail': task['done'] == true
              ? 'مكتملة في الخطة الحالية'
              : 'غير مكتملة في الخطة الحالية',
          'source': 'خطة الدراسة المحلية',
          if (task['date'] is String) 'date': task['date'] as String,
        };
      }
      return null;
    }
    if (type == 'lesson') {
      if (id is! String || id.isEmpty) return null;
      // An obsolete progress record is not an active lesson link. Both the
      // lesson and its progress must exist exactly once in the current store.
      final matches = nodes.where((node) => node['id'] == id).toList();
      final statuses = progress.where((row) => row['id'] == id).toList();
      if (matches.length != 1 || statuses.length != 1) return null;
      final row = statuses.single;
      final title = matches.single['title']?.toString() ?? id;
      return <String, String>{
        'type': 'lesson',
        'id': id,
        'title': title,
        'detail': switch (row['status']) {
          2 => 'مسجل كمكتمل؛ لا يعني إثبات إتقان المهارة',
          1 => 'قيد الدراسة',
          _ => 'لم يبدأ أو لا تتوفر حالة معتمدة',
        },
        'source': 'سجل تقدم الدروس المحلي',
      };
    }
    if (type == 'assessment') {
      if (id is! String || id.isEmpty) return null;
      final matches = assessments.where((row) => row['id'] == id).toList();
      if (matches.length != 1) return null;
      for (final row in matches) {
        final percent = row['percent'];
        return <String, String>{
          'type': 'assessment',
          'id': id,
          'title': 'محاولة تقييم ذاتي',
          'detail': percent is num && percent >= 0 && percent <= 100
              ? 'نتيجة التذكر الذاتي: ${percent.round()}%، وليست دليلاً مستقلاً على الإتقان'
              : 'نتيجة غير متاحة',
          'source': 'سجل محاولات التقييم المحلي',
        };
      }
      return null;
    }
    if (type == 'focus') {
      final ended = event['timestamp'];
      final started = event['practiceAt'];
      if (ended is! String || started is! String) return null;
      final eventEnd = DateTime.tryParse(ended);
      final eventStart = DateTime.tryParse(started);
      if (eventEnd == null || eventStart == null) return null;
      // HomeHub.activity normalizes timestamps to ISO8601. Stored records may
      // use a different but equivalent UTC representation, so match instants
      // rather than comparing raw strings.
      final matches = focus.where((row) {
        final rowEnd = DateTime.tryParse(row['endedAt']?.toString() ?? '');
        final rowStart = DateTime.tryParse(row['startedAt']?.toString() ?? '');
        return rowEnd != null &&
            rowStart != null &&
            rowEnd.isAtSameMomentAs(eventEnd) &&
            rowStart.isAtSameMomentAs(eventStart);
      }).toList();
      // Timestamps are not unique identifiers. Refuse ambiguous matches.
      if (matches.length != 1) return null;
      final session = matches.single;
      // Direct navigation must have a stable, unique session identifier.
      final sessionId = session['id'];
      if (sessionId is! String ||
          sessionId.isEmpty ||
          focus.where((row) => row['id'] == sessionId).length != 1) {
        return null;
      }
      final seconds = session['seconds'];
      return <String, String>{
        'type': 'focus',
        'id': session['id']?.toString() ?? '',
        'title': session['title']?.toString() ?? 'جلسة تركيز محفوظة',
        'detail': seconds is int && seconds >= 0
            ? 'مدة مؤقت مسجلة: ${(seconds / 60).toStringAsFixed(1)} دقيقة؛ ليست إثبات حضور'
            : 'مدة الجلسة غير متاحة',
        'source': 'سجل مؤقت التركيز المحلي',
      };
    }
    return null;
  }
}
