import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/library/library_catalog.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';

void main() {
  final start = DateTime.utc(2026, 11, 14, 8);
  Map<String, dynamic> book() => LibraryCatalog.createItem(
      id: 'lib_1',
      title: ' الفيزياء العملية ',
      type: 'book',
      author: 'مؤلف تجريبي',
      text: 'قانون أوم ومقاومة الدائرة',
      sourceUrl: 'https://example.org/book',
      license: 'personal',
      collection: 'العلوم',
      tags: ['فيزياء', ' الفيزياء ', 'كهرباء'],
      now: start);
  Map<String, dynamic> note() => LibraryCatalog.createAnnotation(
      id: 'n1',
      itemId: 'lib_1',
      content: 'معادلة مهمة',
      quote: 'قانون أوم',
      location: 'ص 14',
      now: start);

  test('فهرسة كتاب والتحقق من التواريخ والوسوم والمصدر', () {
    final entry = book();
    expect(entry['title'], 'الفيزياء العملية');
    expect(entry['license'], 'personal');
    expect(entry['sourceUrl'], 'https://example.org/book');
    expect((entry['tags'] as List).length, 3);
    expect(LibraryCatalog.validateItems([entry]), isEmpty);
    expect(LibraryCatalog.citation(entry), contains('مؤلف تجريبي'));
  });

  test('التعديل يحافظ على الهوية والمفضلة والتقدم', () {
    final original = LibraryCatalog.toggleFlag(book(), 'favorite',
        now: start.add(const Duration(hours: 1)));
    final revised = LibraryCatalog.editItem(original,
        title: 'نسخة محدثة',
        type: 'book',
        author: 'مؤلف',
        description: 'تدريب',
        text: 'فقرة',
        sourceUrl: '',
        license: 'unknown',
        collection: 'مراجعة',
        tags: ['إثراء'],
        now: start.add(const Duration(hours: 2)));
    expect(revised['id'], 'lib_1');
    expect(revised['favorite'], isTrue);
    expect(revised['createdAt'], book()['createdAt']);
    expect(revised['updatedAt'], isNot(original['updatedAt']));
    expect(LibraryCatalog.validateItems([revised]), isEmpty);
  });

  test('معدل القراءة محصور، ويمكن حفظ اكتمال المادة دون تقدير وهمي', () {
    final entry = LibraryCatalog.setProgress(book(), 100,
        now: start.add(const Duration(minutes: 35)));
    expect(entry['progress'], 100);
    expect(LibraryCatalog.metrics([entry], [note()])['finished'], 1);
    expect(() => LibraryCatalog.setProgress(entry, 101), throwsFormatException);
    expect(() => LibraryCatalog.setProgress(entry, -3), throwsFormatException);
  });

  test('ترابط الملاحظات مع المصدر ومنع المواد المكررة واليتيمة', () {
    expect(LibraryCatalog.validateAll([book()], [note()]), isEmpty);
    expect(LibraryCatalog.validateItems([book(), book()]), isNotEmpty);
    expect(LibraryCatalog.validateAll([], [note()]), isNotEmpty);
    final edited = LibraryCatalog.editAnnotation(note(),
        content: 'تمت المراجعة',
        quote: 'اقتباس',
        location: 'صفحة 20',
        now: start.add(const Duration(hours: 3)));
    expect(edited['itemId'], 'lib_1');
    expect(edited['content'], 'تمت المراجعة');
    expect(LibraryCatalog.validateAll([book()], [edited]), isEmpty);
  });

  test('يرفض روابط JS وHTTP والحقول الزائدة', () {
    for (final url in [
      'javascript:alert(1)',
      'http://example.org/x',
      'https://user:secret@example.org/x',
      'https://example.org/\nBad'
    ]) {
      expect(
          () => LibraryCatalog.createItem(
              id: 'bad', title: 'غير آمن', sourceUrl: url, now: start),
          throwsFormatException);
    }
    expect(
        LibraryCatalog.validateItems([
          {...book(), 'license': 'pirated'}
        ]),
        isNotEmpty);
    expect(
        LibraryCatalog.validateItems([
          {...book(), 'progress': 150}
        ]),
        isNotEmpty);
    expect(
        LibraryCatalog.validateItems([
          {...book(), 'text': List.filled(150001, 'x').join()}
        ]),
        isNotEmpty);
  });

  test('بحث عربي بالكتابة المبسطة والوسوم والترخيص والتخزين المحلي', () {
    final a = book();
    final b = LibraryCatalog.createItem(
        id: 'v2',
        title: 'لغة إنجليزية',
        type: 'video',
        license: 'unknown',
        now: start);
    expect(LibraryCatalog.search([a, b], query: 'قانون اوم').length, 1);
    expect(LibraryCatalog.search([a, b], type: 'video').single['id'], 'v2');
    expect(LibraryCatalog.search([a, b], offlineTextOnly: true).single['id'],
        'lib_1');
    expect(LibraryCatalog.search([a, b], license: 'personal').length, 1);
    expect(LibraryCatalog.search([a, b], favoritesOnly: true), isEmpty);
    final starred = LibraryCatalog.toggleFlag(a, 'favorite', now: start);
    expect(LibraryCatalog.search([starred, b], favoritesOnly: true).length, 1);
    final archived = LibraryCatalog.toggleFlag(a, 'archived', now: start);
    expect(LibraryCatalog.search([archived]), isEmpty);
    expect(LibraryCatalog.search([archived], archived: true).length, 1);
  });

  test('تصدير مكتبة واستيرادها يرفض تشويه النطاق والروابط', () {
    final payload = LibraryCatalog.exportJson([book()], [note()]);
    final decoded = LibraryCatalog.decodeJson(payload);
    expect(decoded[LibraryCatalog.itemsKey]!.single['id'], 'lib_1');
    expect(decoded[LibraryCatalog.annotationsKey]!.single['itemId'], 'lib_1');
    expect(() => LibraryCatalog.decodeJson('{"format":"wrong"}'),
        throwsFormatException);
    expect(
        () => LibraryCatalog.decodeJson(
            LibraryCatalog.exportJson([book()], [note()])
                .replaceFirst('"itemId":"lib_1"', '"itemId":"missing"')),
        throwsFormatException);
  });

  test('نسخ مساحة العمل تستعيد مجموعتي المكتبة معاً فقط', () {
    final valid = WorkspaceBackupCodec.encode({
      LibraryCatalog.itemsKey: [book()],
      LibraryCatalog.annotationsKey: [note()],
    }, exportedAt: start);
    expect(
        WorkspaceBackupCodec.decode(
                valid, [LibraryCatalog.itemsKey, LibraryCatalog.annotationsKey])
            .length,
        2);
    final partial = WorkspaceBackupCodec.encode({
      LibraryCatalog.itemsKey: [book()]
    }, exportedAt: start);
    expect(
        () => WorkspaceBackupCodec.decode(
            partial, [LibraryCatalog.itemsKey, LibraryCatalog.annotationsKey]),
        throwsFormatException);
    final invalid = WorkspaceBackupCodec.encode({
      LibraryCatalog.itemsKey: [book()],
      LibraryCatalog.annotationsKey: [
        {...note(), 'itemId': 'gone'}
      ],
    }, exportedAt: start);
    expect(
        () => WorkspaceBackupCodec.decode(
            invalid, [LibraryCatalog.itemsKey, LibraryCatalog.annotationsKey]),
        throwsFormatException);
  });
}
