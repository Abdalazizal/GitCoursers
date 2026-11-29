import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/offline_study_packs.dart';

Map<String, dynamic> lesson(String id, {String? body, String? sourceVersion}) =>
    {
      'id': id,
      'title': 'درس $id',
      'body': body ?? 'نص الدرس',
      'outcome': '',
      'description': '',
      'sourceRef': 'مرجع',
      'sourceVersion': sourceVersion ?? '2026-11-01T00:00:00.000Z',
    };

Map<String, dynamic> pack(
        {String id = 'P1', String title = 'حزمة', int lessons = 1}) =>
    {
      'kind': OfflineStudyPacks.kind,
      'schemaVersion': 1,
      'id': id,
      'title': title,
      'createdAt': '2026-11-01T00:00:00.000Z',
      'archived': false,
      'lessons': [for (var i = 0; i < lessons; i++) lesson('L$i')],
      'attachments': <Map<String, dynamic>>[],
    };

void main() {
  test('a complete pack passes validation', () {
    expect(() => OfflineStudyPacks.validatePack(pack()), returnsNormally);
  });

  test('pack id: 120 characters pass, 121 fail', () {
    expect(() => OfflineStudyPacks.validatePack(pack(id: 'a' * 120)),
        returnsNormally);
    expect(() => OfflineStudyPacks.validatePack(pack(id: 'a' * 121)),
        throwsFormatException);
  });

  test('pack title: 160 characters pass, 161 fail, blank fails', () {
    expect(() => OfflineStudyPacks.validatePack(pack(title: 'a' * 160)),
        returnsNormally);
    expect(() => OfflineStudyPacks.validatePack(pack(title: 'a' * 161)),
        throwsFormatException);
    expect(() => OfflineStudyPacks.validatePack(pack(title: '   ')),
        throwsFormatException);
  });

  test('lesson count: 24 pass, 25 fail, zero fails', () {
    expect(() => OfflineStudyPacks.validatePack(pack(lessons: 24)),
        returnsNormally);
    expect(() => OfflineStudyPacks.validatePack(pack(lessons: 25)),
        throwsFormatException);
    expect(() => OfflineStudyPacks.validatePack(pack(lessons: 0)),
        throwsFormatException);
  });

  test('wrong kind and unknown top-level key are refused', () {
    final wrongKind = pack()..['kind'] = 'other';
    final extra = pack()..['progress'] = 1;
    expect(
        () => OfflineStudyPacks.validatePack(wrongKind), throwsFormatException);
    expect(() => OfflineStudyPacks.validatePack(extra), throwsFormatException);
  });

  test(
      'a lesson with blank body, an extra key, a long id or a bad date is refused',
      () {
    final blankBody = pack()..['lessons'] = [lesson('L0', body: '   ')];
    final extraKey = pack()
      ..['lessons'] = [
        {...lesson('L0'), 'progress': 1}
      ];
    final longId = pack()..['lessons'] = [lesson('a' * 121)];
    final badDate = pack()
      ..['lessons'] = [lesson('L0', sourceVersion: 'not a date')];
    for (final bad in [blankBody, extraKey, longId, badDate]) {
      expect(() => OfflineStudyPacks.validatePack(bad), throwsFormatException);
    }
  });

  test('decode refuses a non-object JSON and malformed JSON', () {
    expect(() => OfflineStudyPacks.decode('[]'), throwsFormatException);
    expect(() => OfflineStudyPacks.decode('{ broken'), throwsFormatException);
  });

  test('encode then decode keeps the pack identity and archived flag', () {
    final restored =
        OfflineStudyPacks.decode(OfflineStudyPacks.encode(pack(id: 'P9')));
    expect(restored['id'], 'P9');
    expect(restored['archived'], false);
    expect(restored['lessons'], hasLength(1));
  });

  test('library holds 12 packs, and a thirteenth is refused', () {
    final twelve = [for (var i = 0; i < 12; i++) pack(id: 'P$i')];
    expect(() => OfflineStudyPacks.validateLibrary(twelve), returnsNormally);
    final thirteen = [...twelve, pack(id: 'P12')];
    expect(() => OfflineStudyPacks.validateLibrary(thirteen),
        throwsFormatException);
  });

  test('archiving or removing an unknown pack changes nothing and throws', () {
    final library = [pack(id: 'P1')];
    expect(() => OfflineStudyPacks.setArchived(library, 'missing', true),
        throwsStateError);
    expect(
        () => OfflineStudyPacks.remove(library, 'missing'), throwsStateError);
    expect(library.single['archived'], false);
  });

  test('creating a pack with no lessons is refused before anything is read',
      () {
    expect(
        () => OfflineStudyPacks.create(
            id: 'P1',
            title: 'حزمة',
            lessonIds: const {},
            nodes: const [],
            links: const [],
            progress: const [],
            attachments: const []),
        throwsFormatException);
  });
}
