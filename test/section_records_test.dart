import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/section_records.dart';

void main() {
  final now = DateTime.utc(2026, 11, 14);
  final row = <String, dynamic>{
    'id': 'record-a',
    'title': 'الإدارة',
    'body': 'مُحاضَرَة',
    'status': 'active'
  };
  test('الأرشفة لا تحذف السجل ويمكن عكسها', () {
    final archived = SectionRecords.setArchived(row, archived: true, now: now);
    expect(SectionRecords.isArchived(archived), isTrue);
    expect(archived['id'], 'record-a');
    final restored =
        SectionRecords.setArchived(archived, archived: false, now: now);
    expect(SectionRecords.isArchived(restored), isFalse);
    expect(restored['body'], 'مُحاضَرَة');
  });
  test('البحث العربي يتجاهل التشكيل وهمزات الألف', () {
    expect(SectionRecords.matches(row, 'الاداره'), isTrue);
    expect(SectionRecords.matches(row, 'محاضره'), isTrue);
    expect(SectionRecords.matches(row, 'رياضيات'), isFalse);
  });
  test('المؤرشف لا يظهر في البيانات النشطة', () {
    final records = [
      row,
      SectionRecords.setArchived(row, archived: true, now: now)
    ];
    expect(SectionRecords.filtered(records, archived: false).length, 1);
    expect(SectionRecords.filtered(records, archived: true).length, 1);
    expect(SectionRecords.filtered(records, status: 'done'), isEmpty);
  });
}
