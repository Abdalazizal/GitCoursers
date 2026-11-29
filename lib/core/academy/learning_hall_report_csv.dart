import '../export/safe_csv.dart';

/// Aggregate-only CSV. Never exports student identifiers or suppressed groups.
/// CSV is explicitly non-official and is not proof of attendance or learning.
String buildLearningHallCohortCsv(Map<String, dynamic> report) {
  if (report['scope'] != 'private_non_official_cohort' ||
      report['suppressed'] != false) {
    throw const FormatException('لا يمكن تصدير تقرير محجوب أو غير معتمد');
  }
  final denominator = report['denominator'];
  if (denominator is! int || denominator < 5) {
    throw const FormatException('حجم المجموعة لا يسمح بالتصدير');
  }
  final metrics = <String, String>{
    'denominator': 'عدد المسجلين دون تكرار',
    'observedStudents': 'عدد الطلاب ذوي نقاط المشاهدة',
    'startedStudents': 'عدد من بدأوا المشاهدة',
    'startedPercent': 'نسبة بدء المشاهدة',
    'nearEndStudents': 'عدد من بلغوا موضع 90%',
    'nearEndPercent': 'نسبة بلوغ موضع 90%',
    'meanObservedPositionPercent': 'متوسط موضع التشغيل',
  };
  final out = StringBuffer('\uFEFFmetric,value,description\r\n');
  String cell(Object value) => SafeCsv.cell(value);
  for (final entry in metrics.entries) {
    final value = report[entry.key];
    if (value is! num ||
        !value.isFinite ||
        value < 0 ||
        (entry.key.endsWith('Percent') && value > 100) ||
        (!entry.key.endsWith('Percent') && value > denominator)) {
      throw FormatException('مؤشر غير صالح: ${entry.key}');
    }
    out.writeln('${cell(entry.key)},${cell(value)},${cell(entry.value)}\r');
  }
  out.writeln(
      '${cell('scope')},${cell('private_non_official_cohort')},${cell('غير رسمي؛ ليس إثبات حضور أو إتقان')}\r');
  return out.toString();
}
