import 'dart:convert';

/// Pure draft planner. No Firestore writes and no bypass of institutional approval.
/// Visual gestures never round an existing slot's seconds; only the target grid
/// coordinate has a user-selected resolution. Approved official sessions must be
/// explicitly detached before their time or day can be changed.
class AcademySchedulePlacement {
  static Map<String, dynamic> clone(Map<String, dynamic> plan) =>
      Map<String, dynamic>.from(jsonDecode(jsonEncode(plan)) as Map);

  static List<dynamic> _daySlots(Map<String, dynamic> plan, int day) {
    if (day < 0 || day > 6) throw StateError('اليوم غير صالح');
    final days = plan['days'] as List?;
    if (days == null || days.length != 7) {
      throw StateError('خطة الأيام غير صالحة');
    }
    final row = days[day] as Map;
    if (row['enabled'] != true) throw StateError('اليوم المستهدف غير مفعّل');
    return row['slots'] as List;
  }

  static Map<String, dynamic> move(
    Map<String, dynamic> original, {
    required String id,
    required int sourceDay,
    required int targetDay,
    required String track,
    required int startSecond,
    bool detachOfficialSession = false,
  }) {
    final plan = clone(original);
    final origin = _daySlots(plan, sourceDay);
    final index = origin.indexWhere((v) => v is Map && v['id'] == id);
    if (index < 0) throw StateError('النشاط المحدد غير موجود');
    final source = Map<String, dynamic>.from(origin[index] as Map);
    final duration = (source['endSecond'] as num).toInt() -
        (source['startSecond'] as num).toInt();
    if (duration < 1 || startSecond < 0 || startSecond + duration > 86400) {
      throw StateError('النشاط يخرج عن حدود اليوم');
    }
    if (track.isEmpty || !RegExp(r'^[A-Za-z0-9_\-]{1,120}$').hasMatch(track)) {
      throw StateError('اسم المسار غير صالح');
    }
    final target = _daySlots(plan, targetDay);
    final changing = sourceDay != targetDay ||
        (source['startSecond'] as num).toInt() != startSecond ||
        '${source['track']}' != track;
    if ('${source['sessionId'] ?? ''}'.isNotEmpty &&
        changing &&
        !detachOfficialSession) {
      throw StateError(
          'يجب تأكيد فصل الحصة الرسمية قبل تغيير موعدها أو مسارها');
    }
    for (final entry in target) {
      if (entry is! Map || entry['id'] == id || entry['track'] != track) {
        continue;
      }
      final a = (entry['startSecond'] as num).toInt();
      final b = (entry['endSecond'] as num).toInt();
      if (startSecond < b && a < startSecond + duration) {
        throw StateError('يوجد تعارض زمني في المسار المستهدف');
      }
    }
    if (sourceDay != targetDay && target.length >= 24) {
      throw StateError('الحد الأقصى 24 نشاطًا في اليوم');
    }
    origin.removeAt(index);
    source['startSecond'] = startSecond;
    source['endSecond'] = startSecond + duration;
    source['track'] = track;
    if (changing && detachOfficialSession) source['sessionId'] = '';
    target.add(source);
    target.sort(
        (a, b) => (a['startSecond'] as num).compareTo(b['startSecond'] as num));
    return plan;
  }

  static Map<String, dynamic> copyDay(
    Map<String, dynamic> original, {
    required int sourceDay,
    required Set<int> targetDays,
    required bool replaceExisting,
    required String Function(int day, int index) newId,
  }) {
    if (targetDays.isEmpty || targetDays.contains(sourceDay)) {
      throw StateError('اختر يومًا مستهدفًا مختلفًا على الأقل');
    }
    final plan = clone(original);
    final source = _daySlots(plan, sourceDay);
    for (final day in targetDays) {
      final destination = _daySlots(plan, day);
      if (destination.length + source.length > 24 && !replaceExisting) {
        throw StateError('يتجاوز النسخ سعة اليوم المحددة');
      }
      final originalSlots =
          replaceExisting ? <dynamic>[] : List<dynamic>.from(destination);
      for (var i = 0; i < source.length; i++) {
        final item = Map<String, dynamic>.from(source[i] as Map);
        item['id'] = newId(day, i);
        // An official session cannot be cloned to a different calendar day.
        item['sessionId'] = '';
        final start = (item['startSecond'] as num).toInt();
        final end = (item['endSecond'] as num).toInt();
        if (originalSlots.any((v) =>
            v is Map &&
            v['track'] == item['track'] &&
            start < (v['endSecond'] as num).toInt() &&
            (v['startSecond'] as num).toInt() < end)) {
          throw StateError('يتداخل أحد الأنشطة المنسوخة مع جدول يوم مستهدف');
        }
        originalSlots.add(item);
      }
      originalSlots.sort((a, b) =>
          (a['startSecond'] as num).compareTo(b['startSecond'] as num));
      destination.clear();
      destination.addAll(originalSlots);
    }
    return plan;
  }

  static Map<String, dynamic> resize(
    Map<String, dynamic> original, {
    required String id,
    required int day,
    required int deltaSeconds,
    bool detachOfficialSession = false,
  }) {
    final plan = clone(original);
    final rows = _daySlots(plan, day);
    final index = rows.indexWhere((v) => v is Map && v['id'] == id);
    if (index < 0) throw StateError('النشاط غير موجود');
    final item = Map<String, dynamic>.from(rows[index] as Map);
    final start = (item['startSecond'] as num).toInt();
    final end = (item['endSecond'] as num).toInt() + deltaSeconds;
    if (end > 86400 || end <= start) {
      throw StateError('مدة النشاط تتجاوز حدود اليوم');
    }
    if (deltaSeconds != 0 &&
        '${item['sessionId'] ?? ''}'.isNotEmpty &&
        !detachOfficialSession) {
      throw StateError('تغيير مدة حصة رسمية يتطلب فصل ارتباطها أولًا');
    }
    for (final other in rows) {
      if (other is! Map ||
          other['id'] == id ||
          other['track'] != item['track']) {
        continue;
      }
      if (start < (other['endSecond'] as num).toInt() &&
          (other['startSecond'] as num).toInt() < end) {
        throw StateError('التمديد يتداخل مع نشاط آخر في المسار');
      }
    }
    item['endSecond'] = end;
    if (deltaSeconds != 0 && detachOfficialSession) item['sessionId'] = '';
    rows[index] = item;
    return plan;
  }
}
